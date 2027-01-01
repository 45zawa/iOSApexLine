import Foundation
import CoreLocation
import CoreMotion

// GPS測位は2027-01-01にAndroidに合わせて現行UIから隠した（入力コストに対して
// 利益が小さいため）。このクラス・データモデル・既存GPSデータの処理は将来の
// 復活用に残してあるが、現行UIからは呼ばれず、位置情報の許可リクエストも出ない。
// 利用目的文言（NSLocationWhenInUseUsageDescription / NSMotionUsageDescription）は、
// このクラスがコンパイル対象に残る間は外さない（文言なしで位置情報APIを含む
// バイナリはアップロード時の目的文言チェックに引っかかるため。文言があるだけでは
// 許可ダイアログは出ない）。復活させる場合は GolfTracker.swift の発火・
// 許可リクエスト配線と ShotBlockCard のGPS表示を戻すこと。

// MARK: - GpsCoordinates & LocationFetchResult

struct GpsCoordinates: Codable, Equatable, Hashable, Sendable {
    var latitude: Double
    var longitude: Double
    var altitudeMeters: Double? = nil
    var accuracyMeters: Float? = nil
    var isBarometricAltitude: Bool = false
    var elapsedMillis: Int64 = 0
    var sampleCount: Int = 1
    var sourceType: String = "FRESH_GPS"
    var metTargetAccuracy: Bool = true

    init(
        latitude: Double,
        longitude: Double,
        altitudeMeters: Double? = nil,
        accuracyMeters: Float? = nil,
        isBarometricAltitude: Bool = false,
        elapsedMillis: Int64 = 0,
        sampleCount: Int = 1,
        sourceType: String = "FRESH_GPS",
        metTargetAccuracy: Bool = true
    ) {
        self.latitude = latitude
        self.longitude = longitude
        self.altitudeMeters = altitudeMeters
        self.accuracyMeters = accuracyMeters
        self.isBarometricAltitude = isBarometricAltitude
        self.elapsedMillis = elapsedMillis
        self.sampleCount = sampleCount
        self.sourceType = sourceType
        self.metTargetAccuracy = metTargetAccuracy
    }
}

enum LocationFetchResult: Equatable, Sendable {
    case success(GpsCoordinates)
    case permissionRequired
    case locationDisabled
    case timeout
    case error(String)
}

// MARK: - LocationTracker

@MainActor
final class LocationTracker: NSObject {
    nonisolated static let BASE_TIMEOUT_MILLIS: Int64 = 10_000
    nonisolated static let EXTENDED_TIMEOUT_MILLIS: Int64 = 15_000
    nonisolated static let TARGET_ACCURACY_METERS: Float = 15.0
    static let MAX_CACHE_AGE_MILLIS: Int64 = 300_000
    static let MAX_CACHE_ACCURACY_METERS: Float = 50.0

    private let locationManager: CLLocationManager
    private let altimeter: CMAltimeter
    private var recentLocations: [CLLocation] = []
    private var latestRelativeAltitudeMeters: Double? = nil
    private var isMonitoringAltimeter = false

    private var activeLocationContinuation: CheckedContinuation<Void, Never>?
    private var activeTargetAccuracy: Float = LocationTracker.TARGET_ACCURACY_METERS
    private var activeBestSample: CLLocation? = nil
    private var activeSampleCount: Int = 0
    private var activeFinished: Bool = false

    override init() {
        self.locationManager = CLLocationManager()
        self.altimeter = CMAltimeter()
        super.init()
        self.locationManager.delegate = self
        self.locationManager.desiredAccuracy = kCLLocationAccuracyBest
        self.locationManager.distanceFilter = kCLDistanceFilterNone
        startRelativeAltitudeMonitoringIfAvailable()
    }

    func hasLocationPermission() -> Bool {
        let status = locationManager.authorizationStatus
        switch status {
        case .authorizedWhenInUse, .authorizedAlways:
            return true
        default:
            return false
        }
    }

    func getCurrentLocation(
        timeoutMillis: Int64 = LocationTracker.BASE_TIMEOUT_MILLIS,
        extendedTimeoutMillis: Int64 = LocationTracker.EXTENDED_TIMEOUT_MILLIS,
        targetAccuracyMeters: Float = LocationTracker.TARGET_ACCURACY_METERS
    ) async -> LocationFetchResult {
        if !hasLocationPermission() {
            return .permissionRequired
        }

        if !CLLocationManager.locationServicesEnabled() {
            return .locationDisabled
        }

        startRelativeAltitudeMonitoringIfAvailable()

        let startTimeMillis = Self.currentEpochMillis()
        let effectiveBaseMillis = max(timeoutMillis, 0)
        let effectiveExtendedMillis = max(effectiveBaseMillis, extendedTimeoutMillis)

        // 1. 10秒基本ウィンドウで測位
        await collectUntil(durationMillis: effectiveBaseMillis, targetAccuracyMeters: targetAccuracyMeters)

        // 2. 10秒時点で未取得、または最良サンプルが15m超の場合のみ延長（合計15秒まで）
        let shouldExtend = effectiveExtendedMillis > effectiveBaseMillis &&
            (activeBestSample == nil || !meetsTargetAccuracy(activeBestSample!, targetAccuracyMeters: targetAccuracyMeters))

        if shouldExtend {
            await collectUntil(
                durationMillis: effectiveExtendedMillis - effectiveBaseMillis,
                targetAccuracyMeters: targetAccuracyMeters
            )
        }

        let elapsedMillis = max(Self.currentEpochMillis() - startTimeMillis, 0)
        let resolvedBaroAlt = resolveBarometricAltitude(for: activeBestSample)

        if let finalBest = activeBestSample {
            let metTarget = meetsTargetAccuracy(finalBest, targetAccuracyMeters: targetAccuracyMeters)
            let gpsAlt = hasValidAltitude(finalBest) ? finalBest.altitude : nil
            let resolvedAlt = resolvedBaroAlt ?? gpsAlt
            let coords = GpsCoordinates(
                latitude: finalBest.coordinate.latitude,
                longitude: finalBest.coordinate.longitude,
                altitudeMeters: resolvedAlt,
                accuracyMeters: hasValidHorizontalAccuracy(finalBest) ? Float(finalBest.horizontalAccuracy) : nil,
                isBarometricAltitude: resolvedBaroAlt != nil,
                elapsedMillis: elapsedMillis,
                sampleCount: max(activeSampleCount, 1),
                sourceType: "FRESH_GPS",
                metTargetAccuracy: metTarget
            )
            resetActiveCollectionSession()
            return .success(coords)
        }

        resetActiveCollectionSession()

        // 3. 新規サンプルが0件の場合のみ直近5分以内・水平精度50m以内のキャッシュを参照
        let nowMillis = Self.currentEpochMillis()
        let cachedCandidates = recentLocations.filter { loc in
            guard hasValidHorizontalAccuracy(loc) else { return false }
            let locMillis = Int64(loc.timestamp.timeIntervalSince1970 * 1000.0)
            let ageMillis = nowMillis - locMillis
            let withinAge = ageMillis >= 0 && ageMillis <= Self.MAX_CACHE_AGE_MILLIS
            let withinAcc = Float(loc.horizontalAccuracy) <= Self.MAX_CACHE_ACCURACY_METERS
            return withinAge && withinAcc
        }

        if let cachedFallback = cachedCandidates.reduce(nil, { acc, candidate in
            pickBetterLocation(currentBest: acc, candidate: candidate)
        }) {
            let fallbackBaroAlt = resolveBarometricAltitude(for: cachedFallback)
            let gpsAlt = hasValidAltitude(cachedFallback) ? cachedFallback.altitude : nil
            let resolvedAlt = fallbackBaroAlt ?? gpsAlt
            return .success(
                GpsCoordinates(
                    latitude: cachedFallback.coordinate.latitude,
                    longitude: cachedFallback.coordinate.longitude,
                    altitudeMeters: resolvedAlt,
                    accuracyMeters: Float(cachedFallback.horizontalAccuracy),
                    isBarometricAltitude: fallbackBaroAlt != nil,
                    elapsedMillis: elapsedMillis,
                    sampleCount: 0,
                    sourceType: "CACHED_LAST_KNOWN",
                    metTargetAccuracy: false
                )
            )
        }

        return .timeout
    }

    // MARK: - Collection & Selection Helpers

    private func collectUntil(durationMillis: Int64, targetAccuracyMeters: Float) async {
        guard durationMillis > 0 else { return }

        if activeBestSample != nil && meetsTargetAccuracy(activeBestSample!, targetAccuracyMeters: targetAccuracyMeters) {
            return
        }

        activeTargetAccuracy = targetAccuracyMeters
        activeFinished = false

        let seconds = Double(durationMillis) / 1000.0
        locationManager.startUpdatingLocation()

        await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                activeLocationContinuation = continuation

                Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                    self?.finishCollectionWindow()
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.finishCollectionWindow()
            }
        }
    }

    private func finishCollectionWindow() {
        guard !activeFinished else { return }
        activeFinished = true
        locationManager.stopUpdatingLocation()
        let cont = activeLocationContinuation
        activeLocationContinuation = nil
        cont?.resume()
    }

    private func resetActiveCollectionSession() {
        activeFinished = false
        activeBestSample = nil
        activeSampleCount = 0
        activeLocationContinuation = nil
        locationManager.stopUpdatingLocation()
    }

    private func meetsTargetAccuracy(_ location: CLLocation, targetAccuracyMeters: Float) -> Bool {
        guard hasValidHorizontalAccuracy(location) else { return false }
        return Float(location.horizontalAccuracy) <= targetAccuracyMeters
    }

    private func pickBetterLocation(currentBest: CLLocation?, candidate: CLLocation) -> CLLocation {
        guard let currentBest else { return candidate }

        let bestHasAcc = hasValidHorizontalAccuracy(currentBest)
        let candHasAcc = hasValidHorizontalAccuracy(candidate)
        if candHasAcc && !bestHasAcc { return candidate }
        if !candHasAcc && bestHasAcc { return currentBest }

        if bestHasAcc && candHasAcc {
            let diff = Float(candidate.horizontalAccuracy) - Float(currentBest.horizontalAccuracy)
            if diff < -0.01 { return candidate }
            if diff > 0.01 { return currentBest }
        }

        return candidate.timestamp >= currentBest.timestamp ? candidate : currentBest
    }

    private func hasValidHorizontalAccuracy(_ location: CLLocation) -> Bool {
        location.horizontalAccuracy >= 0
    }

    private func hasValidAltitude(_ location: CLLocation) -> Bool {
        location.verticalAccuracy >= 0 && location.altitude.isFinite
    }

    private func startRelativeAltitudeMonitoringIfAvailable() {
        guard !isMonitoringAltimeter, CMAltimeter.isRelativeAltitudeAvailable() else { return }
        isMonitoringAltimeter = true
        altimeter.startRelativeAltitudeUpdates(to: .main) { [weak self] data, error in
            guard let self, error == nil, let data else { return }
            let relMeters = data.relativeAltitude.doubleValue
            if relMeters.isFinite {
                self.latestRelativeAltitudeMeters = relMeters
            }
        }
    }

    private func resolveBarometricAltitude(for location: CLLocation?) -> Double? {
        guard let rel = latestRelativeAltitudeMeters, rel.isFinite else { return nil }
        if let loc = location, hasValidAltitude(loc) {
            return loc.altitude + rel
        }
        if let latestLoc = recentLocations.last, hasValidAltitude(latestLoc) {
            return latestLoc.altitude + rel
        }
        return rel
    }

    private static func currentEpochMillis() -> Int64 {
        Int64(Date().timeIntervalSince1970 * 1000.0)
    }
}

// MARK: - CLLocationManagerDelegate

extension LocationTracker: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        // 権限変更時の追加フックが必要な場合はここで拡張
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            for loc in locations {
                self.recentLocations.append(loc)
                if self.recentLocations.count > 50 {
                    self.recentLocations.removeFirst(self.recentLocations.count - 50)
                }

                guard !self.activeFinished else { continue }
                self.activeSampleCount += 1
                self.activeBestSample = self.pickBetterLocation(currentBest: self.activeBestSample, candidate: loc)

                if self.meetsTargetAccuracy(loc, targetAccuracyMeters: self.activeTargetAccuracy) {
                    self.finishCollectionWindow()
                    break
                }
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let nsError = error as NSError
        if nsError.domain == kCLErrorDomain && nsError.code == CLError.locationUnknown.rawValue {
            return
        }
    }
}

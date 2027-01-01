import Foundation

// MARK: - DevTestGpsRecord

struct DevTestGpsRecord: Codable, Identifiable, Equatable, Hashable, Sendable {
    var id: String = UUID().uuidString
    var prefixTag: String = RoundStorage.DEVTEST_GPS_PREFIX
    var recordedAt: String
    var shotId: String? = nil
    var holeNumber: Int? = nil
    var latitude: Double
    var longitude: Double
    var altitudeMeters: Double? = nil
    var accuracyMeters: Float? = nil
    var isBarometricAltitude: Bool = false
    var elapsedMillis: Int64 = 0
    var sampleCount: Int = 1
    var sourceType: String = "FRESH_GPS"
    var metTargetAccuracy: Bool = false

    init(
        id: String = UUID().uuidString,
        prefixTag: String = RoundStorage.DEVTEST_GPS_PREFIX,
        recordedAt: String,
        shotId: String? = nil,
        holeNumber: Int? = nil,
        latitude: Double,
        longitude: Double,
        altitudeMeters: Double? = nil,
        accuracyMeters: Float? = nil,
        isBarometricAltitude: Bool = false,
        elapsedMillis: Int64 = 0,
        sampleCount: Int = 1,
        sourceType: String = "FRESH_GPS",
        metTargetAccuracy: Bool = false
    ) {
        self.id = id
        self.prefixTag = prefixTag
        self.recordedAt = recordedAt
        self.shotId = shotId
        self.holeNumber = holeNumber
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

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        self.prefixTag = try container.decodeIfPresent(String.self, forKey: .prefixTag) ?? RoundStorage.DEVTEST_GPS_PREFIX
        self.recordedAt = try container.decode(String.self, forKey: .recordedAt)
        self.shotId = try container.decodeIfPresent(String.self, forKey: .shotId)
        self.holeNumber = try container.decodeIfPresent(Int.self, forKey: .holeNumber)
        self.latitude = try container.decode(Double.self, forKey: .latitude)
        self.longitude = try container.decode(Double.self, forKey: .longitude)
        self.altitudeMeters = try container.decodeIfPresent(Double.self, forKey: .altitudeMeters)
        self.accuracyMeters = try container.decodeIfPresent(Float.self, forKey: .accuracyMeters)
        self.isBarometricAltitude = try container.decodeIfPresent(Bool.self, forKey: .isBarometricAltitude) ?? false
        self.elapsedMillis = try container.decodeIfPresent(Int64.self, forKey: .elapsedMillis) ?? 0
        self.sampleCount = try container.decodeIfPresent(Int.self, forKey: .sampleCount) ?? 1
        self.sourceType = try container.decodeIfPresent(String.self, forKey: .sourceType) ?? "FRESH_GPS"
        self.metTargetAccuracy = try container.decodeIfPresent(Bool.self, forKey: .metTargetAccuracy) ?? false
    }
}

// MARK: - RoundStorage

final class RoundStorage: Sendable {
    static let DEVTEST_PREFIX = "DEVTEST_"
    static let DEVTEST_GPS_PREFIX = "DEVTEST_GPS"
    private static let DEVTEST_GPS_DIR_NAME = "devtest_gps"
    private static let SETTINGS_FILE_NAME = "user_settings.json"
    private static let COURSES_FILE_NAME = "courses_library.json"
    private static let KEY_TUTORIAL_SEEN = "apex_line_tutorial_seen"
    private static let KEY_TUTORIAL_COMPLETED = "apex_line_tutorial_completed"

    private let fileManager: FileManager
    private let baseDirectory: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(fileManager: FileManager = .default, baseDirectory: URL? = nil) {
        self.fileManager = fileManager
        if let baseDirectory {
            self.baseDirectory = baseDirectory
        } else {
            self.baseDirectory = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
        }

        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        self.encoder = enc

        self.decoder = JSONDecoder()
    }

    // MARK: - Round Persistence

    @discardableResult
    func saveRound(_ round: Round) throws -> URL {
        let safeDate = sanitizeFileName(round.date)
        let safeCourse = sanitizeFileName(round.courseName)
        let fileName = "\(safeDate)_\(safeCourse).json"
        let fileURL = baseDirectory.appendingPathComponent(fileName)
        let data = try encoder.encode(round)
        try data.write(to: fileURL, options: .atomic)
        return fileURL
    }

    func listSavedFiles() -> [String] {
        guard let urls = try? fileManager.contentsOfDirectory(
            at: baseDirectory,
            includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        return urls.compactMap { url -> (name: String, date: Date)? in
            let name = url.lastPathComponent
            guard url.pathExtension.lowercased() == "json",
                  !name.hasPrefix(Self.DEVTEST_PREFIX),
                  name != Self.SETTINGS_FILE_NAME,
                  name != Self.COURSES_FILE_NAME else {
                return nil
            }
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey])
            guard values?.isRegularFile == true else { return nil }
            return (name: name, date: values?.contentModificationDate ?? .distantPast)
        }
        .sorted { $0.date > $1.date }
        .map { $0.name }
    }

    func loadRound(fileName: String) -> Round? {
        let fileURL = baseDirectory.appendingPathComponent(fileName)
        guard fileManager.fileExists(atPath: fileURL.path),
              let data = try? Data(contentsOf: fileURL) else {
            return nil
        }
        return try? decoder.decode(Round.self, from: data)
    }

    func loadAllRounds() -> [Round] {
        listSavedFiles().compactMap { loadRound(fileName: $0) }
    }

    @discardableResult
    func deleteSavedFile(fileName: String) -> Bool {
        let fileURL = baseDirectory.appendingPathComponent(fileName)
        guard fileManager.fileExists(atPath: fileURL.path) else { return false }
        return (try? fileManager.removeItem(at: fileURL)) != nil
    }

    // MARK: - DevTest GPS Log Persistence

    @discardableResult
    func saveDevTestGpsRecord(
        coords: GpsCoordinates,
        shotId: String? = nil,
        holeNumber: Int? = nil
    ) throws -> URL {
        let dir = try devTestGpsDir()
        let now = Date()
        let nowStamp = Self.stampFormatter.string(from: now)
        let shortId = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(8))
        let fileName = "\(Self.DEVTEST_GPS_PREFIX)_\(nowStamp)_\(shortId).json"

        let record = DevTestGpsRecord(
            recordedAt: Self.isoFormatter.string(from: now),
            shotId: shotId,
            holeNumber: holeNumber,
            latitude: coords.latitude,
            longitude: coords.longitude,
            altitudeMeters: coords.altitudeMeters,
            accuracyMeters: coords.accuracyMeters,
            isBarometricAltitude: coords.isBarometricAltitude,
            elapsedMillis: coords.elapsedMillis,
            sampleCount: coords.sampleCount,
            sourceType: coords.sourceType,
            metTargetAccuracy: coords.metTargetAccuracy
        )

        let fileURL = dir.appendingPathComponent(fileName)
        let data = try encoder.encode(record)
        try data.write(to: fileURL, options: .atomic)
        return fileURL
    }

    func listDevTestGpsFiles() -> [String] {
        guard let dir = try? devTestGpsDir(),
              let urls = try? fileManager.contentsOfDirectory(
                  at: dir,
                  includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
                  options: [.skipsHiddenFiles]
              ) else {
            return []
        }

        return urls.compactMap { url -> (name: String, date: Date)? in
            guard url.pathExtension.lowercased() == "json" else { return nil }
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey])
            guard values?.isRegularFile == true else { return nil }
            return (name: url.lastPathComponent, date: values?.contentModificationDate ?? .distantPast)
        }
        .sorted { $0.date > $1.date }
        .map { $0.name }
    }

    func loadDevTestGpsRecord(fileName: String) -> DevTestGpsRecord? {
        let safeName = sanitizeFileName(fileName)
        guard let dir = try? devTestGpsDir() else { return nil }
        let fileURL = dir.appendingPathComponent(safeName)
        guard fileManager.fileExists(atPath: fileURL.path),
              let data = try? Data(contentsOf: fileURL) else {
            return nil
        }
        return try? decoder.decode(DevTestGpsRecord.self, from: data)
    }

    @discardableResult
    func deleteDevTestGpsFile(fileName: String) -> Bool {
        let safeName = sanitizeFileName(fileName)
        guard let dir = try? devTestGpsDir() else { return false }
        let fileURL = dir.appendingPathComponent(safeName)
        guard fileManager.fileExists(atPath: fileURL.path) else { return false }
        return (try? fileManager.removeItem(at: fileURL)) != nil
    }

    private func devTestGpsDir() throws -> URL {
        let dir = baseDirectory.appendingPathComponent(Self.DEVTEST_GPS_DIR_NAME, isDirectory: true)
        if !fileManager.fileExists(atPath: dir.path) {
            try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    // MARK: - Course Library Persistence

    @discardableResult
    func saveCourses(_ courses: [GolfCourse]) throws -> URL {
        let fileURL = baseDirectory.appendingPathComponent(Self.COURSES_FILE_NAME)
        let data = try encoder.encode(courses)
        try data.write(to: fileURL, options: .atomic)
        return fileURL
    }

    func loadCourses() -> [GolfCourse] {
        let fileURL = baseDirectory.appendingPathComponent(Self.COURSES_FILE_NAME)
        guard fileManager.fileExists(atPath: fileURL.path) else {
            let initial = [GolfCourse.fromTomeiPreset()]
            _ = try? saveCourses(initial)
            return initial
        }
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? decoder.decode([GolfCourse].self, from: data),
              !decoded.isEmpty else {
            return [GolfCourse.fromTomeiPreset()]
        }
        return decoded
    }

    // MARK: - KML File Persistence

    @discardableResult
    func saveKmlFile(baseName: String, kmlContent: String) throws -> URL {
        let trimmed = sanitizeFileName(baseName)
        let safeBase = trimmed.isEmpty ? "golf_round" : trimmed
        let fileName = safeBase.lowercased().hasSuffix(".kml") ? safeBase : "\(safeBase).kml"
        let fileURL = baseDirectory.appendingPathComponent(fileName)
        guard let data = kmlContent.data(using: .utf8) else {
            throw CocoaError(.fileWriteInapplicableStringEncoding)
        }
        try data.write(to: fileURL, options: .atomic)
        return fileURL
    }

    func listSavedKmlFiles() -> [String] {
        guard let urls = try? fileManager.contentsOfDirectory(
            at: baseDirectory,
            includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        return urls.compactMap { url -> (name: String, date: Date)? in
            guard url.pathExtension.lowercased() == "kml" else { return nil }
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey])
            guard values?.isRegularFile == true else { return nil }
            return (name: url.lastPathComponent, date: values?.contentModificationDate ?? .distantPast)
        }
        .sorted { $0.date > $1.date }
        .map { $0.name }
    }

    func getKmlFile(fileName: String) -> URL? {
        let fileURL = baseDirectory.appendingPathComponent(fileName)
        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: fileURL.path, isDirectory: &isDir), !isDir.boolValue else {
            return nil
        }
        return fileURL
    }

    @discardableResult
    func deleteKmlFile(fileName: String) -> Bool {
        let fileURL = baseDirectory.appendingPathComponent(fileName)
        guard fileManager.fileExists(atPath: fileURL.path) else { return false }
        return (try? fileManager.removeItem(at: fileURL)) != nil
    }

    // MARK: - User Settings Persistence

    func saveSettings(_ settings: UserSettings) throws {
        let fileURL = baseDirectory.appendingPathComponent(Self.SETTINGS_FILE_NAME)
        let data = try encoder.encode(settings)
        try data.write(to: fileURL, options: .atomic)
    }

    func loadSettings() -> UserSettings {
        let fileURL = baseDirectory.appendingPathComponent(Self.SETTINGS_FILE_NAME)
        guard fileManager.fileExists(atPath: fileURL.path),
              let data = try? Data(contentsOf: fileURL),
              let decoded = try? decoder.decode(UserSettings.self, from: data) else {
            return UserSettings()
        }
        return decoded
    }

    // MARK: - 操作ガイド表示済みフラグ

    func isTutorialSeen() -> Bool {
        UserDefaults.standard.bool(forKey: Self.KEY_TUTORIAL_SEEN)
    }

    func setTutorialSeen(completed: Bool) {
        UserDefaults.standard.set(true, forKey: Self.KEY_TUTORIAL_SEEN)
        UserDefaults.standard.set(completed, forKey: Self.KEY_TUTORIAL_COMPLETED)
    }

    // MARK: - 18H Test Round Generator

    /// 分析機能・KML出力の動作確認用18Hテストラウンドを生成して保存する
    func createAndSaveTestRound() throws -> (round: Round, fileURL: URL) {
        let today = Self.dateFormatter.string(from: Date())
        let baseLat = 35.1680
        let baseLon = 138.8950

        func buildTestHole(holeNum: Int) -> Hole {
            let isFront = holeNum <= 9
            let subName = isFront ? "裾野" : "桃園"
            let specIdx = (holeNum - 1) % 9
            let spec = isFront ? CourseMaster.SUSONO[specIdx] : CourseMaster.MOMOZONO[specIdx]
            let latOffset = Double(holeNum) * 0.0012
            let baseAlt = 240.0 + Double(holeNum % 5) * 4.5

            let shots: [Shot]
            if spec.par == 3 && holeNum % 2 == 0 {
                shots = [
                    Shot(
                        clubName: "7I",
                        remainingDistanceYards: spec.yardage,
                        surface: .TEE,
                        latitude: baseLat + latOffset,
                        longitude: baseLon,
                        altitudeMeters: baseAlt,
                        missDirection: "CENTER"
                    ),
                    Shot(
                        clubName: "PT",
                        puttDistanceMeters: 4.5,
                        surface: .GREEN,
                        puttLines: [.UPHILL, .SLICE],
                        latitude: baseLat + latOffset + 0.0014,
                        longitude: baseLon + 0.0002,
                        altitudeMeters: baseAlt + 3.5
                    ),
                    Shot(
                        clubName: "PT",
                        puttDistanceMeters: 0.8,
                        surface: .GREEN,
                        latitude: baseLat + latOffset + 0.00142,
                        longitude: baseLon + 0.00021,
                        altitudeMeters: baseAlt + 3.6
                    )
                ]
            } else if spec.par == 3 {
                shots = [
                    Shot(
                        clubName: "6I",
                        remainingDistanceYards: spec.yardage,
                        surface: .TEE,
                        latitude: baseLat + latOffset,
                        longitude: baseLon,
                        altitudeMeters: baseAlt,
                        missDirection: "LEFT"
                    ),
                    Shot(
                        clubName: "58°",
                        remainingDistanceYards: 18,
                        surface: .SAND,
                        slopes: [.LEFT_UP],
                        latitude: baseLat + latOffset + 0.0013,
                        longitude: baseLon - 0.0002,
                        altitudeMeters: baseAlt - 2.0
                    ),
                    Shot(
                        clubName: "PT",
                        puttDistanceMeters: 1.5,
                        surface: .GREEN,
                        puttLines: [.HOOK],
                        latitude: baseLat + latOffset + 0.00145,
                        longitude: baseLon,
                        altitudeMeters: baseAlt - 1.2
                    )
                ]
            } else if spec.par == 5 && holeNum == 5 {
                shots = [
                    Shot(
                        clubName: "1W",
                        remainingDistanceYards: spec.yardage,
                        surface: .TEE,
                        latitude: baseLat + latOffset,
                        longitude: baseLon,
                        altitudeMeters: baseAlt,
                        missDirection: "CENTER"
                    ),
                    Shot(
                        clubName: "5W",
                        remainingDistanceYards: 275,
                        surface: .FAIRWAY,
                        slopes: [.TOE_UP],
                        latitude: baseLat + latOffset + 0.0021,
                        longitude: baseLon + 0.0001,
                        altitudeMeters: baseAlt - 5.0
                    ),
                    Shot(
                        clubName: "52°",
                        remainingDistanceYards: 85,
                        surface: .FAIRWAY,
                        latitude: baseLat + latOffset + 0.0038,
                        longitude: baseLon + 0.0002,
                        altitudeMeters: baseAlt - 3.0
                    ),
                    Shot(
                        clubName: "PT",
                        puttDistanceMeters: 2.0,
                        surface: .GREEN,
                        puttLines: [.DOWNHILL],
                        latitude: baseLat + latOffset + 0.0045,
                        longitude: baseLon + 0.0002,
                        altitudeMeters: baseAlt + 1.0
                    )
                ]
            } else if spec.par == 5 {
                shots = [
                    Shot(
                        clubName: "1W",
                        remainingDistanceYards: spec.yardage,
                        surface: .TEE,
                        latitude: baseLat + latOffset,
                        longitude: baseLon,
                        altitudeMeters: baseAlt,
                        missDirection: "LEFT"
                    ),
                    Shot(
                        clubName: "4U",
                        remainingDistanceYards: 290,
                        surface: .ROUGH,
                        slopes: [.LEFT_DOWN, .TOE_DOWN],
                        latitude: baseLat + latOffset + 0.0019,
                        longitude: baseLon - 0.0003,
                        altitudeMeters: baseAlt + 2.5
                    ),
                    Shot(
                        clubName: "58°",
                        remainingDistanceYards: 110,
                        surface: .FAIRWAY,
                        latitude: baseLat + latOffset + 0.0034,
                        longitude: baseLon,
                        altitudeMeters: baseAlt + 4.0
                    ),
                    Shot(
                        clubName: "PT",
                        puttDistanceMeters: 7.5,
                        surface: .GREEN,
                        puttLines: [.DOWNHILL, .SLICE],
                        latitude: baseLat + latOffset + 0.0044,
                        longitude: baseLon + 0.0001,
                        altitudeMeters: baseAlt + 6.0
                    ),
                    Shot(
                        clubName: "PT",
                        puttDistanceMeters: 1.2,
                        surface: .GREEN,
                        puttLines: [.UPHILL],
                        latitude: baseLat + latOffset + 0.00445,
                        longitude: baseLon + 0.00012,
                        altitudeMeters: baseAlt + 6.1
                    ),
                    Shot(
                        clubName: "PT",
                        puttDistanceMeters: 0.5,
                        surface: .GREEN,
                        latitude: baseLat + latOffset + 0.00446,
                        longitude: baseLon + 0.00012,
                        altitudeMeters: baseAlt + 6.1
                    )
                ]
            } else if holeNum == 6 {
                shots = [
                    Shot(
                        clubName: "1W",
                        remainingDistanceYards: spec.yardage,
                        surface: .TEE,
                        penalty: .OB,
                        latitude: baseLat + latOffset,
                        longitude: baseLon,
                        altitudeMeters: baseAlt,
                        missDirection: "RIGHT"
                    ),
                    Shot(
                        clubName: "3W",
                        remainingDistanceYards: spec.yardage,
                        surface: .TEE,
                        latitude: baseLat + latOffset,
                        longitude: baseLon,
                        altitudeMeters: baseAlt,
                        missDirection: "CENTER"
                    ),
                    Shot(
                        clubName: "8I",
                        remainingDistanceYards: 165,
                        surface: .ROUGH,
                        isTrouble: true,
                        slopes: [.TOE_DOWN],
                        latitude: baseLat + latOffset + 0.0018,
                        longitude: baseLon + 0.0004,
                        altitudeMeters: baseAlt - 4.0
                    ),
                    Shot(
                        clubName: "52°",
                        remainingDistanceYards: 55,
                        surface: .FAIRWAY,
                        latitude: baseLat + latOffset + 0.0029,
                        longitude: baseLon + 0.0001,
                        altitudeMeters: baseAlt - 1.5
                    ),
                    Shot(
                        clubName: "PT",
                        puttDistanceMeters: 3.0,
                        surface: .GREEN,
                        puttLines: [.SLICE],
                        latitude: baseLat + latOffset + 0.0034,
                        longitude: baseLon,
                        altitudeMeters: baseAlt + 1.0
                    ),
                    Shot(
                        clubName: "PT",
                        puttDistanceMeters: 0.5,
                        surface: .GREEN,
                        latitude: baseLat + latOffset + 0.00342,
                        longitude: baseLon,
                        altitudeMeters: baseAlt + 1.0
                    )
                ]
            } else if holeNum == 14 {
                shots = [
                    Shot(
                        clubName: "1W",
                        remainingDistanceYards: spec.yardage,
                        surface: .TEE,
                        latitude: baseLat + latOffset,
                        longitude: baseLon,
                        altitudeMeters: baseAlt,
                        missDirection: "CENTER"
                    ),
                    Shot(
                        clubName: "7I",
                        remainingDistanceYards: 160,
                        surface: .FAIRWAY,
                        penalty: .WATER,
                        slopes: [.LEFT_DOWN],
                        latitude: baseLat + latOffset + 0.0020,
                        longitude: baseLon - 0.0001,
                        altitudeMeters: baseAlt - 3.0
                    ),
                    Shot(
                        clubName: "58°",
                        remainingDistanceYards: 45,
                        surface: .ROUGH,
                        latitude: baseLat + latOffset + 0.0030,
                        longitude: baseLon - 0.0002,
                        altitudeMeters: baseAlt - 2.0
                    ),
                    Shot(
                        clubName: "PT",
                        puttDistanceMeters: 2.5,
                        surface: .GREEN,
                        puttLines: [.HOOK],
                        latitude: baseLat + latOffset + 0.0034,
                        longitude: baseLon,
                        altitudeMeters: baseAlt
                    ),
                    Shot(
                        clubName: "PT",
                        puttDistanceMeters: 0.5,
                        surface: .GREEN,
                        latitude: baseLat + latOffset + 0.00341,
                        longitude: baseLon,
                        altitudeMeters: baseAlt
                    )
                ]
            } else if holeNum % 2 == 1 {
                shots = [
                    Shot(
                        clubName: "1W",
                        remainingDistanceYards: spec.yardage,
                        surface: .TEE,
                        latitude: baseLat + latOffset,
                        longitude: baseLon,
                        altitudeMeters: baseAlt,
                        missDirection: "CENTER"
                    ),
                    Shot(
                        clubName: "9I",
                        remainingDistanceYards: 135,
                        surface: .FAIRWAY,
                        slopes: [.LEFT_UP],
                        latitude: baseLat + latOffset + 0.0021,
                        longitude: baseLon,
                        altitudeMeters: baseAlt - 2.5
                    ),
                    Shot(
                        clubName: "PT",
                        puttDistanceMeters: 5.0,
                        surface: .GREEN,
                        puttLines: [.UPHILL],
                        latitude: baseLat + latOffset + 0.0033,
                        longitude: baseLon,
                        altitudeMeters: baseAlt + 1.5
                    ),
                    Shot(
                        clubName: "PT",
                        puttDistanceMeters: 0.7,
                        surface: .GREEN,
                        latitude: baseLat + latOffset + 0.00332,
                        longitude: baseLon,
                        altitudeMeters: baseAlt + 1.5
                    )
                ]
            } else {
                shots = [
                    Shot(
                        clubName: "1W",
                        remainingDistanceYards: spec.yardage,
                        surface: .TEE,
                        latitude: baseLat + latOffset,
                        longitude: baseLon,
                        altitudeMeters: baseAlt,
                        missDirection: "RIGHT"
                    ),
                    Shot(
                        clubName: "8I",
                        remainingDistanceYards: 155,
                        surface: .ROUGH,
                        slopes: [.TOE_UP, .LEFT_UP],
                        latitude: baseLat + latOffset + 0.0019,
                        longitude: baseLon + 0.0003,
                        altitudeMeters: baseAlt + 1.5
                    ),
                    Shot(
                        clubName: "52°",
                        remainingDistanceYards: 25,
                        surface: .FAIRWAY,
                        latitude: baseLat + latOffset + 0.0031,
                        longitude: baseLon + 0.0002,
                        altitudeMeters: baseAlt + 2.5
                    ),
                    Shot(
                        clubName: "PT",
                        puttDistanceMeters: 3.5,
                        surface: .GREEN,
                        puttLines: [.DOWNHILL, .HOOK],
                        latitude: baseLat + latOffset + 0.0034,
                        longitude: baseLon,
                        altitudeMeters: baseAlt + 3.0
                    ),
                    Shot(
                        clubName: "PT",
                        puttDistanceMeters: 0.6,
                        surface: .GREEN,
                        latitude: baseLat + latOffset + 0.00341,
                        longitude: baseLon,
                        altitudeMeters: baseAlt + 3.0
                    )
                ]
            }

            return Hole(
                holeNumber: holeNum,
                subCourseName: subName,
                par: spec.par,
                totalDistance: spec.yardage,
                shots: shots
            )
        }

        let testRound = Round(
            id: "devtest_round_sample_18h",
            date: today,
            courseName: "\(Self.DEVTEST_PREFIX)東名CC_検証用18H",
            holes: (1...18).map { holeNum in buildTestHole(holeNum: holeNum) }
        )
        let savedURL = try saveRound(testRound)
        return (round: testRound, fileURL: savedURL)
    }

    // MARK: - Helpers

    private func sanitizeFileName(_ input: String) -> String {
        input.replacingOccurrences(
            of: #"[\\/:*?"<>|\s]"#,
            with: "_",
            options: .regularExpression
        )
    }

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let stampFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd_HHmmss_SSS"
        return f
    }()

    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
}

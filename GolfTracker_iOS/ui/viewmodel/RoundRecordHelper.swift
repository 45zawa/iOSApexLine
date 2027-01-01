import Foundation

@MainActor
final class RoundRecordHelper {
    private let storage: RoundStorage
    private let stateBridge: ViewModelStateBridge

    init(
        storage: RoundStorage,
        stateBridge: ViewModelStateBridge
    ) {
        self.storage = storage
        self.stateBridge = stateBridge
    }

    private var state: GolfUiState {
        stateBridge.getState()
    }

    func setFetchingLocation(_ fetching: Bool) {
        stateBridge.updateState { state in
            state.isFetchingLocation = fetching
        }
    }

    func setScreenOff(_ screenOff: Bool) {
        stateBridge.updateState { state in
            let nextScreenOff = screenOff && state.currentScreen == .record
            state.isScreenOff = nextScreenOff
        }
    }

    func startNewRound(
        date: String,
        route: TomeiCourseRoute,
        weather: WeatherCondition = .SUNNY,
        wind: WindStrength = .LIGHT
    ) {
        let trimmedDate = date.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanDate = trimmedDate.isEmpty ? Self.todayIsoString() : trimmedDate
        let settings = state.userSettings

        let initialHoles = route.createInitialHoles().map { hole -> Hole in
            let updatedShots = hole.shots.enumerated().map { idx, shot -> Shot in
                guard idx == 0 else { return shot }
                let closest: ClubSetting
                if hole.par == 3 {
                    closest = settings.getClosestClubSetting(remainingYards: hole.totalDistance)
                } else {
                    closest = settings.enabledClubSettings.first(where: { $0.label == "1W" })
                        ?? settings.getClosestClubSetting(remainingYards: hole.totalDistance)
                }
                var copy = shot
                copy.clubName = closest.label
                return copy
            }
            var copy = hole
            copy.shots = updatedShots
            return copy
        }

        let newRound = Round(
            date: cleanDate,
            courseName: route.fileSafeName,
            weather: weather,
            wind: wind,
            holes: initialHoles
        )

        let savedFile = try? storage.saveRound(newRound)
        let savedNames = storage.listSavedFiles()
        let allRounds = storage.loadAllRounds()

        stateBridge.updateState { state in
            state.round = newRound
            state.currentHoleIndex = 0
            state.currentScreen = .record
            state.isScreenOff = false
            state.shotGpsCandidates = [:]
            state.selectedGpsCandidateIndex = [:]
            state.savedFileNames = savedNames
            state.lastSavedFileName = savedFile?.lastPathComponent ?? ""
            state.pastRounds = allRounds
        }
    }

    func startRoundFromSavedCourse(
        date: String,
        course: GolfCourse,
        frontSubCourseId: String,
        backSubCourseId: String,
        selectedTee: String,
        weather: WeatherCondition = .SUNNY,
        wind: WindStrength = .LIGHT
    ) {
        let trimmedDate = date.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanDate = trimmedDate.isEmpty ? Self.todayIsoString() : trimmedDate
        let settings = state.userSettings

        let frontName = course.subCourses.first(where: { $0.id == frontSubCourseId })?.name
            ?? course.subCourses.first?.name ?? "前半"
        let trimmedBackId = backSubCourseId.trimmingCharacters(in: .whitespacesAndNewlines)
        let isNineHoleOnly = trimmedBackId.isEmpty || trimmedBackId == "NONE" || course.subCourses.count <= 1
        let backName: String? = if isNineHoleOnly {
            nil
        } else {
            course.subCourses.first(where: { $0.id == backSubCourseId })?.name
                ?? (course.subCourses.count > 1 ? course.subCourses[1].name : frontName)
        }

        let isTutorialCourse = course.id == TutorialData.courseId
        let builtHoles = course.buildRoundHoles(
            frontSubCourseId: frontSubCourseId,
            backSubCourseId: backSubCourseId,
            selectedTee: selectedTee,
            defaultClubForTee: { par, yd in
                let chosen: ClubSetting
                if par == 3 {
                    chosen = settings.getClosestClubSetting(remainingYards: yd)
                } else {
                    chosen = settings.enabledClubSettings.first(where: { $0.label == "1W" })
                        ?? settings.getClosestClubSetting(remainingYards: yd)
                }
                return chosen.label
            }
        )

        // ガイド用コースはティーショット追加から操作させるため、ショットなしで始める。
        let holes = isTutorialCourse
            ? builtHoles.map { hole -> Hole in
                var copy = hole
                copy.shots = []
                return copy
            }
            : builtHoles

        let routeLabel = backName.map { "\(frontName)-\($0)" } ?? "\(frontName)(9H)"
        let courseLabel = isTutorialCourse
            ? TutorialData.courseName
            : "\(course.name)_\(routeLabel)(\(selectedTee))"
        let newRound = Round(
            id: isTutorialCourse ? TutorialData.roundId : UUID().uuidString,
            date: cleanDate,
            courseName: courseLabel,
            weather: weather,
            wind: wind,
            holes: holes
        )

        // ガイド用ラウンドは保存せず、メモリ上だけのサンドボックスとして扱う。
        let savedFile = isTutorialCourse ? nil : try? storage.saveRound(newRound)
        let savedNames = isTutorialCourse ? state.savedFileNames : storage.listSavedFiles()
        let allRounds = isTutorialCourse ? state.pastRounds : storage.loadAllRounds()

        stateBridge.updateState { state in
            state.round = newRound
            state.currentHoleIndex = 0
            state.currentScreen = .record
            state.isScreenOff = false
            state.shotGpsCandidates = [:]
            state.selectedGpsCandidateIndex = [:]
            state.savedFileNames = savedNames
            state.lastSavedFileName = savedFile?.lastPathComponent ?? ""
            state.pastRounds = allRounds
        }
    }

    func startTestRound() {
        guard let (testRound, savedFile) = try? storage.createAndSaveTestRound() else { return }
        let savedNames = storage.listSavedFiles()
        let allRounds = storage.loadAllRounds()

        stateBridge.updateState { state in
            state.round = testRound
            state.currentHoleIndex = 0
            state.currentScreen = .record
            state.isScreenOff = false
            state.shotGpsCandidates = [:]
            state.selectedGpsCandidateIndex = [:]
            state.savedFileNames = savedNames
            state.lastSavedFileName = savedFile.lastPathComponent
            state.pastRounds = allRounds
            state.statusMessage = "テスト用18Hデータを生成して読み込みました（\(savedFile.lastPathComponent)）"
        }
    }

    func loadSavedRound(_ fileName: String) {
        guard let loaded = storage.loadRound(fileName: fileName) else { return }
        stateBridge.updateState { state in
            state.round = loaded
            state.currentHoleIndex = 0
            state.currentScreen = .record
            state.isScreenOff = false
            state.shotGpsCandidates = [:]
            state.selectedGpsCandidateIndex = [:]
            state.lastSavedFileName = fileName
        }
    }

    func goToHole(_ index: Int) {
        guard let round = state.round, round.holes.indices.contains(index) else { return }
        stateBridge.updateState { state in
            state.currentHoleIndex = index
            state.currentScreen = .record
        }
    }

    func nextHole() {
        goToHole(state.currentHoleIndex + 1)
    }

    func prevHole() {
        goToHole(state.currentHoleIndex - 1)
    }

    func updateHoleInfo(par: Int, distance: Int) {
        updateCurrentHoleAndSave { hole in
            let updatedShots = hole.shots.enumerated().map { idx, shot -> Shot in
                guard idx == 0 && shot.surface == .TEE else { return shot }
                var copy = shot
                copy.remainingDistanceYards = distance
                return copy
            }
            var copy = hole
            copy.par = par
            copy.totalDistance = distance
            copy.shots = updatedShots
            return copy
        }
    }

    func addShot() {
        let settings = state.userSettings
        updateCurrentHoleAndSave { hole in
            let newShot: Shot
            if let lastShot = hole.shots.last {
                if lastShot.penalty == .OB {
                    newShot = Shot(
                        clubName: lastShot.displayClubName,
                        remainingDistanceYards: lastShot.remainingDistanceYards,
                        puttDistanceMeters: lastShot.puttDistanceMeters,
                        surface: lastShot.surface,
                        slopes: lastShot.slopes,
                        missDirection: lastShot.missDirection
                    )
                } else if lastShot.surface == .GREEN {
                    newShot = Shot(
                        clubName: "PT",
                        puttDistanceMeters: 1.5,
                        surface: .GREEN
                    )
                } else {
                    let prevClubDist = settings.getDistanceForName(lastShot.displayClubName)
                    let calculatedRemaining = max(0, lastShot.remainingDistanceYards - prevClubDist)
                    let chosenClubName = settings.autoSelectNextClub
                        ? settings.getClosestClubSetting(remainingYards: calculatedRemaining).label
                        : lastShot.displayClubName
                    newShot = Shot(
                        clubName: chosenClubName,
                        remainingDistanceYards: calculatedRemaining,
                        surface: .FAIRWAY
                    )
                }
            } else {
                let defaultSetting: ClubSetting
                if hole.par == 3 {
                    defaultSetting = settings.getClosestClubSetting(remainingYards: hole.totalDistance)
                } else {
                    defaultSetting = settings.enabledClubSettings.first(where: { $0.label == "1W" })
                        ?? settings.getClosestClubSetting(remainingYards: hole.totalDistance)
                }
                newShot = Shot(
                    clubName: defaultSetting.label,
                    remainingDistanceYards: hole.totalDistance,
                    surface: .TEE
                )
            }

            var copy = hole
            copy.shots = hole.shots + [newShot]
            return copy
        }
    }

    /// OKパット1打を足して次のホールへ進む（最終ホールではその場で終える）。
    func recordConcededPuttAndNextHole() {
        let shouldGoNext = state.hasNextHole
        updateCurrentHoleAndSave { hole in
            let concededPutt = Shot(
                clubName: "PT",
                remainingDistanceYards: 0,
                puttDistanceMeters: 0.0,
                surface: .GREEN,
                isConceded: true
            )
            var copy = hole
            copy.shots = hole.shots + [concededPutt]
            return copy
        }
        if shouldGoNext {
            nextHole()
        }
    }

    func updateShot(_ updatedShot: Shot) {
        updateCurrentHoleAndSave { hole in
            let newShots = hole.shots.map { existing -> Shot in
                guard existing.id == updatedShot.id else { return existing }
                if existing.surface != .GREEN && updatedShot.surface == .GREEN {
                    var copy = updatedShot
                    copy.clubName = "PT"
                    return copy
                }
                return updatedShot
            }
            var copy = hole
            copy.shots = newShots
            return copy
        }
    }

    func removeShot(_ shotId: String) {
        stateBridge.updateState { state in
            state.shotGpsCandidates.removeValue(forKey: shotId)
            state.selectedGpsCandidateIndex.removeValue(forKey: shotId)
        }
        updateCurrentHoleAndSave { hole in
            var copy = hole
            copy.shots = hole.shots.filter { $0.id != shotId }
            return copy
        }
    }

    func updateShotLocation(shotId: String, coords: GpsCoordinates) {
        var appliedCandidateNumber = 1

        stateBridge.updateState { state in
            var updatedCandidates = state.shotGpsCandidates[shotId] ?? []
            updatedCandidates.append(coords)
            let selectedIdx = updatedCandidates.count - 1
            appliedCandidateNumber = selectedIdx + 1

            state.shotGpsCandidates[shotId] = updatedCandidates
            state.selectedGpsCandidateIndex[shotId] = selectedIdx

            guard let round = state.round else { return }
            let updatedHoles = round.holes.enumerated().map { idx, hole -> Hole in
                guard idx == state.currentHoleIndex else { return hole }
                let updatedShots = hole.shots.map { shot -> Shot in
                    guard shot.id == shotId else { return shot }
                    var copy = shot
                    copy.latitude = coords.latitude
                    copy.longitude = coords.longitude
                    copy.altitudeMeters = coords.altitudeMeters
                    return copy
                }
                var holeCopy = hole
                holeCopy.shots = updatedShots
                return holeCopy
            }

            var updatedRound = round
            updatedRound.holes = updatedHoles
            let savedFile = try? storage.saveRound(updatedRound)
            state.round = updatedRound
            state.lastSavedFileName = savedFile?.lastPathComponent ?? ""
        }

        _ = recordDevTestGpsMeasurement(coords: coords, shotId: shotId)
        emitGpsStatusMessage(coords, candidateNumber: appliedCandidateNumber)
    }

    func selectShotGpsCandidate(shotId: String, candidateIndex: Int) {
        var selectedCoords: GpsCoordinates?
        var appliedCandidateNumber: Int?

        stateBridge.updateState { state in
            let candidates = state.shotGpsCandidates[shotId] ?? []
            guard candidates.indices.contains(candidateIndex) else { return }
            let chosen = candidates[candidateIndex]
            selectedCoords = chosen
            appliedCandidateNumber = candidateIndex + 1
            state.selectedGpsCandidateIndex[shotId] = candidateIndex

            guard let round = state.round else { return }
            let updatedHoles = round.holes.enumerated().map { idx, hole -> Hole in
                guard idx == state.currentHoleIndex else { return hole }
                let updatedShots = hole.shots.map { shot -> Shot in
                    guard shot.id == shotId else { return shot }
                    var copy = shot
                    copy.latitude = chosen.latitude
                    copy.longitude = chosen.longitude
                    copy.altitudeMeters = chosen.altitudeMeters
                    return copy
                }
                var holeCopy = hole
                holeCopy.shots = updatedShots
                return holeCopy
            }

            var updatedRound = round
            updatedRound.holes = updatedHoles
            let savedFile = try? storage.saveRound(updatedRound)
            state.round = updatedRound
            state.lastSavedFileName = savedFile?.lastPathComponent ?? ""
        }

        guard let coordsToEmit = selectedCoords else { return }
        emitGpsStatusMessage(coordsToEmit, candidateNumber: appliedCandidateNumber)
    }

    @discardableResult
    func recordDevTestGpsMeasurement(coords: GpsCoordinates, shotId: String? = nil) -> URL? {
        let holeNum = state.currentHole?.holeNumber
        let savedFile = try? storage.saveDevTestGpsRecord(
            coords: coords,
            shotId: shotId,
            holeNumber: holeNum
        )
        let devNames = storage.listDevTestGpsFiles()
        stateBridge.updateState { state in
            state.devTestGpsFileNames = devNames
        }
        return savedFile
    }

    func emitGpsStatusMessage(_ coords: GpsCoordinates, candidateNumber: Int? = nil) {
        let currentHole = state.currentHole
        let anchor = currentHole?.anchorShot
        let relativePosText: String
        if let anchor, let anchorLat = anchor.latitude, let anchorLon = anchor.longitude {
            relativePosText = calculateRelativePositionText(
                targetLat: coords.latitude,
                targetLon: coords.longitude,
                targetAlt: coords.altitudeMeters,
                baseLat: anchorLat,
                baseLon: anchorLon,
                baseAlt: anchor.altitudeMeters
            )
        } else {
            let altText = coords.altitudeMeters != nil ? "高さ0m" : "高さ--"
            relativePosText = "東0m,北0m,\(altText)"
        }

        let candidatePrefix = candidateNumber.map { "[候補#\($0)採用] " } ?? ""
        let accText = coords.accuracyMeters.map { " (精度±\(Int($0))m)" } ?? ""
        let elapsedSecText = " / \(String(format: "%.1f", Double(coords.elapsedMillis) / 1000.0))秒"
        let sampleText = " / \(coords.sampleCount)件"
        let provisionalText: String
        if coords.metTargetAccuracy {
            provisionalText = ""
        } else if coords.sourceType == "CACHED_LAST_KNOWN" {
            provisionalText = " [暫定採用:キャッシュ50m以内]"
        } else {
            provisionalText = " [暫定採用:15m超]"
        }

        setStatusMessage(
            "\(candidatePrefix)GPS取得: \(relativePosText)\(accText)\(elapsedSecText)\(sampleText)\(provisionalText)"
        )
    }

    func handleLocationFetchResult(shotId: String, result: LocationFetchResult) {
        setFetchingLocation(false)
        switch result {
        case .success(let coords):
            updateShotLocation(shotId: shotId, coords: coords)
        case .permissionRequired:
            setStatusMessage("位置情報の権限が必要です。権限を許可してください。")
        case .locationDisabled:
            setStatusMessage("端末の位置情報（GPS）がオフになっています。")
        case .timeout:
            setStatusMessage("GPS取得がタイムアウトしました。屋外や見通しの良い場所で再試行してください。")
        case .error(let message):
            setStatusMessage("GPS取得エラー: \(message)")
        }
    }

    private func setStatusMessage(_ message: String) {
        stateBridge.updateState { state in
            state.statusMessage = message
        }
    }

    private func updateCurrentHoleAndSave(_ transform: (Hole) -> Hole) {
        stateBridge.updateState { state in
            guard let round = state.round else { return }
            let updatedHoles = round.holes.enumerated().map { idx, hole -> Hole in
                idx == state.currentHoleIndex ? transform(hole) : hole
            }
            var updatedRound = round
            updatedRound.holes = updatedHoles
            if round.id == TutorialData.roundId {
                // ガイド中のショット変更は保存しない。
                state.round = updatedRound
                return
            }
            let savedFile = try? storage.saveRound(updatedRound)
            let allRounds = storage.loadAllRounds()

            state.round = updatedRound
            state.lastSavedFileName = savedFile?.lastPathComponent ?? ""
            state.pastRounds = allRounds
        }
    }

    private static func todayIsoString() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }
}

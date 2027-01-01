import Foundation

@MainActor
final class SettingsAndIoHelper {
    private let storage: RoundStorage
    private let kmlExporter: KmlExporter
    private let kmlImporter: KmlImporter
    private let stateBridge: ViewModelStateBridge
    
    init(
        storage: RoundStorage,
        kmlExporter: KmlExporter,
        kmlImporter: KmlImporter,
        stateBridge: ViewModelStateBridge
    ) {
        self.storage = storage
        self.kmlExporter = kmlExporter
        self.kmlImporter = kmlImporter
        self.stateBridge = stateBridge
    }
    
    private var state: GolfUiState {
        stateBridge.getState()
    }
    
    private func isInBagClub(_ club: ClubSetting) -> Bool {
        club.enabled || club.label == "PT"
    }
    
    private func moveClubWithinGroup(
        settings: UserSettings,
        clubId: String,
        delta: Int
    ) -> UserSettings {
        guard delta != 0 else { return settings }
        let currentList = settings.clubSettings
        guard let targetClub = currentList.first(where: { $0.id == clubId }) else {
            return settings
        }
        let targetInBag = isInBagClub(targetClub)
        
        let groupIndices = currentList.indices.filter { idx in
            isInBagClub(currentList[idx]) == targetInBag
        }
        guard let currentGroupPos = groupIndices.firstIndex(where: { idx in
            currentList[idx].id == clubId
        }) else {
            return settings
        }
        
        let nextGroupPos = currentGroupPos + delta
        guard groupIndices.indices.contains(nextGroupPos) else { return settings }
        
        var reorderedGroupClubs = groupIndices.map { currentList[$0] }
        let movedClub = reorderedGroupClubs.remove(at: currentGroupPos)
        reorderedGroupClubs.insert(movedClub, at: nextGroupPos)
        
        var updatedList = currentList
        for (groupIdx, originalListIdx) in groupIndices.enumerated() {
            updatedList[originalListIdx] = reorderedGroupClubs[groupIdx]
        }
        
        var copy = settings
        copy.clubSettings = updatedList
        return copy
    }
    private func distinctById<T: Identifiable>(_ items: [T]) -> [T] where T.ID: Hashable {
        var seen = Set<T.ID>()
        return items.filter { seen.insert($0.id).inserted }
    }

    private func moveClubWithinGroupToIndex(
        settings: UserSettings,
        clubId: String,
        targetGroupIndex: Int
    ) -> UserSettings {
        let currentList = settings.clubSettings
        guard let targetClub = currentList.first(where: { $0.id == clubId }) else {
            return settings
        }
        let targetInBag = isInBagClub(targetClub)
        
        let groupIndices = currentList.indices.filter { idx in
            isInBagClub(currentList[idx]) == targetInBag
        }
        guard let currentGroupPos = groupIndices.firstIndex(where: { idx in
            currentList[idx].id == clubId
        }), !groupIndices.isEmpty else {
            return settings
        }
        
        let clampedTargetPos = min(max(targetGroupIndex, 0), groupIndices.count - 1)
        guard clampedTargetPos != currentGroupPos else { return settings }
        
        var reorderedGroupClubs = groupIndices.map { currentList[$0] }
        let movedClub = reorderedGroupClubs.remove(at: currentGroupPos)
        reorderedGroupClubs.insert(movedClub, at: clampedTargetPos)
        
        var updatedList = currentList
        for (groupIdx, originalListIdx) in groupIndices.enumerated() {
            updatedList[originalListIdx] = reorderedGroupClubs[groupIdx]
        }
        
        var copy = settings
        copy.clubSettings = updatedList
        return copy
    }
    
    func updateUserSettings(_ transform: (UserSettings) -> UserSettings) {
        stateBridge.updateState { state in
            let updated = transform(state.userSettings)
            // ガイド中のクラブ変更はサンドボックスとして扱い、実設定へ保存しない。
            if state.tutorialStep == nil {
                _ = try? storage.saveSettings(updated)
            }
            state.userSettings = updated
        }
    }
    
    func setKmlIconPattern(_ pattern: KmlIconPattern) {
        updateUserSettings { settings in
            var copy = settings
            copy.kmlIconPattern = pattern
            return copy
        }
    }
    
    func addCustomClub(label: String, defaultDistanceYards: Int) {
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        updateUserSettings { settings in
            let newSetting = ClubSetting(
                id: "CUSTOM_\(UUID().uuidString)",
                label: trimmed,
                enabled: true,
                defaultDistanceYards: defaultDistanceYards,
                isCustom: true
            )
            var copy = settings
            copy.clubSettings = settings.clubSettings + [newSetting]
            return copy
        }
    }
    
    func removeCustomClub(id: String) {
        updateUserSettings { settings in
            if let target = settings.clubSettings.first(where: { $0.id == id }), target.label == "PT" {
                return settings
            }
            var copy = settings
            copy.clubSettings = settings.clubSettings.filter { $0.id != id }
            return copy
        }
    }
    
    func restoreDefaultClubs() {
        updateUserSettings { settings in
            var copy = settings
            copy.clubSettings = UserSettings.defaultClubSettings()
            return copy
        }
    }
    
    func addWedgeClub(initialDegree: Int = 50, defaultDistanceYards: Int = 95) {
        let clampedDeg = min(max(initialDegree, 40), 70)
        updateUserSettings { settings in
            let baseLabel = "\(clampedDeg)°"
            let existingLabels = Set(settings.clubSettings.map(\.label))
            let uniqueLabel: String
            if !existingLabels.contains(baseLabel) {
                uniqueLabel = baseLabel
            } else {
                var candidate = clampedDeg + 1
                while candidate <= 70 && existingLabels.contains("\(candidate)°") {
                    candidate += 1
                }
                if candidate <= 70 && !existingLabels.contains("\(candidate)°") {
                    uniqueLabel = "\(candidate)°"
                } else {
                    uniqueLabel = "\(clampedDeg)°_\(settings.clubSettings.count + 1)"
                }
            }
            
            let newWedge = ClubSetting(
                id: "WEDGE_\(UUID().uuidString)",
                label: uniqueLabel,
                enabled: true,
                defaultDistanceYards: defaultDistanceYards,
                isCustom: true,
                isWedgeDegree: true
            )
            
            var list = settings.clubSettings
            let lastWedgeIdx = list.lastIndex { $0.isWedgeDegree || $0.label.hasSuffix("°") }
            let pwIdx = list.firstIndex { $0.label == "PW" }
            let insertAt: Int
            if let lastWedgeIdx {
                insertAt = lastWedgeIdx + 1
            } else if let pwIdx {
                insertAt = pwIdx + 1
            } else {
                insertAt = list.count
            }
            list.insert(newWedge, at: insertAt)
            
            var copy = settings
            copy.isWedgeDegreeMode = true
            copy.clubSettings = list
            return copy
        }
    }
    
    func updateWedgeDegree(clubId: String, deltaDegrees: Int) {
        updateUserSettings { settings in
            let updated = settings.clubSettings.map { cs -> ClubSetting in
                guard cs.id == clubId && (cs.isWedgeDegree || cs.label.hasSuffix("°")) else {
                    return cs
                }
                let rawDeg = cs.label.replacingOccurrences(of: "°", with: "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let currentDeg = Int(rawDeg) ?? 52
                let nextDeg = min(max(currentDeg + deltaDegrees, 40), 70)
                var copy = cs
                copy.label = "\(nextDeg)°"
                copy.isWedgeDegree = true
                return copy
            }
            var copy = settings
            copy.clubSettings = updated
            return copy
        }
    }
    
    func moveClubUpInGroup(clubId: String) {
        updateUserSettings { moveClubWithinGroup(settings: $0, clubId: clubId, delta: -1) }
    }
    
    func moveClubDownInGroup(clubId: String) {
        updateUserSettings { moveClubWithinGroup(settings: $0, clubId: clubId, delta: 1) }
    }
    
    func moveClubInGroupToIndex(clubId: String, targetGroupIndex: Int) {
        updateUserSettings { moveClubWithinGroupToIndex(settings: $0, clubId: clubId, targetGroupIndex: targetGroupIndex) }
    }
    
    func moveClubUp(index: Int) {
        updateUserSettings { settings in
            guard settings.clubSettings.indices.contains(index) else { return settings }
            return moveClubWithinGroup(settings: settings, clubId: settings.clubSettings[index].id, delta: -1)
        }
    }
    
    func moveClubDown(index: Int) {
        updateUserSettings { settings in
            guard settings.clubSettings.indices.contains(index) else { return settings }
            return moveClubWithinGroup(settings: settings, clubId: settings.clubSettings[index].id, delta: 1)
        }
    }
    
    func toggleWedgeDegreeMode(enabled: BooleanLiteralType) {
        updateUserSettings { settings in
            let currentList = settings.clubSettings
            var copy = settings
            
            if enabled {
                let awSwClubs = currentList.filter {
                    $0.label == "AW" || $0.label == "SW" || $0.id == "STD_AW" || $0.id == "STD_SW"
                }
                var newClubList = currentList.filter {
                    !($0.label == "AW" || $0.label == "SW" || $0.id == "STD_AW" || $0.id == "STD_SW")
                }
                
                let degreeWedgesToUse = settings.savedDegreeWedgeBackup.isEmpty
                ? UserSettings.initialDegreeWedges()
                : settings.savedDegreeWedgeBackup
                
                if let ptIndex = newClubList.firstIndex(where: { $0.label == "PT" }) {
                    newClubList.insert(contentsOf: degreeWedgesToUse, at: ptIndex)
                } else {
                    newClubList.append(contentsOf: degreeWedgesToUse)
                }
                
                copy.isWedgeDegreeMode = true
                copy.clubSettings = distinctById(newClubList)
                if !awSwClubs.isEmpty {
                    copy.savedAwSwBackup = awSwClubs
                }
            } else {
                let degreeWedges = currentList.filter(\.isWedgeDegree)
                var newClubList = currentList.filter { !$0.isWedgeDegree }
                
                let awSwToRestore = settings.savedAwSwBackup.isEmpty
                ? [
                    ClubSetting(id: "STD_AW", label: "AW", enabled: true, defaultDistanceYards: 90),
                    ClubSetting(id: "STD_SW", label: "SW", enabled: true, defaultDistanceYards: 75)
                ]
                : settings.savedAwSwBackup
                
                if let ptIndex = newClubList.firstIndex(where: { $0.label == "PT" }) {
                    newClubList.insert(contentsOf: awSwToRestore, at: ptIndex)
                } else {
                    newClubList.append(contentsOf: awSwToRestore)
                }
                
                copy.isWedgeDegreeMode = false
                copy.clubSettings = distinctById(newClubList)
                if !degreeWedges.isEmpty {
                    copy.savedDegreeWedgeBackup = degreeWedges
                }
            }
            return copy
        }
    }
    
    func getRoundData(fileName: String) -> Round? {
        storage.loadRound(fileName: fileName)
    }
    
    func deleteFile(fileName: String) {
        let deleted = deleteStoredFile(relativeOrName: fileName, subDirectory: nil)
        let files = storage.listSavedFiles()
        let rounds = storage.loadAllRounds()
        stateBridge.updateState { state in
            state.savedFileNames = files
            state.pastRounds = rounds
            if state.lastSavedFileName == fileName {
                state.lastSavedFileName = ""
            }
            state.statusMessage = deleted ? "削除しました: \(fileName)" : "削除に失敗しました: \(fileName)"
        }
    }
    
    func getSavedKmlFile(fileName: String) -> URL? {
        let fm = FileManager.default
        let candidates = [
            fm.urls(for: .documentDirectory, in: .userDomainMask).first?.appendingPathComponent("kml").appendingPathComponent(fileName),
            fm.urls(for: .documentDirectory, in: .userDomainMask).first?.appendingPathComponent(fileName)
        ].compactMap { $0 }
        return candidates.first(where: { fm.fileExists(atPath: $0.path) })
    }
    
    func deleteDevTestGpsFile(fileName: String) {
        let deleted = deleteStoredFile(relativeOrName: fileName, subDirectory: RoundStorage.DEVTEST_GPS_PREFIX)
        let files = storage.listDevTestGpsFiles()
        stateBridge.updateState { state in
            state.devTestGpsFileNames = files
            state.statusMessage = deleted ? "GPSログを削除しました: \(fileName)" : "GPSログの削除に失敗しました: \(fileName)"
        }
    }
    
    func deleteKmlFile(fileName: String) {
        let deleted = deleteStoredFile(relativeOrName: fileName, subDirectory: "kml")
        let files = storage.listSavedKmlFiles()
        stateBridge.updateState { state in
            state.savedKmlFileNames = files
            state.statusMessage = deleted ? "KMLを削除しました: \(fileName)" : "KMLの削除に失敗しました: \(fileName)"
        }
    }
    
    func exportRoundKml() -> URL? {
        guard let round = state.round else { return nil }
        let baseName = "\(round.date)_\(round.courseName)"
        let kmlContent = kmlExporter.exportRound(round: round, settings: state.userSettings)
        let savedUrl = writeKmlFile(baseName: baseName, kmlContent: kmlContent)
        let files = storage.listSavedKmlFiles()
        stateBridge.updateState { state in
            state.savedKmlFileNames = files
            state.lastExportedKmlFile = savedUrl
            state.statusMessage = savedUrl != nil
            ? "KMLを書き出しました: \(savedUrl!.lastPathComponent)"
            : "KMLの書き出しに失敗しました"
        }
        return savedUrl
    }
    
    func exportCurrentHoleKml() -> URL? {
        guard let round = state.round, let hole = state.currentHole else { return nil }
        let baseName = "\(round.date)_\(round.courseName)_H\(hole.holeNumber)"
        let kmlContent = kmlExporter.exportRound(round: round, settings: state.userSettings)
        let savedUrl = writeKmlFile(baseName: baseName, kmlContent: kmlContent)
        let files = storage.listSavedKmlFiles()
        stateBridge.updateState { state in
            state.savedKmlFileNames = files
            state.lastExportedKmlFile = savedUrl
            state.statusMessage = savedUrl != nil
            ? "ホールKMLを書き出しました: \(savedUrl!.lastPathComponent)"
            : "ホールKMLの書き出しに失敗しました"
        }
        return savedUrl
    }
    
    func importKmlData(_ data: Data, fileName: String) {
        guard let baseRound = state.round else {
            stateBridge.updateState { state in
                state.statusMessage = "取り込み先のラウンドがありません"
            }
            return
        }
        do {
            let result = try kmlImporter.importFromBytes(bytes: data, fileName: fileName, targetRound: baseRound)
            let updatedRound = result.updatedRound
            let savedUrl = try? storage.saveRound(updatedRound)
            let files = storage.listSavedFiles()
            let rounds = storage.loadAllRounds()
            stateBridge.updateState { state in
                state.savedFileNames = files
                state.pastRounds = rounds
                state.round = updatedRound
                state.currentHoleIndex = 0
                state.lastSavedFileName = savedUrl?.lastPathComponent ?? fileName
                state.statusMessage = "KMLを取り込みました: \(fileName)"
            }
        } catch {
            stateBridge.updateState { state in
                state.statusMessage = "KMLの取り込みに失敗しました: \(error.localizedDescription)"
            }
        }
    }
    
    private func deleteStoredFile(relativeOrName: String, subDirectory: String?) -> Bool {
        let fm = FileManager.default
        guard let docDir = fm.urls(for: .documentDirectory, in: .userDomainMask).first else { return false }
        let target = subDirectory.map { docDir.appendingPathComponent($0).appendingPathComponent(relativeOrName) }
        ?? docDir.appendingPathComponent(relativeOrName)
        guard fm.fileExists(atPath: target.path) else { return false }
        return (try? fm.removeItem(at: target)) != nil
    }
    
    private func writeKmlFile(baseName: String, kmlContent: String) -> URL? {
        let fm = FileManager.default
        guard let docDir = fm.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }
        let dir = docDir.appendingPathComponent("kml", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let safeBase = baseName.replacingOccurrences(of: "/", with: "_")
        let url = dir.appendingPathComponent("\(safeBase).kml")
        guard let data = kmlContent.data(using: .utf8) else { return nil }
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}

import Foundation
import Observation
import FirebaseAuth
import FirebaseFirestore

enum Screen: String, Equatable, Sendable {
    case topMenu
    case start
    case courseManager
    case settings
    case fileManager
    case record
    case scorecard
}

enum PastStatsSortKey: String, CaseIterable, Equatable, Sendable {
    case dateDesc
    case dateAsc
    case courseName

    var label: String {
        switch self {
        case .dateDesc: return "日付 (新しい順)"
        case .dateAsc: return "日付 (古い順)"
        case .courseName: return "コース別"
        }
    }
}

enum StatsScoreFilter: String, CaseIterable, Equatable, Sendable {
    case all
}

struct GolfUiState: Equatable {
    var currentScreen: Screen = .topMenu
    var round: Round? = nil
    var currentHoleIndex: Int = 0
    var savedFileNames: [String] = []
    var savedKmlFileNames: [String] = []
    var savedCourses: [GolfCourse] = []
    var courseSearchQuery: String = ""
    var selectedCourseTeeFilter: String = "すべて"
    var lastSavedFileName: String = ""
    var lastExportedKmlFile: URL? = nil
    var isFetchingLocation: Bool = false
    var shotGpsCandidates: [String: [GpsCoordinates]] = [:]
    var selectedGpsCandidateIndex: [String: Int] = [:]
    var isSyncingRound: Bool = false
    var isExtractingScorecard: Bool = false
    var pendingScorecardCourse: GolfCourse? = nil
    var pendingScorecardReviewMeta: ScorecardReviewMetadata? = nil
    var isScreenOff: Bool = false
    var devTestGpsFileNames: [String] = []
    var statusMessage: String? = nil
    var userSettings: UserSettings = UserSettings()
    var pastRounds: [Round] = []
    var pastStatsSortKey: PastStatsSortKey = .dateDesc
    var pastStatsCourseFilter: String = "すべて"
    var isSignedIn: Bool = false
    var authDisplayName: String? = nil
    var authEmail: String? = nil
    var authUid: String? = nil
    var isAuthLoading: Bool = false
    var authErrorMessage: String? = nil
    var tutorialKind: TutorialKind? = nil
    var tutorialStep: TutorialStep? = nil
    var tutorialGuideClubId: String? = nil
    var showTutorialWelcome: Bool = false

    var currentHole: Hole? {
        guard let round, round.holes.indices.contains(currentHoleIndex) else { return nil }
        return round.holes[currentHoleIndex]
    }

    var hasPrevHole: Bool {
        currentHoleIndex > 0
    }

    var hasNextHole: Bool {
        guard let round else { return false }
        return currentHoleIndex < round.holes.count - 1
    }

    var filteredCourses: [GolfCourse] {
        let q = courseSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return savedCourses.filter { course in
            let matchesTee = selectedCourseTeeFilter == "すべて" ||
                course.teeNames.contains(selectedCourseTeeFilter)
            let matchesQuery = q.isEmpty ||
                course.name.lowercased().contains(q) ||
                course.subCourses.contains { $0.name.lowercased().contains(q) } ||
                course.teeNames.contains { $0.lowercased().contains(q) }
            return matchesTee && matchesQuery
        }
    }

    var sortedPastRounds: [Round] {
        let filtered: [Round]
        if pastStatsCourseFilter == "すべて" {
            filtered = pastRounds
        } else {
            filtered = pastRounds.filter { $0.courseName == pastStatsCourseFilter }
        }
        switch pastStatsSortKey {
        case .dateDesc:
            return filtered.sorted { $0.date > $1.date }
        case .dateAsc:
            return filtered.sorted { $0.date < $1.date }
        case .courseName:
            return filtered.sorted {
                if $0.courseName == $1.courseName {
                    return $0.date < $1.date
                }
                return $0.courseName < $1.courseName
            }
        }
    }
}

@MainActor
struct ViewModelStateBridge {
    let getState: () -> GolfUiState
    let updateState: ((inout GolfUiState) -> Void) -> Void
}

@MainActor
@Observable
final class RoundViewModel {
    @ObservationIgnored private let storage: RoundStorage
    @ObservationIgnored private let kmlExporter: KmlExporter
    @ObservationIgnored private let kmlImporter: KmlImporter
    @ObservationIgnored private let scorecardExtractor: GeminiScorecardExtractor?

    @ObservationIgnored private let firebaseAuth: Auth
    @ObservationIgnored private let firestore: Firestore

    private(set) var uiState: GolfUiState

    @ObservationIgnored private var stateBridge: ViewModelStateBridge!
    @ObservationIgnored private var authAndStatsHelper: AuthAndStatsHelper!
    @ObservationIgnored private var courseManagementHelper: CourseManagementHelper!
    @ObservationIgnored private var settingsAndIoHelper: SettingsAndIoHelper!
    @ObservationIgnored private var roundRecordHelper: RoundRecordHelper!
    @ObservationIgnored private var tutorialHelper: TutorialHelper!

    @ObservationIgnored private var authStateHandle: AuthStateDidChangeListenerHandle?
    @ObservationIgnored private var authRefForCleanup: Auth?

    init(
        storage: RoundStorage,
        kmlExporter: KmlExporter? = nil,
        kmlImporter: KmlImporter? = nil,
        scorecardExtractor: GeminiScorecardExtractor? = nil,
        firebaseAuth: Auth? = nil,
        firestore: Firestore? = nil
    ) {
        let resolvedKmlExporter = kmlExporter ?? KmlExporter()
        let resolvedKmlImporter = kmlImporter ?? KmlImporter()
        let resolvedAuth = firebaseAuth ?? Auth.auth()
        let resolvedFirestore = firestore ?? Firestore.firestore()

        self.storage = storage
        self.kmlExporter = resolvedKmlExporter
        self.kmlImporter = resolvedKmlImporter
        self.scorecardExtractor = scorecardExtractor
        self.firebaseAuth = resolvedAuth
        self.firestore = resolvedFirestore
        self.authRefForCleanup = resolvedAuth

        let initialSavedFiles = storage.listSavedFiles()
        let initialKmlFiles = storage.listSavedKmlFiles()
        let initialCourses = storage.loadCourses()
        let initialDevFiles = storage.listDevTestGpsFiles()
        let initialSettings = storage.loadSettings()
        let initialPastRounds = storage.loadAllRounds()

        var initialState = GolfUiState(
            savedFileNames: initialSavedFiles,
            savedKmlFileNames: initialKmlFiles,
            savedCourses: initialCourses,
            devTestGpsFileNames: initialDevFiles,
            userSettings: initialSettings,
            pastRounds: initialPastRounds
        )
        let currentUser = resolvedAuth.currentUser
        initialState.isSignedIn = (currentUser != nil)
        initialState.authDisplayName = currentUser?.displayName
        initialState.authEmail = currentUser?.email
        initialState.authUid = currentUser?.uid
        self.uiState = initialState

        let bridge = ViewModelStateBridge(
            getState: { [weak self] in
                self?.uiState ?? GolfUiState()
            },
            updateState: { [weak self] mutate in
                guard let self else { return }
                mutate(&self.uiState)
            }
        )
        self.stateBridge = bridge
        self.authAndStatsHelper = AuthAndStatsHelper(
            firebaseAuth: resolvedAuth,
            firestore: resolvedFirestore,
            stateBridge: bridge
        )
        self.courseManagementHelper = CourseManagementHelper(
            storage: storage,
            scorecardExtractor: scorecardExtractor,
            stateBridge: bridge
        )
        self.settingsAndIoHelper = SettingsAndIoHelper(
            storage: storage,
            kmlExporter: resolvedKmlExporter,
            kmlImporter: resolvedKmlImporter,
            stateBridge: bridge
        )
        self.roundRecordHelper = RoundRecordHelper(
            storage: storage,
            stateBridge: bridge
        )
        self.tutorialHelper = TutorialHelper(
            storage: storage,
            stateBridge: bridge
        )

        self.authStateHandle = resolvedAuth.addStateDidChangeListener { [weak self] _, user in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.uiState.isSignedIn = (user != nil)
                self.uiState.authDisplayName = user?.displayName
                self.uiState.authEmail = user?.email
                self.uiState.authUid = user?.uid
                self.tutorialHelper.maybeShowWelcome()
            }
        }
        tutorialHelper.maybeShowWelcome()
    }
    
    func stopAuthListener() {
        if let handle = authStateHandle, let auth = authRefForCleanup {
            auth.removeStateDidChangeListener(handle)
        }
        authStateHandle = nil
        authRefForCleanup = nil
    }

    func startTutorial(kind: TutorialKind, returnScreen: Screen) {
        Task { @MainActor [weak self] in
            await self?.tutorialHelper.start(kind: kind, returnScreen: returnScreen)
        }
    }
    func endTutorial(completed: Bool = false) { tutorialHelper.end(completed: completed) }
    func dismissTutorialWelcome() { tutorialHelper.dismissWelcome() }
    func onTutorialEvent(_ event: TutorialEvent) { tutorialHelper.handleEvent(event) }
    func resetTutorialHole() { tutorialHelper.resetCurrentHole() }
    func validateTutorialPhotoSelection(assetIds: [String?]) -> Bool {
        tutorialHelper.validatePhotoSelection(assetIds: assetIds)
    }
    var isTutorialActive: Bool { tutorialHelper.isActive }

    func recordCupIn() {
        if tutorialHelper.handleCupIn() { return }
        nextHole()
    }

    func refreshAuthUser() { authAndStatsHelper.refreshAuthUser() }
    func setAuthLoading(_ loading: Bool) { authAndStatsHelper.setAuthLoading(loading) }
    func setAuthError(_ message: String?) { authAndStatsHelper.setAuthError(message) }

    func clearStatusMessage() {
        uiState.statusMessage = nil
    }
    func loadSavedRound(_ fileName: String) {
        if tutorialHelper.isActive {
            setStatusMessage("ガイド中は保存済みラウンドを開けません。")
            return
        }
        roundRecordHelper.loadSavedRound(fileName)
    }
    func setStatusMessage(_ message: String) {
        uiState.statusMessage = message
    }

    func clearPendingScorecardReview() {
        // ガイドの保存手順では、編集シートを閉じても読み取り結果を残して再表示できるようにする。
        if uiState.tutorialStep == .courseSave { return }
        courseManagementHelper.clearPendingScorecardReview()
    }
    /// ガイド中だけ出る「ガイド用画像を使用」ボタン用。アルバム選択を経由しない。
    func useTutorialScorecardImage() {
        courseManagementHelper.useTutorialScorecardImage()
        tutorialHelper.afterPhotoExtracted()
    }

    func extractCourseFromScorecardUris(_ imageUris: [String]) {
        if tutorialHelper.isActive {
            let step = uiState.tutorialStep
            if step != .coursePhotoPick && step != .coursePhotoAlbum {
                setStatusMessage("ガイドの指示に沿って、スコアカード画像を選んでください。")
                return
            }
        }
        courseManagementHelper.extractCourseFromScorecardUris(imageUris)
        tutorialHelper.afterPhotoExtracted()
    }

    func syncRoundToFirestore(targetRound: Round? = nil) {
        if tutorialHelper.isActive {
            setStatusMessage("ガイド中のラウンドは保存・同期されません。")
            return
        }
        authAndStatsHelper.syncRoundToFirestore(targetRound: targetRound)
    }

    /// アカウント削除用。users/{uid} と users/{uid}/rounds/* を消す（Auth削除より先に呼ぶ）。
    func deleteCloudData(uid: String) async throws {
        try await authAndStatsHelper.deleteCloudData(uid: uid)
    }

    func setFetchingLocation(_ fetching: Bool) { roundRecordHelper.setFetchingLocation(fetching) }
    func setScreenOff(_ screenOff: Bool) { roundRecordHelper.setScreenOff(screenOff) }

    func setCourseSearchQuery(_ query: String) { courseManagementHelper.setCourseSearchQuery(query) }
    func setCourseTeeFilter(_ tee: String) { courseManagementHelper.setCourseTeeFilter(tee) }
    func saveOrUpdateCourse(_ course: GolfCourse) {
        courseManagementHelper.saveOrUpdateCourse(course)
        tutorialHelper.afterCourseSaved()
    }
    func deleteCourse(_ courseId: String) {
        if tutorialHelper.isActive {
            setStatusMessage("ガイド中はコースを削除できません。")
            return
        }
        courseManagementHelper.deleteCourse(courseId)
    }
    func toggleCourseFavorite(_ courseId: String) {
        if tutorialHelper.isActive {
            setStatusMessage("ガイド中はお気に入りを変更できません。")
            return
        }
        courseManagementHelper.toggleCourseFavorite(courseId)
    }
    func applyScorecardDraft(_ draft: ScorecardDraft) { courseManagementHelper.applyScorecardDraft(draft) }

    func startRoundFromSavedCourse(
        date: String,
        course: GolfCourse,
        frontSubCourseId: String,
        backSubCourseId: String,
        selectedTee: String,
        weather: WeatherCondition = .SUNNY,
        wind: WindStrength = .LIGHT
    ) {
        if tutorialHelper.isActive {
            setStatusMessage("ガイド中はラウンドを開始できません。")
            return
        }
        roundRecordHelper.startRoundFromSavedCourse(
            date: date,
            course: course,
            frontSubCourseId: frontSubCourseId,
            backSubCourseId: backSubCourseId,
            selectedTee: selectedTee,
            weather: weather,
            wind: wind
        )
    }

    func startTestRound() {
        if tutorialHelper.isActive {
            setStatusMessage("ガイド中はテストラウンドを開始できません。")
            return
        }
        roundRecordHelper.startTestRound()
    }
    func getSavedKmlFile(_ fileName: String) -> URL? { settingsAndIoHelper.getSavedKmlFile(fileName: fileName) }
    func exportCurrentRoundJsonFile() -> URL? {
        if tutorialHelper.isActive {
            setStatusMessage("ガイド中のラウンドは保存・出力されません。")
            return nil
        }
        guard let round = uiState.round else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(round) else { return nil }

        let fm = FileManager.default
        guard let docDir = fm.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }
        let safeName = "\(round.date)_\(round.courseName)".replacingOccurrences(of: "/", with: "_")
        let url = docDir.appendingPathComponent("\(safeName).json")
        do {
            try data.write(to: url, options: .atomic)
            uiState.statusMessage = "JSONを書き出しました: \(url.lastPathComponent)"
            return url
        } catch {
            uiState.statusMessage = "JSONの書き出しに失敗しました: \(error.localizedDescription)"
            return nil
        }
    }

    func navigateTo(_ screen: Screen) {
        if tutorialHelper.isActive {
            setStatusMessage("ガイド中は画面を移動できません。終了する場合は「ガイドを終了」を押してください。")
            return
        }
        let updatedFiles: [String]
        if screen == .start || screen == .fileManager || screen == .topMenu {
            updatedFiles = storage.listSavedFiles()
        } else {
            updatedFiles = uiState.savedFileNames
        }

        let updatedKmls: [String]
        if screen == .fileManager || screen == .record || screen == .topMenu {
            updatedKmls = storage.listSavedKmlFiles()
        } else {
            updatedKmls = uiState.savedKmlFileNames
        }

        let updatedCourses: [GolfCourse]
        if screen == .courseManager || screen == .start {
            updatedCourses = storage.loadCourses()
        } else {
            updatedCourses = uiState.savedCourses
        }

        let updatedDevTestFiles: [String]
        if screen == .fileManager || screen == .record || screen == .topMenu {
            updatedDevTestFiles = storage.listDevTestGpsFiles()
        } else {
            updatedDevTestFiles = uiState.devTestGpsFileNames
        }

        let user = firebaseAuth.currentUser
        uiState.currentScreen = screen
        uiState.isScreenOff = (screen == .record) ? uiState.isScreenOff : false
        uiState.savedFileNames = updatedFiles
        uiState.savedKmlFileNames = updatedKmls
        uiState.savedCourses = updatedCourses
        uiState.devTestGpsFileNames = updatedDevTestFiles
        uiState.isSignedIn = (user != nil)
        uiState.authDisplayName = user?.displayName
        uiState.authEmail = user?.email
        uiState.authUid = user?.uid
    }

    func startNewRound(
        date: String,
        route: TomeiCourseRoute,
        weather: WeatherCondition = .SUNNY,
        wind: WindStrength = .LIGHT
    ) {
        if tutorialHelper.isActive {
            setStatusMessage("ガイド中は別のラウンドを開始できません。")
            return
        }
        roundRecordHelper.startNewRound(date: date, route: route, weather: weather, wind: wind)
    }

    func getRoundData(fileName: String) -> Round? { settingsAndIoHelper.getRoundData(fileName: fileName) }
    func deleteFile(fileName: String) {
        if tutorialHelper.isActive { return }
        settingsAndIoHelper.deleteFile(fileName: fileName)
    }
    func deleteKmlFile(fileName: String) {
        if tutorialHelper.isActive { return }
        settingsAndIoHelper.deleteKmlFile(fileName: fileName)
    }
    
    func updateUserSettings(_ transform: @escaping (UserSettings) -> UserSettings) {
        settingsAndIoHelper.updateUserSettings(transform)
        tutorialHelper.evaluateProgress()
    }
    func setKmlIconPattern(_ pattern: KmlIconPattern) { settingsAndIoHelper.setKmlIconPattern(pattern) }
    func addCustomClub(label: String, defaultDistanceYards: Int) {
        let previousClubIds = Set(uiState.userSettings.clubSettings.map(\.id))
        settingsAndIoHelper.addCustomClub(label: label, defaultDistanceYards: defaultDistanceYards)
        tutorialHelper.afterClubAdded(previousClubIds: previousClubIds)
    }
    func removeCustomClub(_ id: String) {
        settingsAndIoHelper.removeCustomClub(id: id)
        tutorialHelper.afterClubRemoved(clubId: id)
    }
    func restoreDefaultClubs() { settingsAndIoHelper.restoreDefaultClubs() }
    func addWedgeClub(initialDegree: Int = 50, defaultDistanceYards: Int = 95) {
        settingsAndIoHelper.addWedgeClub(initialDegree: initialDegree, defaultDistanceYards: defaultDistanceYards)
    }
    func updateWedgeDegree(clubId: String, deltaDegrees: Int) {
        settingsAndIoHelper.updateWedgeDegree(clubId: clubId, deltaDegrees: deltaDegrees)
    }
    func moveClubUpInGroup(_ clubId: String) { settingsAndIoHelper.moveClubUpInGroup(clubId: clubId) }
    func moveClubDownInGroup(_ clubId: String) { settingsAndIoHelper.moveClubDownInGroup(clubId: clubId) }
    func moveClubInGroupToIndex(clubId: String, targetGroupIndex: Int) {
        settingsAndIoHelper.moveClubInGroupToIndex(clubId: clubId, targetGroupIndex: targetGroupIndex)
    }
    func moveClubUp(_ index: Int) { settingsAndIoHelper.moveClubUp(index: index) }
    func moveClubDown(_ index: Int) { settingsAndIoHelper.moveClubDown(index: index) }
    func toggleWedgeDegreeMode(_ enabled: Bool) { settingsAndIoHelper.toggleWedgeDegreeMode(enabled: enabled) }

    func setPastStatsSort(_ sortKey: PastStatsSortKey) {
        uiState.pastStatsSortKey = sortKey
    }

    func setPastStatsCourseFilter(_ filter: String) {
        uiState.pastStatsCourseFilter = filter
    }

    func goToHole(_ index: Int) {
        if tutorialHelper.isActive {
            setStatusMessage("ガイド中はホールを直接移動できません。")
            return
        }
        roundRecordHelper.goToHole(index)
    }
    func nextHole() {
        if tutorialHelper.handleNextHole() { return }
        roundRecordHelper.nextHole()
    }
    func prevHole() {
        if tutorialHelper.isActive {
            setStatusMessage("ガイド中は前のホールへ戻れません。困ったときは「このホールをやり直す」を押してください。")
            return
        }
        roundRecordHelper.prevHole()
    }
    func updateHoleInfo(par: Int, distance: Int) {
        if tutorialHelper.isActive {
            setStatusMessage("ガイド中はホールのパー・距離を変更できません。")
            return
        }
        roundRecordHelper.updateHoleInfo(par: par, distance: distance)
    }
    func addShot() {
        if !tutorialHelper.canAddShot() { return }
        roundRecordHelper.addShot()
        tutorialHelper.evaluateProgress()
    }
    func recordConcededPuttAndNextHole() {
        if !tutorialHelper.canConcedePutt() { return }
        roundRecordHelper.recordConcededPuttAndNextHole()
        tutorialHelper.afterConcedePutt()
    }
    func updateShot(_ updatedShot: Shot) {
        roundRecordHelper.updateShot(updatedShot)
        tutorialHelper.evaluateProgress()
    }
    func updateShotLocation(shotId: String, coords: GpsCoordinates) {
        if tutorialHelper.isActive { return }
        roundRecordHelper.updateShotLocation(shotId: shotId, coords: coords)
    }
    func selectShotGpsCandidate(shotId: String, candidateIndex: Int) {
        if tutorialHelper.isActive { return }
        roundRecordHelper.selectShotGpsCandidate(shotId: shotId, candidateIndex: candidateIndex)
    }
    func recordDevTestGpsMeasurement(coords: GpsCoordinates, shotId: String? = nil) -> URL? {
        if tutorialHelper.isActive { return nil }
        return roundRecordHelper.recordDevTestGpsMeasurement(coords: coords, shotId: shotId)
    }
    func emitGpsStatusMessage(_ coords: GpsCoordinates, candidateNumber: Int? = nil) {
        if tutorialHelper.isActive { return }
        roundRecordHelper.emitGpsStatusMessage(coords, candidateNumber: candidateNumber)
    }
    func handleLocationFetchResult(shotId: String, result: LocationFetchResult) {
        if tutorialHelper.isActive {
            roundRecordHelper.setFetchingLocation(false)
            return
        }
        roundRecordHelper.handleLocationFetchResult(shotId: shotId, result: result)
    }
    func removeShot(_ shotId: String) {
        if !tutorialHelper.canRemoveShot() { return }
        roundRecordHelper.removeShot(shotId)
    }

    func exportRoundKml() -> URL? {
        if tutorialHelper.isActive {
            setStatusMessage("ガイド中のラウンドは出力されません。")
            return nil
        }
        return settingsAndIoHelper.exportRoundKml()
    }
    func exportCurrentHoleKml() -> URL? {
        if tutorialHelper.isActive {
            setStatusMessage("ガイド中のラウンドは出力されません。")
            return nil
        }
        return settingsAndIoHelper.exportCurrentHoleKml()
    }
    func importKmlData(_ data: Data, fileName: String) {
        if tutorialHelper.isActive {
            setStatusMessage("ガイド中はKMLを取り込めません。")
            return
        }
        settingsAndIoHelper.importKmlData(data, fileName: fileName)
    }
}

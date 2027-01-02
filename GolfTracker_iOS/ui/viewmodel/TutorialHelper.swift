import Foundation
import Photos
import UIKit

/**
 * 操作ガイドの進行とサンドボックスの出入りを担当する。
 *
 * ガイド開始時に現在の画面・ラウンド・コース一覧・クラブ設定を退避し、
 * ガイド中はメモリ上のコピーだけを操作する。終了・完了時は退避した状態へ戻す。
 * 保存抑止そのものは各Helper側でも行い、アプリが途中で終了しても実データが残らないようにする。
 * 進行・文言はAndroid版（TutorialHelper.kt）と同一にそろえる。
 */
@MainActor
final class TutorialHelper {
    private struct Snapshot {
        let screen: Screen
        let round: Round?
        let currentHoleIndex: Int
        let savedFileNames: [String]
        let savedKmlFileNames: [String]
        let savedCourses: [GolfCourse]
        let courseSearchQuery: String
        let selectedCourseTeeFilter: String
        let lastSavedFileName: String
        let lastExportedKmlFile: URL?
        let pendingScorecardCourse: GolfCourse?
        let pendingScorecardReviewMeta: ScorecardReviewMetadata?
        let devTestGpsFileNames: [String]
        let shotGpsCandidates: [String: [GpsCoordinates]]
        let selectedGpsCandidateIndex: [String: Int]
        let statusMessage: String?
        let userSettings: UserSettings
        let pastRounds: [Round]
    }

    private let storage: RoundStorage
    private let stateBridge: ViewModelStateBridge

    private var snapshot: Snapshot? = nil
    private var secondShotInitialClub: String? = nil
    private var isStarting: Bool = false
    /// アルバムへ保存したガイド用画像のasset識別子。選択確認に使う。
    private var guidePhotoAssetId: String? = nil

    init(storage: RoundStorage, stateBridge: ViewModelStateBridge) {
        self.storage = storage
        self.stateBridge = stateBridge
    }

    private var state: GolfUiState { stateBridge.getState() }
    var isActive: Bool { state.tutorialStep != nil }

    func maybeShowWelcome() {
        let current = state
        if current.tutorialStep != nil || current.showTutorialWelcome { return }
        if !current.isSignedIn { return }
        if storage.isTutorialSeen() { return }
        let hasExistingData = !current.pastRounds.isEmpty
            || current.savedCourses.contains { $0.id != "preset_tomei_cc" }
        if hasExistingData { return }
        stateBridge.updateState { state in
            state.showTutorialWelcome = true
        }
    }

    func dismissWelcome() {
        storage.setTutorialSeen(completed: false)
        stateBridge.updateState { state in
            state.showTutorialWelcome = false
            state.statusMessage = nil
        }
    }

    /// サンドボックスへ入ってガイドを始める。コース追加ガイドだけ、先に
    /// ガイド用画像をアルバムへ保存し、保存できなければ開始せず理由を出す。
    func start(kind: TutorialKind, returnScreen: Screen) async {
        if isActive || isStarting { return }
        isStarting = true
        defer { isStarting = false }

        if kind == .course {
            let photoResult = await Self.saveGuideScorecardPhoto()
            guard photoResult.saved else {
                setStatusMessage(
                    "ガイド用スコアカードをアルバムに保存できませんでした。写真への追加が許可されているか確認して、もう一度お試しください。"
                )
                return
            }
            guidePhotoAssetId = photoResult.assetId
        }

        let current = state
        snapshot = Snapshot(
            screen: returnScreen,
            round: current.round,
            currentHoleIndex: current.currentHoleIndex,
            savedFileNames: current.savedFileNames,
            savedKmlFileNames: current.savedKmlFileNames,
            savedCourses: current.savedCourses,
            courseSearchQuery: current.courseSearchQuery,
            selectedCourseTeeFilter: current.selectedCourseTeeFilter,
            lastSavedFileName: current.lastSavedFileName,
            lastExportedKmlFile: current.lastExportedKmlFile,
            pendingScorecardCourse: current.pendingScorecardCourse,
            pendingScorecardReviewMeta: current.pendingScorecardReviewMeta,
            devTestGpsFileNames: current.devTestGpsFileNames,
            shotGpsCandidates: current.shotGpsCandidates,
            selectedGpsCandidateIndex: current.selectedGpsCandidateIndex,
            statusMessage: current.statusMessage,
            userSettings: current.userSettings,
            pastRounds: current.pastRounds
        )
        secondShotInitialClub = nil
        let guideRound = kind == .round
            ? TutorialData.round(date: Self.todayIsoString())
            : nil
        stateBridge.updateState { state in
            // ラウンド記録はガイド用ラウンドを内部で用意して記録画面から、
            // クラブ設定は設定画面から、それぞれ単独で始める。
            switch kind {
            case .course: state.currentScreen = .courseManager
            case .round: state.currentScreen = .record
            case .club: state.currentScreen = .settings
            }
            state.round = guideRound
            state.currentHoleIndex = 0
            state.savedCourses = []
            state.courseSearchQuery = ""
            state.selectedCourseTeeFilter = "すべて"
            state.lastSavedFileName = ""
            state.isExtractingScorecard = false
            state.pendingScorecardCourse = nil
            state.pendingScorecardReviewMeta = nil
            state.shotGpsCandidates = [:]
            state.selectedGpsCandidateIndex = [:]
            state.isScreenOff = false
            state.statusMessage = nil
            // 自動選択の説明ができるよう、ガイド中だけONにしたコピーを使う。
            state.userSettings.autoSelectNextClub = true
            state.tutorialKind = kind
            state.tutorialStep = kind.firstStep
            state.tutorialGuideClubId = nil
            state.showTutorialWelcome = false
        }
    }

    func end(completed: Bool) {
        if !isActive { return }
        let kindTitle = state.tutorialKind?.title ?? "操作ガイド"
        storage.setTutorialSeen(completed: completed)
        let saved = snapshot
        snapshot = nil
        secondShotInitialClub = nil
        guidePhotoAssetId = nil
        stateBridge.updateState { state in
            guard let saved else {
                state.currentScreen = .topMenu
                state.tutorialKind = nil
                state.tutorialStep = nil
                state.tutorialGuideClubId = nil
                state.showTutorialWelcome = false
                state.isScreenOff = false
                state.statusMessage = completed
                    ? "「\(kindTitle)」ガイドが完了しました。"
                    : "「\(kindTitle)」ガイドを終了しました。"
                return
            }
            state.currentScreen = saved.screen
            state.round = saved.round
            state.currentHoleIndex = saved.currentHoleIndex
            state.savedFileNames = saved.savedFileNames
            state.savedKmlFileNames = saved.savedKmlFileNames
            state.savedCourses = saved.savedCourses
            state.courseSearchQuery = saved.courseSearchQuery
            state.selectedCourseTeeFilter = saved.selectedCourseTeeFilter
            state.lastSavedFileName = saved.lastSavedFileName
            state.lastExportedKmlFile = saved.lastExportedKmlFile
            state.isExtractingScorecard = false
            state.pendingScorecardCourse = saved.pendingScorecardCourse
            state.pendingScorecardReviewMeta = saved.pendingScorecardReviewMeta
            state.isScreenOff = false
            state.devTestGpsFileNames = saved.devTestGpsFileNames
            state.shotGpsCandidates = saved.shotGpsCandidates
            state.selectedGpsCandidateIndex = saved.selectedGpsCandidateIndex
            state.statusMessage = completed
                ? "「\(kindTitle)」ガイドが完了しました。ガイド中のデータは保存されていません。"
                : "「\(kindTitle)」ガイドを終了しました。ガイド中のデータは保存されていません。"
            state.userSettings = saved.userSettings
            state.pastRounds = saved.pastRounds
            state.tutorialKind = nil
            state.tutorialStep = nil
            state.tutorialGuideClubId = nil
            state.showTutorialWelcome = false
        }
    }

    func handleEvent(_ event: TutorialEvent) {
        guard let step = state.tutorialStep else { return }
        let nextStep: TutorialStep
        switch event {
        case .newCourseTapped:
            nextStep = step == .courseNew ? .coursePhotoMethod : step
        case .photoMethodTapped:
            nextStep = step == .coursePhotoMethod ? .coursePhotoAlbum : step
        case .albumTapped:
            nextStep = (step == .coursePhotoAlbum || step == .coursePhotoPick)
                ? .coursePhotoPick
                : step
        case .clubEditModeTapped:
            nextStep = step == .clubDeleteEdit ? .clubDelete : step
        }
        if nextStep != step {
            stateBridge.updateState { state in
                state.tutorialStep = nextStep
                state.statusMessage = nil
            }
        }
    }

    /// 写真選択がガイド用画像かどうか確認する。識別子が取れない場合は
    /// 詰まらないよう受け付ける（Androidでファイル名が取れない端末と同じ扱い）。
    func validatePhotoSelection(assetIds: [String?]) -> Bool {
        if !isActive { return true }
        let step = state.tutorialStep
        if step != .coursePhotoPick && step != .coursePhotoAlbum {
            setStatusMessage("ガイドの指示に沿って、スコアカード画像を選んでください。")
            return false
        }
        guard let guidePhotoAssetId else { return true }
        let selectedGuidePhoto = assetIds.contains { $0 == guidePhotoAssetId }
        let hasUnknownId = assetIds.contains { $0 == nil }
        if !selectedGuidePhoto && !hasUnknownId {
            setStatusMessage("「APEX LINE ガイド用スコアカード」の画像を選んでください。")
            stateBridge.updateState { state in
                state.tutorialStep = .coursePhotoPick
            }
            return false
        }
        return true
    }

    func afterPhotoExtracted() {
        if state.tutorialStep == .coursePhotoPick
            || state.tutorialStep == .coursePhotoAlbum {
            stateBridge.updateState { state in
                state.tutorialStep = .courseSave
            }
        }
    }

    func afterCourseSaved() {
        if state.tutorialStep == .courseSave {
            stateBridge.updateState { state in
                state.tutorialStep = .complete
                state.statusMessage = nil
            }
        }
    }

    func canAddShot() -> Bool {
        if !isActive { return true }
        let allowedSteps: Set<TutorialStep> = [
            .h1AddTee, .h1AddNext,
            .h2AddTee, .h2AddNextAuto, .h2AddApproachShots,
            .h3AddTee, .h3AddApproach
        ]
        if let step = state.tutorialStep, allowedSteps.contains(step) {
            return true
        }
        setStatusMessage("今はショットを追加する手順ではありません。ガイドの指示を確認してください。")
        return false
    }

    func canRemoveShot() -> Bool {
        if !isActive { return true }
        setStatusMessage("ガイド中はショットを削除できません。困ったときは「このホールをやり直す」を押してください。")
        return false
    }

    /// カップインをガイド側で処理したらtrue。ガイド外ではfalseを返し、通常処理に任せる。
    func handleCupIn() -> Bool {
        if !isActive { return false }
        if state.tutorialStep != .h1CupIn || state.currentHoleIndex != 0 {
            setStatusMessage("今は「カップイン」ではなく、ガイドの指示に沿って操作してください。")
            return true
        }
        stateBridge.updateState { state in
            state.currentHoleIndex = 1
            state.tutorialStep = .h2AddTee
            state.statusMessage = nil
        }
        return true
    }

    /// 次Hをガイド側で処理したらtrue。ガイド外ではfalseを返し、通常処理に任せる。
    func handleNextHole() -> Bool {
        if !isActive { return false }
        if state.tutorialStep != .h2NextHole || state.currentHoleIndex != 1 {
            setStatusMessage("今は「次H＞」ではなく、ガイドの指示に沿って操作してください。")
            return true
        }
        stateBridge.updateState { state in
            state.currentHoleIndex = 2
            state.tutorialStep = .h3AddTee
            state.statusMessage = nil
        }
        return true
    }

    func canConcedePutt() -> Bool {
        if !isActive { return true }
        if state.tutorialStep == .h3Ok && state.currentHoleIndex == 2 {
            return true
        }
        setStatusMessage("今は「OK（＋1・次H）」ではなく、ガイドの指示に沿って操作してください。")
        return false
    }

    func afterConcedePutt() {
        if !isActive { return }
        stateBridge.updateState { state in
            state.tutorialStep = .complete
            state.statusMessage = nil
        }
    }

    func resetCurrentHole() {
        if !isActive { return }
        let holeIndex = state.currentHoleIndex
        guard let round = state.round, round.id == TutorialData.roundId else { return }
        let resetStep: TutorialStep
        switch holeIndex {
        case 0: resetStep = .h1AddTee
        case 1: resetStep = .h2AddTee
        case 2: resetStep = .h3AddTee
        default: return
        }
        secondShotInitialClub = nil
        var updatedRound = round
        if updatedRound.holes.indices.contains(holeIndex) {
            updatedRound.holes[holeIndex].shots = []
        }
        stateBridge.updateState { state in
            state.round = updatedRound
            state.tutorialStep = resetStep
            state.statusMessage = nil
        }
    }

    func afterClubAdded(previousClubIds: Set<String>) {
        if !isActive { return }
        if state.tutorialStep != .clubAdd { return }
        let addedClub = state.userSettings.clubSettings
            .last { !previousClubIds.contains($0.id) }
        guard let addedClub, addedClub.label.contains("ガイド") else {
            setStatusMessage("クラブ名を「ガイド用7W」にして追加してください。")
            return
        }
        stateBridge.updateState { state in
            // 後続のバッグ移動・飛距離変更を確実に体験できるよう、開始状態をそろえる。
            state.userSettings.clubSettings = state.userSettings.clubSettings.map { club in
                guard club.id == addedClub.id else { return club }
                var normalized = club
                normalized.label = TutorialData.guideClubLabel
                normalized.enabled = true
                normalized.defaultDistanceYards = TutorialData.guideClubInitialDistanceYards
                return normalized
            }
            state.tutorialGuideClubId = addedClub.id
            state.tutorialStep = .clubToOutBag
            state.statusMessage = nil
        }
    }

    func afterClubRemoved(clubId: String) {
        if !isActive { return }
        if clubId == state.tutorialGuideClubId && state.tutorialStep == .clubDelete {
            stateBridge.updateState { state in
                state.tutorialStep = .complete
                state.statusMessage = nil
            }
        }
    }

    /// ショットやクラブ設定の変更後に呼び、条件を満たしたステップを進める。
    func evaluateProgress() {
        if !isActive { return }
        for _ in TutorialStep.allCases {
            let current = state
            guard let step = current.tutorialStep else { return }
            guard let nextStep = nextStepIfSatisfied(step: step, current: current) else {
                return
            }
            stateBridge.updateState { state in
                state.tutorialStep = nextStep
                state.statusMessage = nil
            }
        }
    }

    private func nextStepIfSatisfied(
        step: TutorialStep,
        current: GolfUiState
    ) -> TutorialStep? {
        let shots = current.currentHole?.shots ?? []
        let guideClub = current.userSettings.clubSettings
            .first { $0.id == current.tutorialGuideClubId }

        switch step {
        case .h1AddTee:
            return current.currentHoleIndex == 0 && shots.count >= 1 ? .h1AddNext : nil
        case .h1AddNext:
            return current.currentHoleIndex == 0 && shots.count >= 2 ? .h1Green : nil
        case .h1Green:
            return shots.count > 1 && shots[1].surface == .GREEN ? .h1Slope : nil
        case .h1Slope:
            return shots.count > 1 && !shots[1].puttLines.isEmpty ? .h1Distance3m : nil
        case .h1Distance3m:
            guard shots.count > 1 else { return nil }
            return abs(shots[1].puttDistanceMeters - 3.0) < 0.01 ? .h1CupIn : nil
        case .h2AddTee:
            return current.currentHoleIndex == 1 && shots.count >= 1 ? .h2AddNextAuto : nil
        case .h2AddNextAuto:
            if current.currentHoleIndex == 1 && shots.count >= 2 {
                secondShotInitialClub = shots[1].displayClubName
                return .h2ChangeClub
            }
            return nil
        case .h2ChangeClub:
            guard shots.count > 1, let initialClub = secondShotInitialClub else {
                return nil
            }
            return shots[1].displayClubName != initialClub ? .h2ChangeLie : nil
        case .h2ChangeLie:
            return shots.count > 1 && shots[1].surface == .ROUGH ? .h2AddApproachShots : nil
        case .h2AddApproachShots:
            return current.currentHoleIndex == 1 && shots.count >= 4 ? .h2Green : nil
        case .h2Green:
            return shots.count > 3 && shots[3].surface == .GREEN ? .h2NextHole : nil
        case .h3AddTee:
            return current.currentHoleIndex == 2 && shots.count >= 1 ? .h3AddApproach : nil
        case .h3AddApproach:
            return current.currentHoleIndex == 2 && shots.count >= 2 ? .h3Ok : nil
        case .clubToOutBag:
            if let guideClub, !guideClub.enabled { return .clubBackToBag }
            return nil
        case .clubBackToBag:
            if let guideClub, guideClub.enabled { return .clubDistance }
            return nil
        case .clubDistance:
            return guideClub?.defaultDistanceYards
                == TutorialData.guideClubTargetDistanceYards
                ? .clubDeleteEdit
                : nil
        default:
            return nil
        }
    }

    private func setStatusMessage(_ message: String) {
        stateBridge.updateState { state in
            state.statusMessage = message
        }
    }

    private static func todayIsoString() -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }

    // MARK: - ガイド用画像のアルバム保存

    /// ガイド用スコアカード画像を写真ライブラリへ追加し、asset識別子を返す。
    /// 追加のみ（.addOnly）の許可で済ませ、既存写真の読み取り許可は求めない。
    /// そのため既存画像の検索はできず、開始のたびに1枚保存する（端末に残る）。
    private static func saveGuideScorecardPhoto() async -> (saved: Bool, assetId: String?) {
        guard let image = UIImage(named: TutorialData.scorecardImageName) else {
            return (false, nil)
        }

        var status = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        if status == .notDetermined {
            status = await withCheckedContinuation { continuation in
                PHPhotoLibrary.requestAuthorization(for: .addOnly) { newStatus in
                    continuation.resume(returning: newStatus)
                }
            }
        }
        guard status == .authorized || status == .limited else {
            return (false, nil)
        }

        let box = TutorialAssetIdBox()
        let saved = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            PHPhotoLibrary.shared().performChanges({
                let request = PHAssetCreationRequest.creationRequestForAsset(from: image)
                box.assetId = request.placeholderForCreatedAsset?.localIdentifier
            }) { success, _ in
                continuation.resume(returning: success)
            }
        }
        // 識別子が取れなくても保存自体が成功していれば開始し、選択確認は緩める。
        return (saved, box.assetId)
    }
}

/// 写真保存の完了コールバックへasset識別子を受け渡すための箱。
private final class TutorialAssetIdBox: @unchecked Sendable {
    var assetId: String? = nil
}

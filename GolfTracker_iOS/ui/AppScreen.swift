import SwiftUI
import AuthenticationServices

enum AppScreenRoute: String, Equatable, Sendable {
    case topMenu = "TOP_MENU"
    case start = "START"
    case courseManager = "COURSE_MANAGER"
    case settings = "SETTINGS"
    case fileManager = "FILE_MANAGER"
    case record = "RECORD"
    case scorecard = "SCORECARD"
}

struct AppScreenView: View {
    var viewModel: RoundViewModel
    var onGoogleLogin: () -> Void = {}
    var onAppleLoginRequest: (ASAuthorizationAppleIDRequest) -> Void = { _ in }
    var onAppleLoginCompletion: (Result<ASAuthorization, Error>) -> Void = { _ in }
    var onLogout: () -> Void = {}
    var onDeleteAccount: () -> Void = {}
    var onExportRoundKmlOnly: () -> URL? = { nil }
    var onExportHoleKmlOnly: () -> URL? = { nil }
    var onExportAndShareRoundKml: () -> Void = {}
    var onExportAndShareHoleKml: () -> Void = {}
    var onExportAndShareRoundJson: () -> Void = {}
    var onShareExistingKmlFile: (URL) -> Void = { _ in }
    var onOpenKmlInGoogleEarth: (URL) -> Void = { _ in }
    var onPickKmlToImport: () -> Void = {}
    var onScreenOffStateChanged: (Bool) -> Void = { _ in }
    var scorecardCaptureUris: [String] = []
    var onCaptureSingleScorecardAndExtract: () -> Void = {}
    var onAddScorecardPhotoForMultiScan: () -> Void = {}
    var onRemoveScorecardCaptureUri: (String) -> Void = { _ in }
    var onClearScorecardCaptureUris: () -> Void = {}
    var onExtractCapturedScorecardPhotos: () -> Void = {}
    var onPickScorecardImagesFromGallery: () -> Void = {}

    @State private var currentScreen: AppScreenRoute = .topMenu
    @State private var pendingKmlURL: URL? = nil
    @State private var courseSearchQuery: String = ""
    @State private var selectedCourseTeeFilter: String = "すべて"

    private var state: GolfUiState { viewModel.uiState }

    var body: some View {
        let activeRound = state.round

        ZStack {
            switch currentScreen {
            case .topMenu:
                TopMenuView(
                    state: state,
                    activeRound: activeRound,
                    onGoogleLogin: onGoogleLogin,
                    onAppleLoginRequest: onAppleLoginRequest,
                    onAppleLoginCompletion: onAppleLoginCompletion,
                    onLogout: onLogout,
                    onDeleteAccount: onDeleteAccount,
                    onNavigateStart: { currentScreen = .start },
                    onNavigateCourseManager: { currentScreen = .courseManager },
                    onNavigateSettings: { currentScreen = .settings },
                    onNavigateFileManager: { currentScreen = .fileManager },
                    onStartTutorial: { kind in viewModel.startTutorial(kind: kind, returnScreen: .topMenu) },
                    onResumeRound: { currentScreen = .record }
                )

            case .start:
                RoundStartView(
                    savedFiles: state.savedFileNames,
                    savedCourses: state.savedCourses,
                    onStartRoundPreset: { date, route in
                        viewModel.startNewRound(date: date, route: route)
                        currentScreen = .record
                    },
                    onStartRoundFromCourse: { date, course, frontId, backId, tee, weather, wind in
                        viewModel.startRoundFromSavedCourse(
                            date: date,
                            course: course,
                            frontSubCourseId: frontId,
                            backSubCourseId: backId,
                            selectedTee: tee,
                            weather: weather,
                            wind: wind
                        )
                        currentScreen = .record
                    },
                    onStartTestRound: {
                        viewModel.startTestRound()
                        currentScreen = .record
                    },
                    onOpenCourseManager: { currentScreen = .courseManager },
                    onOpenCourseManagerWithInitialQuery: { query in
                        courseSearchQuery = query
                        currentScreen = .courseManager
                    },
                    onToggleFavorite: { courseId in
                        viewModel.toggleCourseFavorite(courseId)
                    },
                    onLoadRound: { fileName in
                        viewModel.loadSavedRound(fileName)
                        currentScreen = .record
                    },
                    onBack: { currentScreen = .topMenu }
                )

            case .courseManager:
                CourseManagerView(
                    courses: filteredCourses(from: state.savedCourses),
                    searchQuery: courseSearchQuery,
                    selectedTeeFilter: selectedCourseTeeFilter,
                    statusMessage: state.statusMessage,
                    isExtractingScorecard: state.isExtractingScorecard,
                    pendingScorecardCourse: state.pendingScorecardCourse,
                    pendingScorecardReviewMeta: state.pendingScorecardReviewMeta,
                    scorecardCaptureUris: scorecardCaptureUris,
                    onCaptureSingleScorecardAndExtract: onCaptureSingleScorecardAndExtract,
                    onAddScorecardPhotoForMultiScan: onAddScorecardPhotoForMultiScan,
                    onRemoveScorecardCaptureUri: onRemoveScorecardCaptureUri,
                    onClearScorecardCaptureUris: onClearScorecardCaptureUris,
                    onExtractCapturedScorecardPhotos: onExtractCapturedScorecardPhotos,
                    onPickScorecardImagesFromGallery: onPickScorecardImagesFromGallery,
                    onUseTutorialScorecardImage: { viewModel.useTutorialScorecardImage() },
                    onDismissPendingScorecardReview: { viewModel.clearPendingScorecardReview() },
                    onSearchQueryChange: { courseSearchQuery = $0 },
                    onSelectTeeFilter: { selectedCourseTeeFilter = $0 },
                    onSaveCourse: { viewModel.saveOrUpdateCourse($0) },
                    onDeleteCourse: { viewModel.deleteCourse($0) },
                    onStartRoundWithCourse: { date, course, frontId, backId, tee in
                        viewModel.startRoundFromSavedCourse(
                            date: date,
                            course: course,
                            frontSubCourseId: frontId,
                            backSubCourseId: backId,
                            selectedTee: tee
                        )
                        currentScreen = .record
                    },
                    onClearStatusMessage: { viewModel.clearStatusMessage() },
                    tutorialStep: state.tutorialStep,
                    onTutorialEvent: { viewModel.onTutorialEvent($0) },
                    onBack: {
                        if state.tutorialStep != nil {
                            viewModel.endTutorial()
                        } else {
                            currentScreen = .topMenu
                        }
                    }
                )

            case .settings:
                SettingsView(
                    userSettings: state.userSettings,
                    onUpdateSettings: { transform in
                        viewModel.updateUserSettings(transform)
                    },
                    onAddCustomClub: { label, distance in
                        viewModel.addCustomClub(label: label, defaultDistanceYards: distance)
                    },
                    onRemoveCustomClub: { clubId in
                        viewModel.removeCustomClub(clubId)
                    },
                    onMoveClubUp: { index in
                        viewModel.moveClubUp(index)
                    },
                    onMoveClubDown: { index in
                        viewModel.moveClubDown(index)
                    },
                    onChangeWedgeDegree: { clubId, degree in
                        viewModel.updateWedgeDegree(clubId: clubId, deltaDegrees: degree)
                    },
                    onAddWedgeClub: { degree, distance in
                        viewModel.addWedgeClub(initialDegree: degree, defaultDistanceYards: distance)
                    },
                    onRestoreDefaultClubs: {
                        viewModel.restoreDefaultClubs()
                    },
                    tutorialStep: state.tutorialStep,
                    tutorialGuideClubId: state.tutorialGuideClubId,
                    statusMessage: state.statusMessage,
                    onClearStatusMessage: { viewModel.clearStatusMessage() },
                    onStartTutorial: { kind in viewModel.startTutorial(kind: kind, returnScreen: .settings) },
                    onTutorialEvent: { viewModel.onTutorialEvent($0) },
                    onBack: {
                        if state.tutorialStep != nil {
                            viewModel.endTutorial()
                        } else {
                            currentScreen = .topMenu
                        }
                    }
                )

            case .fileManager:
                FileManagerView(
                    savedFiles: state.savedFileNames,
                    savedKmlFiles: state.savedKmlFileNames,
                    onLoadRound: { fileName in
                        viewModel.loadSavedRound(fileName)
                        currentScreen = .record
                    },
                    onLoadRoundData: { fileName in
                        viewModel.getRoundData(fileName: fileName)
                    },
                    onDeleteFile: { fileName in
                        viewModel.deleteFile(fileName: fileName)
                    },
                    onDeleteKmlFile: { fileName in
                        viewModel.deleteKmlFile(fileName: fileName)
                    },
                    onShareKmlFileName: { fileName in
                        if let url = viewModel.getSavedKmlFile(fileName) {
                            pendingKmlURL = url
                        } else {
                            viewModel.setStatusMessage("KMLファイルが見つかりません: \(fileName)")
                        }
                    },
                    onPickKmlToImport: onPickKmlToImport,
                    onBack: { currentScreen = .topMenu }
                )

            case .record:
                if let hole = state.currentHole {
                    RecordHoleScreen(
                        state: state,
                        hole: hole,
                        
                        onPrevHole: { viewModel.prevHole() },
                        onNextHole: { viewModel.nextHole() },
                        onUpdateHoleInfo: { par, yardage in
                            viewModel.updateHoleInfo(par: par, distance: yardage)
                        },
                        onAddShot: { viewModel.addShot() },
                        onConcedePuttAndNextHole: { viewModel.recordConcededPuttAndNextHole() },
                        tutorialStep: state.tutorialStep,
                        onCupIn: { viewModel.recordCupIn() },
                        onTutorialBlocked: { viewModel.setStatusMessage($0) },
                        onUpdateShot: { viewModel.updateShot($0) },
                        onRemoveShot: { viewModel.removeShot($0) },
                        onToggleWedgeDegreeMode: { viewModel.toggleWedgeDegreeMode($0) },
                        onSyncRoundToFirestore: {
                            viewModel.syncRoundToFirestore(targetRound: activeRound)
                        },
                        onExportAndShareRoundKml: {
                            if let exported = onExportRoundKmlOnly() {
                                pendingKmlURL = exported
                            } else {
                                onExportAndShareRoundKml()
                            }
                        },
                        onExportAndShareHoleKml: {
                            if let exported = onExportHoleKmlOnly() {
                                pendingKmlURL = exported
                            } else {
                                onExportAndShareHoleKml()
                            }
                        },
                        onExportAndShareRoundJson: onExportAndShareRoundJson,
                        onPickKmlToImport: onPickKmlToImport,
                        onClearStatusMessage: { viewModel.clearStatusMessage() },
                        onNavigateScorecard: { currentScreen = .scorecard },
                        onBackToTop: {
                            if state.tutorialStep != nil {
                                viewModel.endTutorial()
                            } else {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    currentScreen = .topMenu
                                }
                            }
                        },
                        onEnterScreenOff: { viewModel.setScreenOff(true) }
                    )
                }

            case .scorecard:
                if let round = activeRound {
                    ScorecardScreen(
                        round: round,
                        savedFileName: state.lastSavedFileName,
                        onSelectHole: { holeIndex in
                            viewModel.goToHole(holeIndex)
                            currentScreen = .record
                        },
                        onBack: { currentScreen = .record }
                    )
                }
            }

            if state.isScreenOff && currentScreen == .record {
                ScreenOffBlackoutOverlay(
                    onUnlock: { viewModel.setScreenOff(false) }
                )
            }

            if let tutorialStep = state.tutorialStep {
                VStack {
                    Spacer()
                    TutorialCoachCard(
                        state: state,
                        kind: state.tutorialKind ?? .course,
                        step: tutorialStep,
                        canResetHole: currentScreen == .record
                            && tutorialStep.isHoleStep
                            && !(state.currentHole?.shots.isEmpty ?? true),
                        onEndTutorial: { viewModel.endTutorial() },
                        onResetHole: { viewModel.resetTutorialHole() },
                        onPrimaryAction: {
                            switch tutorialStep {
                            case .coursePhotoPick:
                                onPickScorecardImagesFromGallery()
                            case .complete:
                                viewModel.endTutorial(completed: true)
                            default:
                                break
                            }
                        }
                    )
                }
            }
        }
        .alert(
            "操作ガイドを始めますか？",
            isPresented: Binding(
                get: {
                    state.showTutorialWelcome
                        && currentScreen == .topMenu
                        && state.tutorialStep == nil
                },
                // ボタン側で状態を変えるため、自動の閉じ要求では何もしない
                // （開始失敗時はエラー付きでこのダイアログを残す）。
                set: { _ in }
            )
        ) {
            ForEach(TutorialKind.allCases) { kind in
                Button("\(kind.title)（全\(kind.steps.count)ステップ）") {
                    viewModel.startTutorial(kind: kind, returnScreen: .topMenu)
                }
            }
            Button("スキップ", role: .cancel) {
                viewModel.dismissTutorialWelcome()
            }
        } message: {
            if let statusMessage = state.statusMessage,
               !statusMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("見たいガイドを選んでください。実際に操作しながら覚えられます。ガイド中のデータは保存されません。\n\n\(statusMessage)")
            } else {
                Text("見たいガイドを選んでください。実際に操作しながら覚えられます。ガイド中のデータは保存されません。")
            }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 20, coordinateSpace: .local)
                .onEnded { value in
                    guard value.startLocation.x <= 30 else { return }
                    guard value.translation.width > 80,
                          abs(value.translation.width) > abs(value.translation.height) * 1.5 else {
                        return
                    }
                    guard !(state.isScreenOff && currentScreen == .record) else { return }

                    if state.tutorialStep != nil {
                        viewModel.endTutorial()
                        return
                    }

                    withAnimation(.easeInOut(duration: 0.2)) {
                        switch currentScreen {
                        case .topMenu:
                            break
                        case .scorecard:
                            currentScreen = .record
                        case .start, .courseManager, .settings, .fileManager, .record:
                            currentScreen = .topMenu
                        }
                    }
                }
        )
        .onChange(of: state.currentScreen) { _, newScreen in
            // ガイドの開始・終了・クラブ設定への遷移はViewModel側で決まるため、
            // ローカルの画面状態へ反映する。
            let route = Self.route(for: newScreen)
            if route != currentScreen {
                currentScreen = route
            }
        }
        .onChange(of: state.tutorialStep) { _, newStep in
            if newStep == .courseNew {
                courseSearchQuery = ""
                selectedCourseTeeFilter = "すべて"
                onClearScorecardCaptureUris()
            }
        }
        .onChange(of: state.isScreenOff) { _, isOff in
            syncScreenOffState(isOff: isOff)
        }
        .onChange(of: currentScreen) { _, _ in
            syncScreenOffState(isOff: state.isScreenOff)
        }
        .confirmationDialog(
            "KMLファイルの出力方法",
            isPresented: Binding(
                get: { pendingKmlURL != nil },
                set: { if !$0 { pendingKmlURL = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let targetURL = pendingKmlURL {
                Button("Google Earthで開く") {
                    pendingKmlURL = nil
                    onOpenKmlInGoogleEarth(targetURL)
                }
                Button("他のアプリで共有") {
                    pendingKmlURL = nil
                    onShareExistingKmlFile(targetURL)
                }
            }
            Button("キャンセル", role: .cancel) {
                pendingKmlURL = nil
            }
        } message: {
            if let targetURL = pendingKmlURL {
                Text("ファイル: \(targetURL.lastPathComponent)")
            }
        }
    }

    private static func route(for screen: Screen) -> AppScreenRoute {
        switch screen {
        case .topMenu: return .topMenu
        case .start: return .start
        case .courseManager: return .courseManager
        case .settings: return .settings
        case .fileManager: return .fileManager
        case .record: return .record
        case .scorecard: return .scorecard
        }
    }

    private func syncScreenOffState(isOff: Bool) {
        let active = isOff && currentScreen == .record
        if isOff && currentScreen != .record {
            viewModel.setScreenOff(false)
        } else {
            onScreenOffStateChanged(active)
        }
    }

    private func filteredCourses(from courses: [GolfCourse]) -> [GolfCourse] {
        let q = courseSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return courses.filter { course in
            let matchesTee = (selectedCourseTeeFilter == "すべて") || course.teeNames.contains(selectedCourseTeeFilter)
            let matchesQuery = q.isEmpty
                || course.name.lowercased().contains(q)
                || course.subCourses.contains { $0.name.lowercased().contains(q) }
                || course.teeNames.contains { $0.lowercased().contains(q) }
            return matchesTee && matchesQuery
        }
    }
}

// MARK: - ScreenOffBlackoutOverlay

private struct ScreenOffBlackoutOverlay: View {
    let onUnlock: () -> Void

    private let trackWidth: CGFloat = 248
    private let thumbSize: CGFloat = 46
    private let trackPadding: CGFloat = 4

    @State private var dragOffset: CGFloat = 0
    @State private var isPeekVisible: Bool = false
    @State private var peekToken: Int = 0

    private var maxDrag: CGFloat {
        max(1, trackWidth - thumbSize - trackPadding * 2)
    }

    private var unlockThreshold: CGFloat {
        maxDrag * 0.72
    }

    var body: some View {
        let trackBgColor = isPeekVisible ? Color(red: 0x16 / 255, green: 0x1B / 255, blue: 0x18 / 255) : Color(red: 0x0A / 255, green: 0x0A / 255, blue: 0x0A / 255)
        let trackBorderColor = isPeekVisible ? Color(red: 0x2F / 255, green: 0x3E / 255, blue: 0x36 / 255) : Color.clear
        let hintTextColor = isPeekVisible ? Color(red: 0x9F / 255, green: 0xB0 / 255, blue: 0xA6 / 255) : Color(red: 0x3A / 255, green: 0x3A / 255, blue: 0x3A / 255)
        let thumbBgColor = isPeekVisible ? Color(red: 0x25 / 255, green: 0x35 / 255, blue: 0x2E / 255) : Color(red: 0x1A / 255, green: 0x1A / 255, blue: 0x1A / 255)
        let thumbBorderColor = isPeekVisible ? Color(red: 0x68 / 255, green: 0x9F / 255, blue: 0x85 / 255) : Color(red: 0x33 / 255, green: 0x33 / 255, blue: 0x33 / 255)
        let arrowColor = isPeekVisible ? Color(red: 0xE6 / 255, green: 0xF4 / 255, blue: 0xEC / 255) : Color(red: 0x66 / 255, green: 0x66 / 255, blue: 0x66 / 255)

        ZStack {
            Color.black
                .ignoresSafeArea()
                .onTapGesture {
                    triggerPeek()
                }

            VStack(spacing: 12) {
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 999)
                        .fill(trackBgColor)
                        .overlay(
                            RoundedRectangle(cornerRadius: 999)
                                .stroke(trackBorderColor, lineWidth: 1)
                        )

                    Text("スライドして復帰 →")
                        .font(.caption.weight(isPeekVisible ? .semibold : .regular))
                        .foregroundStyle(hintTextColor)
                        .frame(maxWidth: .infinity, alignment: .center)

                    RoundedRectangle(cornerRadius: 999)
                        .fill(thumbBgColor)
                        .frame(width: thumbSize, height: thumbSize)
                        .overlay(
                            RoundedRectangle(cornerRadius: 999)
                                .stroke(thumbBorderColor, lineWidth: isPeekVisible ? 1.5 : 1)
                        )
                        .overlay {
                            Text("→")
                                .font(.headline.bold())
                                .foregroundStyle(arrowColor)
                        }
                        .offset(x: trackPadding + dragOffset)
                        .gesture(
                            DragGesture(minimumDistance: 2)
                                .onChanged { value in
                                    triggerPeek()
                                    dragOffset = min(max(0, value.translation.width), maxDrag)
                                }
                                .onEnded { _ in
                                    if dragOffset >= unlockThreshold {
                                        dragOffset = 0
                                        isPeekVisible = false
                                        onUnlock()
                                    } else {
                                        dragOffset = 0
                                    }
                                }
                        )
                }
                .frame(width: trackWidth, height: thumbSize + trackPadding * 2)
                .onTapGesture {
                    triggerPeek()
                }
            }
        }
        .task(id: peekToken) {
            guard isPeekVisible else { return }
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if !Task.isCancelled {
                isPeekVisible = false
            }
        }
    }

    private func triggerPeek() {
        isPeekVisible = true
        peekToken += 1
    }
}

// MARK: - TopMenuView

struct TopMenuView: View {
    let state: GolfUiState
    let activeRound: Round?
    var onGoogleLogin: () -> Void = {}
    var onAppleLoginRequest: (ASAuthorizationAppleIDRequest) -> Void = { _ in }
    var onAppleLoginCompletion: (Result<ASAuthorization, Error>) -> Void = { _ in }
    var onLogout: () -> Void = {}
    var onDeleteAccount: () -> Void = {}
    let onNavigateStart: () -> Void
    let onNavigateCourseManager: () -> Void
    let onNavigateSettings: () -> Void
    let onNavigateFileManager: () -> Void
    var onStartTutorial: (TutorialKind) -> Void = { _ in }
    let onResumeRound: () -> Void

    @Environment(\.golfColors) private var golfColors
    @State private var showAccountSheet: Bool = false
    @State private var showTutorialKindOptions: Bool = false

    var body: some View {
        NavigationStack {
            ScrollViewReader { scrollProxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ApexLineHeroBanner()

                    // ログイン済みのアカウントは右上チップに畳む。未ログイン時だけ
                    // ログイン導線をカードで出す（ログインしてからラウンド開始する流れのため）。
                    if !state.isSignedIn {
                        LoginCard(
                            state: state,
                            onGoogleLogin: onGoogleLogin,
                            onAppleLoginRequest: onAppleLoginRequest,
                            onAppleLoginCompletion: onAppleLoginCompletion
                        )
                    }

                    if let errorMessage = state.authErrorMessage,
                       !errorMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }

                    if let statusMessage = state.statusMessage,
                       !statusMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(statusMessage)
                            .font(.caption)
                            .foregroundStyle(golfColors.primary)
                    }

                    if let round = activeRound {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("進行中のラウンドあり")
                                .font(.caption.bold())
                            Text("\(round.date) -\(round.courseName)")
                                .font(.headline.bold())
                            Button("ラウンド記録を再開する", action: onResumeRound)
                                .buttonStyle(.borderedProminent)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 2)
                        }
                        .padding(14)
                        .background(golfColors.primary.opacity(0.2))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .onTapGesture(perform: onResumeRound)
                    }

                    Text("メインメニュー")
                        .font(.headline.bold())
                        .padding(.top, 4)

                    MenuButtonCard(
                        systemImage: "flag",
                        title: "ラウンド開始",
                        description: "コースとティーを選んで新規ラウンドを開始します",
                        action: onNavigateStart
                    )
                    MenuButtonCard(
                        systemImage: "map",
                        title: "コース管理",
                        description: "コース新規作成・呼び出し・検索・ティー区分・27H以上対応",
                        action: onNavigateCourseManager
                    )
                    MenuButtonCard(
                        systemImage: "gearshape",
                        title: "設定",
                        description: "使用クラブ・飛距離・入力方式・並び替え・KMLアイコン設定",
                        action: onNavigateSettings
                    )
                    MenuButtonCard(
                        systemImage: "folder",
                        title: "ファイル管理",
                        description: "保存済みJSON・KMLファイルの確認・共有・削除・取込",
                        action: onNavigateFileManager
                    )
                    MenuButtonCard(
                        systemImage: "book",
                        title: "操作ガイド",
                        description: showTutorialKindOptions
                            ? "下の3つから選んでください（もう一度押すと閉じます）"
                            : "コース追加・ラウンド記録・クラブ設定から選んで、実際に操作して覚えます",
                        action: { showTutorialKindOptions.toggle() }
                    )
                    if showTutorialKindOptions {
                        TutorialKindOptionsView(onSelect: { kind in
                            showTutorialKindOptions = false
                            onStartTutorial(kind)
                        })
                            .padding(.leading, 16)
                            .id("tutorialKindOptions")
                    }
                }
                .padding(16)
            }
            // 「操作ガイド」はホーム最下段のため、展開した3択が画面外に出て
            // 「押しても反応しない」ように見える。展開したらそこまでスクロールする。
            .onChange(of: showTutorialKindOptions) { _, isShown in
                if isShown {
                    withAnimation {
                        scrollProxy.scrollTo("tutorialKindOptions", anchor: .bottom)
                    }
                }
            }
            }
            .navigationTitle("APEX LINE")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if state.isSignedIn {
                    ToolbarItem(placement: .topBarTrailing) {
                        AccountChip(state: state) {
                            showAccountSheet = true
                        }
                    }
                }
            }
            .sheet(isPresented: $showAccountSheet) {
                AccountSheet(
                    state: state,
                    onLogout: onLogout,
                    onDeleteAccount: onDeleteAccount
                )
            }
            .onChange(of: state.isSignedIn) { _, isSignedIn in
                // ログアウト・アカウント削除が完了したらシートを閉じる
                if !isSignedIn {
                    showAccountSheet = false
                }
            }
        }
    }
}

/// 右上のアカウントチップ。イニシャル1文字だけ出し、タップでシートを開く。
private struct AccountChip: View {
    let state: GolfUiState
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(accountInitial(state: state))
                .font(.headline.bold())
                .foregroundStyle(Color.apexPrimary)
                .frame(width: 36, height: 36)
                .background(Color.apexPrimaryContainer)
                .clipShape(Circle())
        }
        .accessibilityLabel("アカウント")
    }
}

private func accountInitial(state: GolfUiState) -> String {
    let name = (state.authDisplayName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    if let first = name.first {
        return String(first)
    }
    let email = (state.authEmail ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    if let first = email.first {
        return String(first).uppercased()
    }
    return "?"
}

/// プライバシーポリシー／データ削除案内へのリンク行（Web版の公開ページ）。
struct PrivacyLinksView: View {
    var body: some View {
        HStack(spacing: 16) {
            if let url = URL(string: "https://golf-dashboard-kohl.vercel.app/privacy") {
                Link("プライバシーポリシー", destination: url)
                    .font(.caption)
            }
            if let url = URL(string: "https://golf-dashboard-kohl.vercel.app/data-deletion") {
                Link("データ削除のご案内", destination: url)
                    .font(.caption)
            }
        }
    }
}

/// チップをタップしたときのアカウント詳細。メール・ログアウト・アカウント削除を出す（UIDは出さない）。
private struct AccountSheet: View {
    let state: GolfUiState
    let onLogout: () -> Void
    let onDeleteAccount: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.golfColors) private var golfColors
    @State private var showDeleteAccountConfirmation: Bool = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                if let displayName = state.authDisplayName,
                   !displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(displayName)
                        .font(.headline.bold())
                }
                Text(state.authEmail ?? "メール未設定")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                PrivacyLinksView()

                Button(state.isAuthLoading ? "処理中..." : "ログアウト") {
                    dismiss()
                    onLogout()
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)
                .disabled(state.isAuthLoading)
                .padding(.top, 8)

                Button(role: .destructive) {
                    showDeleteAccountConfirmation = true
                } label: {
                    Text("アカウントを削除")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(state.isAuthLoading)

                if let errorMessage = state.authErrorMessage,
                   !errorMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                if let statusMessage = state.statusMessage,
                   !statusMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(statusMessage)
                        .font(.caption)
                        .foregroundStyle(golfColors.primary)
                }

                Spacer()
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .navigationTitle("アカウント")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("閉じる") {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium])
        // 削除の本人確認（Google/Appleのサインイン画面）はシートの上に出るため、
        // 確認後はシートを閉じずに開始し、完了（未ログイン化）でホーム側が閉じる。
        .alert("アカウントを削除しますか？", isPresented: $showDeleteAccountConfirmation) {
            Button("キャンセル", role: .cancel) {}
            Button("削除する", role: .destructive) {
                onDeleteAccount()
            }
        } message: {
            Text("Firebaseアカウントと、クラウドに保存したラウンドデータが削除され、元に戻せません。\n\n端末内に保存したラウンド記録・コース・設定は削除されず残ります（不要な場合はファイル管理から削除するか、アプリを削除してください）。\n\n削除の前に本人確認のため、GoogleまたはAppleのサインイン画面が表示されます。")
        }
    }
}

/// 未ログイン時だけ出すログインカード。
private struct LoginCard: View {
    let state: GolfUiState
    let onGoogleLogin: () -> Void
    let onAppleLoginRequest: (ASAuthorizationAppleIDRequest) -> Void
    let onAppleLoginCompletion: (Result<ASAuthorization, Error>) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("アカウント")
                    .font(.headline.bold())
                Spacer()
                Text("未ログイン")
                    .font(.subheadline.bold())
                    .foregroundStyle(.secondary)
            }

            Text("未ログイン状態です。GoogleまたはAppleアカウントでサインインしてください。")
                .font(.caption)
                .foregroundStyle(.secondary)

            Button(state.isAuthLoading ? "認証中..." : "Googleでログイン", action: onGoogleLogin)
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity)
                .disabled(state.isAuthLoading)
                .padding(.top, 4)

            SignInWithAppleButton(.signIn) { request in
                onAppleLoginRequest(request)
            } onCompletion: { result in
                onAppleLoginCompletion(result)
            }
            .signInWithAppleButtonStyle(.black)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .disabled(state.isAuthLoading)
            .padding(.top, 4)

            PrivacyLinksView()
                .padding(.top, 4)
        }
        .padding(14)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct ApexLineHeroBanner: View {
    private let deepGreenBg = Color(red: 0x16 / 255, green: 0x3A / 255, blue: 0x2B / 255)

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0x0E / 255, green: 0x26 / 255, blue: 0x1C / 255),
                    deepGreenBg,
                    Color(red: 0x1D / 255, green: 0x4D / 255, blue: 0x39 / 255)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )

            Image("apex_line_logo")
                .resizable()
                .scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .padding(14)
        }
        .frame(height: 168)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(radius: 3)
    }
}

private struct MenuButtonCard: View {
    let systemImage: String
    let title: String
    let description: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.system(size: 20))
                    .foregroundStyle(Color.apexPrimary)
                    .frame(width: 40, height: 40)
                    .background(Color.apexPrimaryContainer)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline.bold())
                    Text(description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

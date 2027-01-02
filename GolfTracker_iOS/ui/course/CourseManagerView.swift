import SwiftUI

struct CourseManagerView: View {
    let courses: [GolfCourse]
    let searchQuery: String
    let selectedTeeFilter: String
    let statusMessage: String?
    var isExtractingScorecard: Bool = false
    var pendingScorecardCourse: GolfCourse? = nil
    var pendingScorecardReviewMeta: ScorecardReviewMetadata? = nil
    var scorecardCaptureUris: [String] = []
    var onCaptureSingleScorecardAndExtract: () -> Void = {}
    var onAddScorecardPhotoForMultiScan: () -> Void = {}
    var onRemoveScorecardCaptureUri: (String) -> Void = { _ in }
    var onClearScorecardCaptureUris: () -> Void = {}
    var onExtractCapturedScorecardPhotos: () -> Void = {}
    var onPickScorecardImagesFromGallery: () -> Void = {}
    var onUseTutorialScorecardImage: () -> Void = {}
    var onDismissPendingScorecardReview: () -> Void = {}
    let onSearchQueryChange: (String) -> Void
    let onSelectTeeFilter: (String) -> Void
    let onSaveCourse: (GolfCourse) -> Void
    let onDeleteCourse: (String) -> Void
    let onStartRoundWithCourse: (String, GolfCourse, String, String, String) -> Void
    let onClearStatusMessage: () -> Void
    var tutorialStep: TutorialStep? = nil
    var onTutorialEvent: (TutorialEvent) -> Void = { _ in }
    let onBack: () -> Void

    @Environment(\.golfColors) private var golfColors
    @Environment(\.colorScheme) private var colorScheme

    private let teeFilters = ["すべて", "レギュラー", "バック", "フロント", "レディス"]

    @State private var editingCourse: GolfCourse? = nil
    @State private var editingReviewMeta: ScorecardReviewMetadata? = nil
    @State private var startingCourse: GolfCourse? = nil
    @State private var showNewCourseChoiceDialog: Bool = false
    @State private var showPhotoCaptureSheet: Bool = false

    private var isPhotoSheetPresented: Bool {
        showPhotoCaptureSheet || !scorecardCaptureUris.isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if let message = statusMessage, !message.isEmpty {
                        statusBanner(message: message)
                    }

                    if tutorialStep == .courseSave,
                       pendingScorecardCourse != nil,
                       editingCourse == nil {
                        Button("読み取り結果をもう一度開く") {
                            editingCourse = pendingScorecardCourse
                            editingReviewMeta = pendingScorecardReviewMeta
                        }
                        .buttonStyle(.borderedProminent)
                        .frame(maxWidth: .infinity)
                        .tutorialHighlight(tutorialStep == .courseSave)
                    }

                    searchFieldSection
                    teeFilterSection

                    Text("保存済みコース (\(courses.count)件)")
                        .font(.headline.bold())
                        .padding(.top, 4)

                    if courses.isEmpty {
                        Text("該当するコースがありません。")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(courses) { course in
                            courseCard(course: course)
                        }
                    }
                }
                .padding(16)
                .padding(.bottom, tutorialStep != nil ? 230 : 0)
            }
            .navigationTitle("コース管理")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("戻る", action: onBack)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("新規コース") {
                        showNewCourseChoiceDialog = true
                        onTutorialEvent(.newCourseTapped)
                    }
                    .tutorialHighlight(tutorialStep == .courseNew, cornerRadius: 8)
                    .disabled(
                        isExtractingScorecard
                            || !(tutorialStep == nil
                                || tutorialStep == .courseNew
                                || tutorialStep == .coursePhotoMethod
                                || tutorialStep == .coursePhotoAlbum
                                || tutorialStep == .coursePhotoPick)
                    )
                }
            }
            .onChange(of: pendingScorecardCourse?.id) { _, _ in
                if let pending = pendingScorecardCourse {
                    editingCourse = pending
                    editingReviewMeta = pendingScorecardReviewMeta
                }
            }
            .confirmationDialog(
                "新規コース作成方法",
                isPresented: $showNewCourseChoiceDialog,
                titleVisibility: .visible
            ) {
                Button("手入力") {
                    // ガイド中は手入力へ進ませない
                    if tutorialStep != nil { return }
                    editingReviewMeta = nil
                    editingCourse = GolfCourse(
                        name: searchQuery.trimmingCharacters(in: .whitespacesAndNewlines),
                        teeNames: ["レギュラー"],
                        subCourses: [
                            SubCourse(name: "OUT", holes: SubCourse.defaultNineHoles(defaultPar: 4, defaultYardage: 370)),
                            SubCourse(name: "IN", holes: SubCourse.defaultNineHoles(defaultPar: 4, defaultYardage: 380))
                        ],
                        sourceType: "MANUAL"
                    )
                }
                .disabled(tutorialStep != nil)
                Button("写真取り込み") {
                    showPhotoCaptureSheet = true
                    onTutorialEvent(.photoMethodTapped)
                }
                Button("キャンセル", role: .cancel) {}
            } message: {
                if tutorialStep == .coursePhotoMethod {
                    Text("「写真取り込み」を押してください。実際のスコアカードもこの流れで登録します。")
                } else {
                    Text("コースの登録方法を選択してください。")
                }
            }
            .sheet(
                isPresented: Binding(
                    get: { isPhotoSheetPresented },
                    set: { newValue in
                        if !newValue {
                            showPhotoCaptureSheet = false
                            if scorecardCaptureUris.isEmpty {
                                onClearScorecardCaptureUris()
                            }
                        }
                    }
                )
            ) {
                photoCaptureSheet
                    .presentationDetents([.medium, .large])
            }
            .sheet(
                item: $editingCourse,
                onDismiss: {
                    editingReviewMeta = nil
                    onDismissPendingScorecardReview()
                }
            ) { targetCourse in
                CourseEditorSheet(
                    initialCourse: targetCourse,
                    reviewMetadata: editingReviewMeta,
                    tutorialMessage: tutorialStep == .courseSave
                        ? "ガイド用コースです。内容は変更しなくて大丈夫です。下の「保存」を押してください。"
                        : nil,
                    onDismiss: {
                        editingCourse = nil
                        editingReviewMeta = nil
                        onDismissPendingScorecardReview()
                    },
                    onSave: { updated in
                        onSaveCourse(updated)
                        editingCourse = nil
                        editingReviewMeta = nil
                    }
                )
            }
            .sheet(item: $startingCourse) { targetCourse in
                StartFromCourseSheet(
                    course: targetCourse,
                    tutorialMessage: nil,
                    onDismiss: { startingCourse = nil },
                    onConfirmStart: { date, frontId, backId, tee in
                        onStartRoundWithCourse(date, targetCourse, frontId, backId, tee)
                        startingCourse = nil
                    }
                )
            }
            .overlay {
                if isExtractingScorecard {
                    extractingOverlay
                }
            }
        }
    }

    // MARK: - Subviews

    private func statusBanner(message: String) -> some View {
        HStack(spacing: 8) {
            Text(message)
                .font(.caption)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("閉じる", action: onClearStatusMessage)
                .font(.caption.bold())
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var searchFieldSection: some View {
        TextField(
            "検索（コース名・サブコース・ティー）",
            text: Binding(
                get: { searchQuery },
                set: { onSearchQueryChange($0) }
            )
        )
        .textFieldStyle(.roundedBorder)
        .autocorrectionDisabled()
        .disabled(tutorialStep != nil)
    }

    private var teeFilterSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("ティー区分で絞り込み")
                .font(.caption)
                .foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(teeFilters, id: \.self) { tee in
                        let isSelected = (selectedTeeFilter == tee)
                        Button {
                            onSelectTeeFilter(tee)
                        } label: {
                            Text(tee)
                                .font(.caption.weight(isSelected ? .bold : .medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    isSelected
                                        ? golfColors.primary.opacity(0.22)
                                        : Color(.tertiarySystemFill)
                                )
                                .foregroundStyle(isSelected ? golfColors.primary : Color.primary)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(isSelected ? golfColors.primary : Color.clear, lineWidth: 1)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                        .disabled(tutorialStep != nil)
                    }
                }
            }
        }
    }

    private func courseCard(course: GolfCourse) -> some View {
        let subNames = course.subCourses.map { "\($0.name)(\($0.holes.count)H)" }.joined(separator: " / ")
        let teesText = course.teeNames.joined(separator: ", ")

        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center) {
                Text(course.name)
                    .font(.headline.bold())
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("\(course.totalHolesCount)H")
                    .font(.subheadline.bold())
                    .foregroundStyle(golfColors.primary)
            }

            Text("構成: \(subNames)")
                .font(.caption)
            Text("ティー: \(teesText)")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 4) {
                Spacer()
                Button("呼び出し開始") {
                    startingCourse = course
                }
                .font(.caption.bold())
                .disabled(tutorialStep != nil)

                Button("編集") {
                    editingReviewMeta = nil
                    editingCourse = course
                }
                .font(.caption.bold())
                .disabled(tutorialStep != nil)

                Button("削除", role: .destructive) {
                    onDeleteCourse(course.id)
                }
                .font(.caption.bold())
                .disabled(tutorialStep != nil)
            }
            .padding(.top, 2)
        }
        .padding(14)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var photoCaptureSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if tutorialStep == .coursePhotoAlbum
                        || tutorialStep == .coursePhotoPick {
                        Text("「アルバムから画像を選択（複数枚可）」で「APEX LINE ガイド用スコアカード」の画像を選ぶか、その下の「ガイド用画像を使用」を押してください。")
                            .font(.subheadline.bold())
                            .foregroundStyle(golfColors.primary)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background((colorScheme == .dark ? Color.apexPrimaryContainerDark : Color.apexPrimaryContainer))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }

                    Text("スコアカードの表裏・複数サブコース（27H等）の複数枚取り込みに対応しています。")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if !scorecardCaptureUris.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("撮影済み画像: \(scorecardCaptureUris.count)枚")
                                .font(.subheadline.bold())

                            ForEach(Array(scorecardCaptureUris.enumerated()), id: \.element) { idx, uriStr in
                                let fileName = uriStr.split(separator: "/").last.map(String.init) ?? uriStr
                                HStack {
                                    Text("\(idx + 1)枚目: \(fileName)")
                                        .font(.caption)
                                        .lineLimit(1)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    Button("削除", role: .destructive) {
                                        onRemoveScorecardCaptureUri(uriStr)
                                    }
                                    .font(.caption.bold())
                                }
                            }
                        }
                        .padding(10)
                        .background(Color(.secondarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 10))

                        Button("この\(scorecardCaptureUris.count)枚で解析を開始") {
                            showPhotoCaptureSheet = false
                            onExtractCapturedScorecardPhotos()
                        }
                        .buttonStyle(.borderedProminent)
                        .frame(maxWidth: .infinity)

                        Button("続けて裏面・別面を撮影して追加") {
                            showPhotoCaptureSheet = false
                            onAddScorecardPhotoForMultiScan()
                        }
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity)
                    } else {
                        Button("1枚撮影してすぐ解析") {
                            showPhotoCaptureSheet = false
                            onCaptureSingleScorecardAndExtract()
                        }
                        .buttonStyle(.borderedProminent)
                        .frame(maxWidth: .infinity)
                        .disabled(tutorialStep != nil)

                        Button("複数枚撮影（表面→裏面を追加）") {
                            showPhotoCaptureSheet = false
                            onAddScorecardPhotoForMultiScan()
                        }
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity)
                        .disabled(tutorialStep != nil)

                        Button("アルバムから画像を選択（複数枚可）") {
                            showPhotoCaptureSheet = false
                            onTutorialEvent(.albumTapped)
                            onPickScorecardImagesFromGallery()
                        }
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity)
                        .tutorialHighlight(
                            tutorialStep == .coursePhotoAlbum
                                || tutorialStep == .coursePhotoPick
                        )

                        if tutorialStep == .coursePhotoAlbum
                            || tutorialStep == .coursePhotoPick {
                            Button("ガイド用画像を使用") {
                                showPhotoCaptureSheet = false
                                onUseTutorialScorecardImage()
                            }
                            .buttonStyle(.bordered)
                            .frame(maxWidth: .infinity)
                            .tutorialHighlight(true)
                        }
                    }
                }
                .padding(16)
            }
            .navigationTitle("スコアカード写真取り込み")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル") {
                        showPhotoCaptureSheet = false
                        onClearScorecardCaptureUris()
                    }
                }
            }
        }
    }

    private var extractingOverlay: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()

            HStack(spacing: 16) {
                ProgressView()
                VStack(alignment: .leading, spacing: 4) {
                    Text("スコアカードを読み取り中...")
                        .font(.headline)
                    Text("Gemini でコース情報・Par・ヤードを解析しています。")
                        .font(.subheadline)
                    Text("手書きスコアは自動で除外されます。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(20)
            .background(.regularMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .padding(.horizontal, 24)
        }
    }
}

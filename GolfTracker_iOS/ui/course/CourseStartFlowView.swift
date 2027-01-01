import SwiftUI

enum CourseSelectionTab: String, CaseIterable, Identifiable, Sendable {
    case allSaved
    case favorites

    var id: String { rawValue }

    var label: String {
        switch self {
        case .allSaved: return "保存コースから選択"
        case .favorites: return "お気に入り"
        }
    }
}

// MARK: - StartFromCourseSheet

struct StartFromCourseSheet: View {
    let course: GolfCourse
    var tutorialMessage: String? = nil
    let onDismiss: () -> Void
    let onConfirmStart: (_ dateText: String, _ frontSubCourseId: String, _ backSubCourseId: String, _ selectedTee: String) -> Void

    @Environment(\.golfColors) private var golfColors
    @Environment(\.colorScheme) private var colorScheme

    @State private var dateText: String
    @State private var frontId: String
    @State private var backId: String
    @State private var selectedTee: String
    @State private var showNineHoleConfirmAlert: Bool = false

    init(
        course: GolfCourse,
        tutorialMessage: String? = nil,
        onDismiss: @escaping () -> Void,
        onConfirmStart: @escaping (_ dateText: String, _ frontSubCourseId: String, _ backSubCourseId: String, _ selectedTee: String) -> Void
    ) {
        self.course = course
        self.tutorialMessage = tutorialMessage
        self.onDismiss = onDismiss
        self.onConfirmStart = onConfirmStart

        let subs = course.subCourses
        _dateText = State(initialValue: Self.todayIsoString())
        _frontId = State(initialValue: subs.first?.id ?? "")
        if subs.count <= 1 {
            _backId = State(initialValue: "NONE")
        } else {
            _backId = State(initialValue: subs[1].id)
        }
        _selectedTee = State(initialValue: course.teeNames.first ?? "レギュラー")
    }

    private var subs: [SubCourse] { course.subCourses }

    private var isNineHoleRound: Bool {
        subs.count <= 1 || backId == "NONE" || backId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var totalHoleCount: Int {
        subs.reduce(0) { $0 + $1.holes.count }
    }

    private var selectedHoleCount: Int {
        let frontCount = subs.first(where: { $0.id == frontId })?.holes.count
            ?? subs.first?.holes.count ?? 0
        let backCount = isNineHoleRound
            ? 0
            : (subs.first(where: { $0.id == backId })?.holes.count ?? 0)
        return frontCount + backCount
    }

    private var needsNineHoleConfirm: Bool {
        isNineHoleRound && selectedHoleCount == 9
    }

    var body: some View {
        NavigationStack {
            Form {
                if let tutorialMessage, !tutorialMessage.isEmpty {
                    Section {
                        Text(tutorialMessage)
                            .font(.subheadline.bold())
                            .foregroundStyle(golfColors.primary)
                    }
                    .listRowBackground((colorScheme == .dark ? Color.apexPrimaryContainerDark : Color.apexPrimaryContainer))
                }

                Section("日付") {
                    TextField("日付 (例: 2026-12-18)", text: $dateText)
                        .autocorrectionDisabled()
                }

                Section("ティー区分") {
                    CourseFlowChipRow {
                        ForEach(course.teeNames, id: \.self) { tee in
                            CourseSelectableChip(
                                title: tee,
                                isSelected: selectedTee == tee,
                                tint: golfColors.primary
                            ) {
                                selectedTee = tee
                            }
                        }
                    }
                }

                if !subs.isEmpty {
                    Section("前半サブコース") {
                        CourseFlowChipRow {
                            ForEach(subs) { sub in
                                CourseSelectableChip(
                                    title: sub.name,
                                    isSelected: frontId == sub.id,
                                    tint: golfColors.primary
                                ) {
                                    frontId = sub.id
                                }
                            }
                        }
                    }

                    Section("後半サブコース") {
                        if subs.count > 1 {
                            Text("選択中を再タップで解除（9H）")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            CourseFlowChipRow {
                                ForEach(subs) { sub in
                                    CourseSelectableChip(
                                        title: sub.name,
                                        isSelected: backId == sub.id,
                                        tint: golfColors.primary
                                    ) {
                                        backId = (backId == sub.id) ? "NONE" : sub.id
                                    }
                                }
                            }
                        } else {
                            Text("後半サブコースなし（\(totalHoleCount)Hラウンド）")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("ラウンド開始: \(course.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル", action: onDismiss)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(
                        (1...8).contains(selectedHoleCount)
                            ? "\(selectedHoleCount)Hで開始"
                            : "開始"
                    ) {
                        if needsNineHoleConfirm {
                            showNineHoleConfirmAlert = true
                        } else {
                            onConfirmStart(
                                dateText,
                                frontId,
                                isNineHoleRound ? "NONE" : backId,
                                selectedTee
                            )
                        }
                    }
                    .fontWeight(.bold)
                }
            }
            .alert("ラウンド開始確認", isPresented: $showNineHoleConfirmAlert) {
                Button("キャンセル", role: .cancel) {}
                Button("9Hで開始") {
                    onConfirmStart(dateText, frontId, "NONE", selectedTee)
                }
            } message: {
                Text("9Hで開始しますか？")
            }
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

// MARK: - RoundStartView

struct RoundStartView: View {
    let savedFiles: [String]
    var savedCourses: [GolfCourse] = []
    let onStartRoundPreset: (String, TomeiCourseRoute) -> Void
    var onStartRoundFromCourse: (String, GolfCourse, String, String, String, WeatherCondition, WindStrength) -> Void = { _, _, _, _, _, _, _ in }
    var onStartTestRound: () -> Void = {}
    var onOpenCourseManager: () -> Void = {}
    var onOpenCourseManagerWithInitialQuery: (String) -> Void = { _ in }
    var onToggleFavorite: (String) -> Void = { _ in }
    let onLoadRound: (String) -> Void
    let onBack: () -> Void

    @Environment(\.golfColors) private var golfColors

    @State private var dateText: String = Self.todayIsoString()
    @State private var selectedTab: CourseSelectionTab = .allSaved
    @State private var courseSearchQuery: String = ""
    @State private var selectedGolfCourseId: String? = nil
    @State private var frontSubId: String = ""
    @State private var backSubId: String = "NONE"
    @State private var selectedTee: String = "レギュラー"
    @State private var selectedWeather: WeatherCondition = .SUNNY
    @State private var selectedWind: WindStrength = .LIGHT
    @State private var showNineHoleConfirmAlert: Bool = false

    private var searchFilteredCourses: [GolfCourse] {
        let q = courseSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let matched: [GolfCourse]
        if q.isEmpty {
            matched = savedCourses
        } else {
            matched = savedCourses.filter { course in
                course.name.lowercased().contains(q) ||
                    course.subCourses.contains { $0.name.lowercased().contains(q) } ||
                    course.teeNames.contains { $0.lowercased().contains(q) }
            }
        }
        return matched.sorted { lhs, rhs in
            if lhs.isFavorite != rhs.isFavorite {
                return lhs.isFavorite && !rhs.isFavorite
            }
            return lhs.updatedAtEpochMillis > rhs.updatedAtEpochMillis
        }
    }

    private var displayedCourses: [GolfCourse] {
        switch selectedTab {
        case .allSaved:
            return searchFilteredCourses
        case .favorites:
            return searchFilteredCourses.filter(\.isFavorite)
        }
    }

    private var selectedGolfCourse: GolfCourse? {
        if let id = selectedGolfCourseId,
           let matched = displayedCourses.first(where: { $0.id == id }) {
            return matched
        }
        return displayedCourses.first
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    dateSection
                    weatherAndWindSection
                    tabAndSearchSection
                    courseListSection

                    if let course = selectedGolfCourse {
                        selectedCourseConfigSection(course: course)
                    }

                    if !savedFiles.isEmpty {
                        savedRoundsSection
                    }

                    testModeCard
                }
                .padding(16)
            }
            .navigationTitle("ラウンド開始設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("戻る", action: onBack)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("コース管理", action: onOpenCourseManager)
                }
            }
            .onChange(of: displayedCourses.map(\.id)) { _, ids in
                if ids.isEmpty {
                    selectedGolfCourseId = nil
                } else if let currentId = selectedGolfCourseId, !ids.contains(currentId) {
                    selectedGolfCourseId = ids.first
                } else if selectedGolfCourseId == nil {
                    selectedGolfCourseId = ids.first
                }
                syncSelectionsWithActiveCourse()
            }
            .onChange(of: selectedGolfCourseId) { _, _ in
                syncSelectionsWithActiveCourse()
            }
            .alert("ラウンド開始確認", isPresented: $showNineHoleConfirmAlert) {
                Button("キャンセル", role: .cancel) {}
                Button("9Hで開始") {
                    guard let course = selectedGolfCourse else { return }
                    let effectiveFrontId = frontSubId.isEmpty ? (course.subCourses.first?.id ?? "") : frontSubId
                    let effectiveTee = course.teeNames.contains(selectedTee)
                        ? selectedTee
                        : (course.teeNames.first ?? "レギュラー")
                    onStartRoundFromCourse(dateText, course, effectiveFrontId, "NONE", effectiveTee, selectedWeather, selectedWind)
                }
            } message: {
                Text("9Hで開始しますか？")
            }
        }
    }

    // MARK: - Sections

    private var dateSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("日付 (例: 2026-12-18)")
                .font(.caption.bold())
                .foregroundStyle(.secondary)
            TextField("YYYY-MM-DD", text: $dateText)
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
        }
    }

    private var weatherAndWindSection: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("天候")
                    .font(.subheadline.bold())
                HStack(spacing: 4) {
                    ForEach(WeatherCondition.allCases, id: \.self) { w in
                        CourseSelectableChip(
                            title: w.label,
                            isSelected: selectedWeather == w,
                            tint: golfColors.primary
                        ) {
                            selectedWeather = w
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 6) {
                Text("風")
                    .font(.subheadline.bold())
                HStack(spacing: 4) {
                    ForEach(WindStrength.allCases, id: \.self) { strength in
                        CourseSelectableChip(
                            title: strength.label,
                            isSelected: selectedWind == strength,
                            tint: golfColors.primary
                        ) {
                            selectedWind = strength
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var tabAndSearchSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ForEach(CourseSelectionTab.allCases) { tab in
                    CourseSelectableChip(
                        title: tab.label,
                        isSelected: selectedTab == tab,
                        tint: golfColors.primary
                    ) {
                        selectedTab = tab
                    }
                }
            }

            Text(
                selectedTab == .favorites
                    ? "お気に入りコース検索・選択"
                    : "登録コース検索・選択"
            )
            .font(.headline.bold())

            HStack(spacing: 6) {
                TextField("コース名・サブコース検索", text: $courseSearchQuery)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                if !courseSearchQuery.isEmpty {
                    Button {
                        courseSearchQuery = ""
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .accessibilityLabel("検索をクリア")
                }
            }
        }
    }

    private var courseListSection: some View {
        Group {
            if displayedCourses.isEmpty {
                VStack(spacing: 10) {
                    if selectedTab == .favorites {
                        let emptyMessage = courseSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            ? "お気に入りに登録されたコースがありません。"
                            : "検索条件に一致するお気に入りコースがありません。"
                        Text(emptyMessage)
                            .font(.subheadline)
                            .multilineTextAlignment(.center)
                        Button("保存コース一覧を表示") {
                            selectedTab = .allSaved
                        }
                        .buttonStyle(.bordered)
                    } else {
                        Text("該当するコースが見つかりません。")
                            .font(.subheadline)
                        let trimmedQuery = courseSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                        Button(
                            trimmedQuery.isEmpty
                                ? "＋ 新規コースを作成"
                                : "「\(trimmedQuery)」の新規コースを作成"
                        ) {
                            if !trimmedQuery.isEmpty {
                                onOpenCourseManagerWithInitialQuery(courseSearchQuery)
                            } else {
                                onOpenCourseManager()
                            }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(16)
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                VStack(spacing: 6) {
                    ForEach(displayedCourses) { course in
                        let isSelected = selectedGolfCourse?.id == course.id
                        HStack(spacing: 8) {
                            Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                                .foregroundStyle(isSelected ? golfColors.primary : .secondary)

                            Text("\(course.name) (\(course.subCourses.count)サブコース / \(course.totalHolesCount)H)")
                                .font(.subheadline.weight(.bold))
                                .frame(maxWidth: .infinity, alignment: .leading)

                            Button {
                                onToggleFavorite(course.id)
                            } label: {
                                Image(systemName: course.isFavorite ? "star.fill" : "star")
                                    .font(.title3)
                                    .foregroundStyle(course.isFavorite ? golfColors.primary : .secondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(course.isFavorite ? "お気に入りを解除" : "お気に入りに登録")
                        }
                        .padding(10)
                        .background(
                            isSelected
                                ? golfColors.primary.opacity(0.18)
                                : Color(.secondarySystemBackground)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .onTapGesture {
                            selectedGolfCourseId = course.id
                        }
                    }
                }
            }
        }
    }

    private func selectedCourseConfigSection(course: GolfCourse) -> some View {
        let subs = course.subCourses
        let hasMultipleSubs = subs.count > 1
        let effectiveFrontId = frontSubId.isEmpty ? (subs.first?.id ?? "") : frontSubId
        let effectiveTee = course.teeNames.contains(selectedTee)
            ? selectedTee
            : (course.teeNames.first ?? "レギュラー")
        let isNineHoleSelected = !hasMultipleSubs || backSubId == "NONE" || backSubId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return VStack(alignment: .leading, spacing: 10) {
            Text("ティー区分")
                .font(.subheadline.bold())
            CourseFlowChipRow {
                ForEach(course.teeNames, id: \.self) { tee in
                    CourseSelectableChip(
                        title: tee,
                        isSelected: effectiveTee == tee,
                        tint: golfColors.primary
                    ) {
                        selectedTee = tee
                    }
                }
            }

            if !subs.isEmpty {
                Text("前半サブコース")
                    .font(.subheadline.bold())
                CourseFlowChipRow {
                    ForEach(subs) { sub in
                        CourseSelectableChip(
                            title: sub.name,
                            isSelected: effectiveFrontId == sub.id,
                            tint: golfColors.primary
                        ) {
                            frontSubId = sub.id
                        }
                    }
                }

                if hasMultipleSubs {
                    Text("後半サブコース（選択中を再タップで解除＝9H）")
                        .font(.subheadline.bold())
                    CourseFlowChipRow {
                        ForEach(subs) { sub in
                            CourseSelectableChip(
                                title: sub.name,
                                isSelected: backSubId == sub.id,
                                tint: golfColors.primary
                            ) {
                                backSubId = (backSubId == sub.id) ? "NONE" : sub.id
                            }
                        }
                    }
                } else {
                    Text("9Hコースのため後半サブコースの選択は不要です（9Hラウンド）")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Button {
                if isNineHoleSelected {
                    showNineHoleConfirmAlert = true
                } else {
                    onStartRoundFromCourse(dateText, course, effectiveFrontId, backSubId, effectiveTee, selectedWeather, selectedWind)
                }
            } label: {
                Text(isNineHoleSelected ? "選択コースでラウンド開始（9H）" : "選択コースでラウンド開始")
                    .font(.body.bold())
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .padding(.top, 4)
        }
    }

    private var savedRoundsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()
            Text("保存済みラウンドを再開")
                .font(.headline.bold())

            ForEach(savedFiles, id: \.self) { fileName in
                Button {
                    onLoadRound(fileName)
                } label: {
                    Text(fileName)
                        .font(.subheadline)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(Color(.secondarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var testModeCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "testtube.2")
                        .foregroundStyle(golfColors.primary)
                    Text("テストモード（分析・KML検証用）")
                        .font(.subheadline.bold())
                }
                Text("18H分の模擬ショット・パット・傾斜・ウェッジ(52°/58°)・GPS/標高データを含むテストJSONを生成して即座に読み込みます。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("テスト用18Hデータを生成して開く", action: onStartTestRound)
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity)
            }
            .padding(14)
            .background(golfColors.tertiary.opacity(0.18))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    // MARK: - Helpers

    private func syncSelectionsWithActiveCourse() {
        guard let course = selectedGolfCourse else {
            frontSubId = ""
            backSubId = "NONE"
            selectedTee = "レギュラー"
            return
        }
        let subs = course.subCourses
        if !subs.contains(where: { $0.id == frontSubId }) {
            frontSubId = subs.first?.id ?? ""
        }
        if subs.count <= 1 {
            backSubId = "NONE"
        } else if backSubId != "NONE" && !subs.contains(where: { $0.id == backSubId }) {
            backSubId = subs[1].id
        }
        if !course.teeNames.contains(selectedTee) {
            selectedTee = course.teeNames.first ?? "レギュラー"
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

// MARK: - Local Chip Components

private struct CourseSelectableChip: View {
    let title: String
    let isSelected: Bool
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(isSelected ? .bold : .medium))
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(isSelected ? tint.opacity(0.22) : Color(.tertiarySystemFill))
                .foregroundStyle(isSelected ? tint : Color.primary)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(isSelected ? tint : Color.clear, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }
}

private struct CourseFlowChipRow<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        _CourseFlowLayout(spacing: 6) {
            content()
        }
    }
}

private struct _CourseFlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxUsedWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0 && currentX + size.width > maxWidth {
                maxUsedWidth = max(maxUsedWidth, currentX - spacing)
                currentY += rowHeight + spacing
                currentX = 0
                rowHeight = 0
            }
            currentX += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        maxUsedWidth = max(maxUsedWidth, currentX - spacing)
        return CGSize(width: proposal.width ?? maxUsedWidth, height: currentY + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX: CGFloat = bounds.minX
        var currentY: CGFloat = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > bounds.minX && currentX + size.width > bounds.maxX {
                currentY += rowHeight + spacing
                currentX = bounds.minX
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                proposal: ProposedViewSize(width: size.width, height: size.height)
            )
            currentX += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

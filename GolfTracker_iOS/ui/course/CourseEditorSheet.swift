import SwiftUI

struct CourseEditorSheet: View {
    let initialCourse: GolfCourse
    let reviewMetadata: ScorecardReviewMetadata?
    var tutorialMessage: String? = nil
    let onDismiss: () -> Void
    let onSave: (GolfCourse) -> Void

    @Environment(\.golfColors) private var golfColors
    @Environment(\.colorScheme) private var colorScheme

    private let isFromAiReview: Bool
    private let standardPresetTees = ["レギュラー", "バック", "フロント", "レディス"]

    @State private var courseName: String
    @State private var teeNames: [String]
    @State private var newTeeName: String = ""
    @State private var subCourses: [SubCourse]
    @State private var selectedSubIndex: Int = 0
    @State private var newSubName: String = ""
    @State private var editTee: String

    @State private var missingParKeys: Set<String>
    @State private var missingYardageKeys: Set<String>
    @State private var lowConfidenceParKeys: Set<String>
    @State private var lowConfidenceYardageKeys: Set<String>
    @State private var validationErrorText: String? = nil
    @State private var showLowConfidenceConfirmAlert: Bool = false

    private let errorRedBorder = Color(red: 0xD3 / 255.0, green: 0x2F / 255.0, blue: 0x2F / 255.0)
    private let errorRedContainer = Color(red: 0xD3 / 255.0, green: 0x2F / 255.0, blue: 0x2F / 255.0).opacity(0.18)
    private let warningYellowBorder = Color(red: 0xF9 / 255.0, green: 0xA8 / 255.0, blue: 0x25 / 255.0)
    private let warningYellowContainer = Color(red: 0xF9 / 255.0, green: 0xA8 / 255.0, blue: 0x25 / 255.0).opacity(0.18)
    private let warningTextColor = Color(red: 0xF9 / 255.0, green: 0xC6 / 255.0, blue: 0x4E / 255.0)

    init(
        initialCourse: GolfCourse,
        reviewMetadata: ScorecardReviewMetadata? = nil,
        onDismiss: @escaping () -> Void,
        onSave: @escaping (GolfCourse) -> Void
    ) {
        self.initialCourse = initialCourse
        self.reviewMetadata = reviewMetadata
        self.onDismiss = onDismiss
        self.onSave = onSave
        self.isFromAiReview = (reviewMetadata != nil)

        let resolvedTees = initialCourse.teeNames.isEmpty ? ["レギュラー"] : initialCourse.teeNames
        let resolvedSubs = initialCourse.subCourses.isEmpty
            ? [
                SubCourse(name: "OUT", holes: SubCourse.defaultNineHoles(defaultPar: 4, defaultYardage: 370)),
                SubCourse(name: "IN", holes: SubCourse.defaultNineHoles(defaultPar: 4, defaultYardage: 380))
            ]
            : initialCourse.subCourses

        _courseName = State(initialValue: initialCourse.name)
        _teeNames = State(initialValue: resolvedTees)
        _subCourses = State(initialValue: resolvedSubs)
        _editTee = State(initialValue: resolvedTees.first ?? "レギュラー")
        _missingParKeys = State(initialValue: reviewMetadata?.missingParKeys ?? [])
        _missingYardageKeys = State(initialValue: reviewMetadata?.missingYardageKeys ?? [])
        _lowConfidenceParKeys = State(initialValue: reviewMetadata?.lowConfidenceParKeys ?? [])
        _lowConfidenceYardageKeys = State(initialValue: reviewMetadata?.lowConfidenceYardageKeys ?? [])
    }

    // MARK: - Computed Properties

    private var activeSubIndex: Int {
        min(max(0, selectedSubIndex), max(0, subCourses.count - 1))
    }

    private var activeSub: SubCourse {
        subCourses[activeSubIndex]
    }

    private var currentTee: String {
        teeNames.contains(editTee) ? editTee : (teeNames.first ?? "レギュラー")
    }

    private var currentRedErrorCount: Int {
        guard isFromAiReview else { return 0 }
        var count = 0
        for (sIdx, sub) in subCourses.enumerated() {
            for (hIdx, hole) in sub.holes.enumerated() {
                let pKey = ScorecardReviewMetadata.parKey(subCourseIndex: sIdx, holeIndex: hIdx)
                if missingParKeys.contains(pKey) || !(3...6).contains(hole.par) {
                    count += 1
                }
                for tee in teeNames {
                    let yKey = ScorecardReviewMetadata.yardageKey(subCourseIndex: sIdx, holeIndex: hIdx, teeName: tee)
                    let ydVal = hole.teeYardages.first(where: { $0.teeName == tee })?.yardage
                    if missingYardageKeys.contains(yKey) || ydVal == nil || (ydVal ?? 0) <= 0 {
                        count += 1
                    }
                }
            }
        }
        return count
    }

    private var currentYellowWarningCount: Int {
        guard isFromAiReview else { return 0 }
        return lowConfidenceParKeys.count + lowConfidenceYardageKeys.count
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            List {
                if let tutorialMessage, !tutorialMessage.isEmpty {
                    Section {
                        Text(tutorialMessage)
                            .font(.subheadline.bold())
                            .foregroundStyle(golfColors.primary)
                    }
                    .listRowBackground((colorScheme == .dark ? Color.apexPrimaryContainerDark : Color.apexPrimaryContainer))
                }

                if isFromAiReview {
                    aiReviewBannerSection
                }

                if let errorText = validationErrorText, !errorText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Section {
                        Text(errorText)
                            .font(.caption.bold())
                            .foregroundStyle(errorRedBorder)
                    }
                }

                courseNameSection
                teeSection
                subCourseSection
                holesEditorSection
            }
            .navigationTitle(isFromAiReview ? "スコアカード読み取り結果の確認・修正" : "コース作成・編集")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル", action: onDismiss)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(
                        currentRedErrorCount > 0 ? "保存(未\(currentRedErrorCount))" : "保存"
                    ) {
                        handleSaveTapped()
                    }
                    .disabled(currentRedErrorCount > 0)
                    .fontWeight(.bold)
                    .tutorialHighlight(
                        !(tutorialMessage ?? "").isEmpty,
                        cornerRadius: 8
                    )
                }
            }
            .alert("低信頼度項目の確認", isPresented: $showLowConfidenceConfirmAlert) {
                Button("戻って確認", role: .cancel) {}
                Button("このまま保存") {
                    onSave(buildSanitizedCourseForSave())
                }
            } message: {
                Text("読み取り精度が低い項目があります。内容を確認済みとして保存しますか？")
            }
        }
    }

    // MARK: - Sections

    private var aiReviewBannerSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 4) {
                Text("赤枠: 未読込・必須入力（残り \(currentRedErrorCount)件） / 黄枠: 低信頼度（\(currentYellowWarningCount)件）")
                    .font(.caption.bold())
                    .foregroundStyle(currentRedErrorCount > 0 ? errorRedBorder : warningTextColor)
                Text("全ティー区分・全サブコースの赤枠が空欄のままでは保存できません。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .listRowBackground(currentRedErrorCount > 0 ? errorRedContainer : warningYellowContainer)
        }
    }

    private var courseNameSection: some View {
        Section("コース名") {
            TextField("コース名を入力", text: $courseName)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
    }

    private var teeSection: some View {
        Section("ティー区分") {
            let missingPresets = standardPresetTees.filter { !teeNames.contains($0) }
            if !missingPresets.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Text("定番追加:")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        ForEach(missingPresets, id: \.self) { preset in
                            Button("＋\(preset)") {
                                addTee(preset)
                            }
                            .font(.caption)
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(teeNames, id: \.self) { tee in
                        let hasRed = hasRedErrorInTee(tee)
                        let hasYellow = !hasRed && hasYellowWarningInTee(tee)
                        let suffix = hasRed ? " (!)" : (hasYellow ? " (?)" : "")
                        let isSelected = (currentTee == tee)

                        Button {
                            editTee = tee
                        } label: {
                            Text("\(tee)\(suffix)")
                                .font(.caption.weight(isSelected ? .bold : .medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    isSelected
                                        ? golfColors.primary.opacity(0.24)
                                        : Color(.tertiarySystemFill)
                                )
                                .foregroundStyle(
                                    hasRed ? errorRedBorder : (hasYellow ? warningTextColor : (isSelected ? golfColors.primary : Color.primary))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(isSelected ? golfColors.primary : Color.clear, lineWidth: 1)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: 8) {
                TextField("その他ティー", text: $newTeeName)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                Button("追加") {
                    let trimmed = newTeeName.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty, !teeNames.contains(trimmed) else { return }
                    addTee(trimmed)
                    newTeeName = ""
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private var subCourseSection: some View {
        Section("サブコース階層（9H単位・9H/18H/27H対応）") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(subCourses.enumerated()), id: \.element.id) { idx, sub in
                        let hasRed = hasRedErrorInSubCourse(subIdx: idx, sub: sub)
                        let hasYellow = !hasRed && hasYellowWarningInSubCourse(subIdx: idx, sub: sub)
                        let badge = hasRed ? " (!)" : (hasYellow ? " (?)" : "")
                        let isSelected = (idx == activeSubIndex)

                        Button {
                            selectedSubIndex = idx
                        } label: {
                            Text("\(sub.name)(\(sub.holes.count)H)\(badge)")
                                .font(.caption.weight(isSelected ? .bold : .medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    isSelected
                                        ? golfColors.primary.opacity(0.24)
                                        : Color(.tertiarySystemFill)
                                )
                                .foregroundStyle(
                                    hasRed ? errorRedBorder : (hasYellow ? warningTextColor : (isSelected ? golfColors.primary : Color.primary))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(isSelected ? golfColors.primary : Color.clear, lineWidth: 1)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: 8) {
                TextField(
                    "選択中サブコース名（西・東・南など）",
                    text: Binding(
                        get: { activeSub.name },
                        set: { renamed in
                            guard subCourses.indices.contains(activeSubIndex) else { return }
                            subCourses[activeSubIndex].name = renamed
                        }
                    )
                )
                .textFieldStyle(.roundedBorder)

                Button("削除", role: .destructive) {
                    removeActiveSubCourse()
                }
                .buttonStyle(.bordered)
                .disabled(subCourses.count <= 1)
            }

            HStack(spacing: 8) {
                TextField("その他(西など)", text: $newSubName)
                    .textFieldStyle(.roundedBorder)
                Button("追加") {
                    addSubCourse()
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private var holesEditorSection: some View {
        Section("\(activeSub.name)（\(currentTee)）") {
            ForEach(Array(activeSub.holes.enumerated()), id: \.offset) { hIdx, hole in
                let parKey = ScorecardReviewMetadata.parKey(subCourseIndex: activeSubIndex, holeIndex: hIdx)
                let yardageKey = ScorecardReviewMetadata.yardageKey(subCourseIndex: activeSubIndex, holeIndex: hIdx, teeName: currentTee)

                let rawTeeEntry = hole.teeYardages.first(where: { $0.teeName == currentTee })
                let rawYd = isFromAiReview ? (rawTeeEntry?.yardage ?? -1) : hole.yardageForTee(currentTee)

                let isParMissing = isFromAiReview && (missingParKeys.contains(parKey) || !(3...6).contains(hole.par))
                let isParLowConf = isFromAiReview && !isParMissing && lowConfidenceParKeys.contains(parKey)

                let isYdMissing = isFromAiReview && (missingYardageKeys.contains(yardageKey) || rawYd <= 0)
                let isYdLowConf = isFromAiReview && !isYdMissing && lowConfidenceYardageKeys.contains(yardageKey)

                let parDisplayText = (3...6).contains(hole.par) ? "P\(hole.par)" : "P?"
                let ydDisplayText = (isFromAiReview && rawYd <= 0) ? "" : "\(rawYd)"

                HStack(spacing: 8) {
                    Text("\(hole.holeNumberInSubCourse)H")
                        .font(.subheadline.bold())
                        .frame(width: 34, alignment: .leading)

                    Button {
                        cyclePar(holeIdx: hIdx, currentPar: hole.par, parKey: parKey)
                    } label: {
                        Text(parDisplayText)
                            .font(.subheadline.bold())
                            .frame(width: 44, height: 34)
                            .background(
                                isParMissing
                                    ? errorRedContainer
                                    : (isParLowConf ? warningYellowContainer : Color(.tertiarySystemFill))
                            )
                            .foregroundStyle(
                                isParMissing ? errorRedBorder : (isParLowConf ? warningTextColor : Color.primary)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(
                                        isParMissing ? errorRedBorder : (isParLowConf ? warningYellowBorder : Color.clear),
                                        lineWidth: (isParMissing || isParLowConf) ? 2 : 0
                                    )
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(
                            isYdMissing
                                ? "\(currentTee)(未読込)"
                                : (isYdLowConf ? "\(currentTee)(要確認)" : "\(currentTee)(y)")
                        )
                        .font(.caption2)
                        .foregroundStyle(isYdMissing ? errorRedBorder : (isYdLowConf ? warningTextColor : .secondary))

                        TextField(
                            "ヤード",
                            text: Binding(
                                get: { ydDisplayText },
                                set: { raw in
                                    updateYardage(holeIdx: hIdx, rawInput: raw, yardageKey: yardageKey)
                                }
                            )
                        )
                        .keyboardType(.numberPad)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(
                            isYdMissing
                                ? errorRedContainer
                                : (isYdLowConf ? warningYellowContainer : Color(.tertiarySystemBackground))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(
                                    isYdMissing
                                        ? errorRedBorder
                                        : (isYdLowConf ? warningYellowBorder : Color.secondary.opacity(0.35)),
                                    lineWidth: (isYdMissing || isYdLowConf) ? 2 : 1
                                )
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    // MARK: - Validation Helpers

    private func hasRedErrorInTee(_ tee: String) -> Bool {
        guard isFromAiReview else { return false }
        for sIdx in subCourses.indices {
            for hIdx in subCourses[sIdx].holes.indices {
                let yKey = ScorecardReviewMetadata.yardageKey(subCourseIndex: sIdx, holeIndex: hIdx, teeName: tee)
                let ydVal = subCourses[sIdx].holes[hIdx].teeYardages.first(where: { $0.teeName == tee })?.yardage
                if missingYardageKeys.contains(yKey) || ydVal == nil || (ydVal ?? 0) <= 0 {
                    return true
                }
            }
        }
        return false
    }

    private func hasYellowWarningInTee(_ tee: String) -> Bool {
        guard isFromAiReview else { return false }
        for sIdx in subCourses.indices {
            for hIdx in subCourses[sIdx].holes.indices {
                let yKey = ScorecardReviewMetadata.yardageKey(subCourseIndex: sIdx, holeIndex: hIdx, teeName: tee)
                if lowConfidenceYardageKeys.contains(yKey) {
                    return true
                }
            }
        }
        return false
    }

    private func hasRedErrorInSubCourse(subIdx: Int, sub: SubCourse) -> Bool {
        guard isFromAiReview else { return false }
        for hIdx in sub.holes.indices {
            let hole = sub.holes[hIdx]
            let pKey = ScorecardReviewMetadata.parKey(subCourseIndex: subIdx, holeIndex: hIdx)
            if missingParKeys.contains(pKey) || !(3...6).contains(hole.par) {
                return true
            }
            for tee in teeNames {
                let yKey = ScorecardReviewMetadata.yardageKey(subCourseIndex: subIdx, holeIndex: hIdx, teeName: tee)
                let ydVal = hole.teeYardages.first(where: { $0.teeName == tee })?.yardage
                if missingYardageKeys.contains(yKey) || ydVal == nil || (ydVal ?? 0) <= 0 {
                    return true
                }
            }
        }
        return false
    }

    private func hasYellowWarningInSubCourse(subIdx: Int, sub: SubCourse) -> Bool {
        guard isFromAiReview else { return false }
        for hIdx in sub.holes.indices {
            let pKey = ScorecardReviewMetadata.parKey(subCourseIndex: subIdx, holeIndex: hIdx)
            if lowConfidenceParKeys.contains(pKey) {
                return true
            }
            for tee in teeNames {
                let yKey = ScorecardReviewMetadata.yardageKey(subCourseIndex: subIdx, holeIndex: hIdx, teeName: tee)
                if lowConfidenceYardageKeys.contains(yKey) {
                    return true
                }
            }
        }
        return false
    }

    // MARK: - Actions

    private func addTee(_ name: String) {
        guard !teeNames.contains(name) else { return }
        teeNames.append(name)
        editTee = name
        subCourses = subCourses.map { sub in
            var subCopy = sub
            subCopy.holes = sub.holes.map { hole in
                var holeCopy = hole
                let baseYd = hole.teeYardages.first(where: { $0.yardage > 0 })?.yardage ?? 350
                holeCopy.teeYardages.append(TeeYardage(teeName: name, yardage: baseYd))
                return holeCopy
            }
            return subCopy
        }
    }

    private func removeActiveSubCourse() {
        guard subCourses.count > 1 else { return }
        subCourses.remove(at: activeSubIndex)
        selectedSubIndex = min(max(0, activeSubIndex), max(0, subCourses.count - 1))
        if isFromAiReview {
            missingParKeys = []
            missingYardageKeys = []
            lowConfidenceParKeys = []
            lowConfidenceYardageKeys = []
        }
    }

    private func addSubCourse() {
        let trimmed = newSubName.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = trimmed.isEmpty ? "コース\(subCourses.count + 1)" : trimmed
        let createdHoles: [HoleTemplate] = (1...9).map { num in
            let tees = teeNames.enumerated().map { tIdx, tName in
                TeeYardage(teeName: tName, yardage: 370 + (tIdx * 15))
            }
            return HoleTemplate(
                holeNumberInSubCourse: num,
                par: 4,
                teeYardages: tees
            )
        }
        subCourses.append(
            SubCourse(
                id: "sub_\(UUID().uuidString)",
                name: name,
                holes: createdHoles
            )
        )
        selectedSubIndex = subCourses.count - 1
        newSubName = ""
    }

    private func cyclePar(holeIdx: Int, currentPar: Int, parKey: String) {
        let nextPar: Int
        switch currentPar {
        case 3: nextPar = 4
        case 4: nextPar = 5
        case 5: nextPar = 3
        default: nextPar = 4
        }
        missingParKeys.remove(parKey)
        lowConfidenceParKeys.remove(parKey)
        validationErrorText = nil

        guard subCourses.indices.contains(activeSubIndex),
              subCourses[activeSubIndex].holes.indices.contains(holeIdx) else { return }
        subCourses[activeSubIndex].holes[holeIdx].par = nextPar
    }

    private func updateYardage(holeIdx: Int, rawInput: String, yardageKey: String) {
        let digitsOnly = rawInput.filter(\.isNumber)
        let parsed = Int(digitsOnly)
        if let parsed, parsed > 0 {
            missingYardageKeys.remove(yardageKey)
            lowConfidenceYardageKeys.remove(yardageKey)
            validationErrorText = nil
        } else if isFromAiReview {
            missingYardageKeys.insert(yardageKey)
        }
        let storedYd = isFromAiReview ? (parsed ?? -1) : (parsed ?? 0)

        guard subCourses.indices.contains(activeSubIndex),
              subCourses[activeSubIndex].holes.indices.contains(holeIdx) else { return }
        var tees = subCourses[activeSubIndex].holes[holeIdx].teeYardages
        if let tIdx = tees.firstIndex(where: { $0.teeName == currentTee }) {
            tees[tIdx] = TeeYardage(teeName: currentTee, yardage: storedYd)
        } else {
            tees.append(TeeYardage(teeName: currentTee, yardage: storedYd))
        }
        subCourses[activeSubIndex].holes[holeIdx].teeYardages = tees
    }

    private func handleSaveTapped() {
        if currentRedErrorCount > 0 {
            validationErrorText = "未読込の赤枠（残り\(currentRedErrorCount)件）をすべて入力してください。"
            return
        }
        if currentYellowWarningCount > 0 {
            showLowConfidenceConfirmAlert = true
            return
        }
        onSave(buildSanitizedCourseForSave())
    }

    private func buildSanitizedCourseForSave() -> GolfCourse {
        let sanitizedSubs: [SubCourse] = subCourses.enumerated().map { idx, sub in
            let cleanHoles: [HoleTemplate] = sub.holes.enumerated().map { hIdx, h in
                let cleanPar = (3...6).contains(h.par) ? h.par : 4
                let cleanTees: [TeeYardage] = teeNames.map { tee in
                    let existingYd = h.teeYardages.first(where: { $0.teeName == tee })?.yardage
                    let validYd = (existingYd != nil && (existingYd ?? 0) > 0) ? existingYd! : 350
                    return TeeYardage(teeName: tee, yardage: validYd)
                }
                var holeCopy = h
                holeCopy.holeNumberInSubCourse = h.holeNumberInSubCourse > 0 ? h.holeNumberInSubCourse : (hIdx + 1)
                holeCopy.par = cleanPar
                holeCopy.teeYardages = cleanTees
                return holeCopy
            }
            var subCopy = sub
            let trimmedSub = sub.name.trimmingCharacters(in: .whitespacesAndNewlines)
            subCopy.name = trimmedSub.isEmpty ? "コース\(idx + 1)" : trimmedSub
            subCopy.holes = cleanHoles
            return subCopy
        }

        var copy = initialCourse
        let trimmedCourse = courseName.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.name = trimmedCourse.isEmpty ? "新規コース" : trimmedCourse
        copy.teeNames = teeNames
        copy.subCourses = sanitizedSubs
        return copy
    }
}

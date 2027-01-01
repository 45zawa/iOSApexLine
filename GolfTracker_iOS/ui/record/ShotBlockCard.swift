import SwiftUI

extension LieSurface {
    func compactLabel() -> String {
        switch self {
        case .TEE: return "ﾃｨ"
        case .FAIRWAY: return "FW"
        case .ROUGH: return "ﾗﾌ"
        case .SAND: return "ﾊﾞﾝｶｰ"
        case .GREEN: return "ｸﾞﾘｰﾝ"
        }
    }
}

func toggleSlope(_ currentSlopes: Set<Slope>, clickedSlope: Slope) -> Set<Slope> {
    var next = currentSlopes
    if next.contains(clickedSlope) {
        next.remove(clickedSlope)
        return next
    }
    let opposite: Slope
    switch clickedSlope {
    case .TOE_UP: opposite = .TOE_DOWN
    case .TOE_DOWN: opposite = .TOE_UP
    case .LEFT_UP: opposite = .LEFT_DOWN
    case .LEFT_DOWN: opposite = .LEFT_UP
    }
    next.remove(opposite)
    next.insert(clickedSlope)
    return next
}

func togglePuttLine(_ currentLines: Set<PuttLine>, clickedLine: PuttLine) -> Set<PuttLine> {
    var next = currentLines
    if next.contains(clickedLine) {
        next.remove(clickedLine)
        return next
    }
    let opposite: PuttLine
    switch clickedLine {
    case .UPHILL: opposite = .DOWNHILL
    case .DOWNHILL: opposite = .UPHILL
    case .SLICE: opposite = .HOOK
    case .HOOK: opposite = .SLICE
    }
    next.remove(opposite)
    next.insert(clickedLine)
    return next
}

private struct MissDirectionOption: Identifiable {
    let id: String
    let label: String
    let code: String
}

private let missDirectionOptions: [MissDirectionOption] = [
    MissDirectionOption(id: "LEFT", label: "左", code: "LEFT"),
    MissDirectionOption(id: "CENTER", label: "中", code: "CENTER"),
    MissDirectionOption(id: "RIGHT", label: "右", code: "RIGHT")
]

private struct ShotGpsCandidateItem: Identifiable {
    let id: Int
    let label: String
}

private let metersToYards = 1.0936133

func buildShotRelativeAttributedString(hole: Hole?, shot: Shot) -> AttributedString {
    guard shot.hasLocation,
          let targetLat = shot.latitude,
          let targetLon = shot.longitude,
          let hole,
          let anchor = hole.anchorShot,
          anchor.hasLocation,
          let baseLat = anchor.latitude,
          let baseLon = anchor.longitude,
          targetLat.isFinite, targetLon.isFinite,
          baseLat.isFinite, baseLon.isFinite else {
        return AttributedString("未取得")
    }

    let dLatRad = (targetLat - baseLat) * .pi / 180.0
    let dLonRad = (targetLon - baseLon) * .pi / 180.0
    let baseLatRad = baseLat * .pi / 180.0

    let northMeters = dLatRad * 6_371_000.0
    let eastMeters = dLonRad * 6_371_000.0 * cos(baseLatRad)
    let northYards = Int((northMeters * metersToYards).rounded())
    let eastYards = Int((eastMeters * metersToYards).rounded())

    var result = AttributedString()

    func appendYards(dirPositive: String, dirNegative: String, value: Int) {
        if value > 0 {
            result.append(AttributedString("\(dirPositive)\(value)"))
        } else if value < 0 {
            result.append(AttributedString("\(dirNegative)\(abs(value))"))
        } else {
            result.append(AttributedString("\(dirPositive)0"))
        }
        var unit = AttributedString("yds")
        unit.font = .system(size: 8)
        unit.baselineOffset = -2
        result.append(unit)
    }

    appendYards(dirPositive: "東", dirNegative: "西", value: eastYards)
    result.append(AttributedString(","))
    appendYards(dirPositive: "北", dirNegative: "南", value: northYards)
    result.append(AttributedString(","))

    if let targetAlt = shot.altitudeMeters,
       let baseAlt = anchor.altitudeMeters,
       targetAlt.isFinite, baseAlt.isFinite {
        let diffAlt = Int((targetAlt - baseAlt).rounded())
        if diffAlt > 0 {
            result.append(AttributedString("高さ+\(diffAlt)"))
        } else if diffAlt < 0 {
            result.append(AttributedString("高さ\(diffAlt)"))
        } else {
            result.append(AttributedString("高さ0"))
        }
        var unit = AttributedString("m")
        unit.font = .system(size: 8)
        result.append(unit)
    } else {
        result.append(AttributedString("高さ--"))
    }

    return result
}

struct ShotBlockCard: View {
    let strokeNumber: Int
    let shot: Shot
    let outcomeLabel: String
    let userSettings: UserSettings
    var isFetchingLocation: Bool = false
    var onRequestLocation: () -> Void = {}
    var gpsCandidateCount: Int = 0
    var selectedGpsCandidateIndex: Int = -1
    var onSelectGpsCandidate: (Int) -> Void = { _ in }
    var hole: Hole? = nil
    var isLastShot: Bool = false
    var onCupIn: () -> Void = {}
    var onConcedePutt: () -> Void = {}
    let onUpdate: (Shot) -> Void
    let onDelete: () -> Void

    @Environment(\.golfColors) private var golfColors
    @State private var showTroubleSheet = false
    @State private var tempTroubleTypes: Set<TroubleType> = []
    @State private var tempCustomText: String = ""
    @FocusState private var isDistanceFocused: Bool

    private var isGreen: Bool { shot.surface == .GREEN }
    private var step: Int { max(1, userSettings.distanceStepYards) }
    private var enabledClubs: [ClubSetting] { userSettings.enabledClubSettings }
    private var currentClubIndex: Int {
        enabledClubs.firstIndex(where: { $0.label == shot.displayClubName }) ?? -1
    }
    private var hasPenalty: Bool { shot.penalty != .NONE }

    private var troubleLabel: String {
        if !shot.hasTrouble || shot.troubleTypes.isEmpty {
            return "ﾄﾗﾌﾞﾙ"
        }
        let labels = shot.troubleTypes.map { trouble -> String in
            if trouble == .OTHER && !shot.customTroubleText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return "その他(\(shot.customTroubleText))"
            }
            return trouble.label
        }
        return "ﾄﾗﾌﾞﾙ: \(labels.joined(separator: ","))"
    }

    private var effectiveSelectedCandidate: Int {
        guard gpsCandidateCount > 0 else { return -1 }
        if (0..<gpsCandidateCount).contains(selectedGpsCandidateIndex) {
            return selectedGpsCandidateIndex
        }
        return gpsCandidateCount - 1
    }

    private var gpsCandidateItems: [ShotGpsCandidateItem] {
        let count = max(0, gpsCandidateCount)
        return (0..<count).map { idx in
            ShotGpsCandidateItem(id: idx, label: "\(idx + 1)")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            headerRow
            gpsRow

            if !isGreen && hasPenalty {
                Text("ペナルティ種別")
                    .font(.caption.weight(.medium))
                FlowChipRow {
                    ForEach(PenaltyType.allCases.filter { $0 != .NONE }, id: \.self) { pen in
                        SelectableChip(
                            title: pen.label,
                            isSelected: shot.penalty == pen,
                            tint: .red
                        ) {
                            var copy = shot
                            copy.penalty = pen
                            onUpdate(copy)
                        }
                    }
                }
            }

            FlowChipRow {
                ForEach(LieSurface.allCases, id: \.self) { surface in
                    SelectableChip(
                        title: surface.compactLabel(),
                        isSelected: shot.surface == surface,
                        tint: golfColors.primary
                    ) {
                        var copy = shot
                        copy.surface = surface
                        onUpdate(copy)
                    }
                }
            }

            if isGreen {
                puttSection
            } else {
                fieldShotSection
            }

            if isGreen {
                Text("パットライン（対立ラインは排他）")
                    .font(.caption.weight(.medium))
                FlowChipRow {
                    SelectableChip(
                        title: "平坦",
                        isSelected: shot.isStraightPutt,
                        tint: golfColors.primary
                    ) {
                        var copy = shot
                        copy.puttLines = []
                        onUpdate(copy)
                    }
                    ForEach(PuttLine.allCases, id: \.self) { line in
                        SelectableChip(
                            title: line.label,
                            isSelected: shot.puttLines.contains(line),
                            tint: golfColors.primary
                        ) {
                            var copy = shot
                            copy.puttLines = togglePuttLine(shot.puttLines, clickedLine: line)
                            onUpdate(copy)
                        }
                    }
                }
            } else if shot.surface != .TEE {
                Text("傾斜（対立傾斜は排他）")
                    .font(.caption.weight(.medium))
                FlowChipRow {
                    SelectableChip(
                        title: "平坦",
                        isSelected: shot.isFlatSlope,
                        tint: golfColors.primary
                    ) {
                        var copy = shot
                        copy.slopes = []
                        onUpdate(copy)
                    }
                    ForEach(Slope.allCases, id: \.self) { slope in
                        SelectableChip(
                            title: slope.label,
                            isSelected: shot.slopes.contains(slope),
                            tint: golfColors.primary
                        ) {
                            var copy = shot
                            copy.slopes = toggleSlope(shot.slopes, clickedSlope: slope)
                            onUpdate(copy)
                        }
                    }
                }
            }

            Divider()

            Text(outcomeLabel)
                .font(.caption)
                .foregroundStyle(golfColors.primary)

            if !shot.isConceded && isLastShot {
                HStack(spacing: 8) {
                    Button("カップイン", action: onCupIn)
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity)
                    Button("OK（＋1・次H）", action: onConcedePutt)
                        .buttonStyle(.borderedProminent)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(12)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .sheet(isPresented: $showTroubleSheet) {
            troubleSelectionSheet
        }
    }

    private var headerRow: some View {
        HStack {
            HStack(spacing: 4) {
                Text("\(strokeNumber)打目")
                    .font(.headline.bold())

                if !isGreen && shot.surface != .TEE {
                    SelectableChip(
                        title: troubleLabel,
                        isSelected: shot.hasTrouble,
                        tint: .red
                    ) {
                        tempTroubleTypes = shot.troubleTypes.isEmpty
                            ? (shot.isTrouble ? [.OTHER] : [])
                            : shot.troubleTypes
                        tempCustomText = shot.customTroubleText
                        showTroubleSheet = true
                    }
                }

                if !isGreen {
                    SelectableChip(
                        title: "ﾍﾟﾅﾙﾃｨ",
                        isSelected: hasPenalty,
                        tint: .red
                    ) {
                        var copy = shot
                        copy.penalty = hasPenalty ? .NONE : .WATER
                        onUpdate(copy)
                    }
                }
            }

            Spacer()

            Button("削除", role: .destructive, action: onDelete)
                .font(.subheadline)
        }
    }

    private var gpsRow: some View {
        let items = gpsCandidateItems
        let selectedId = effectiveSelectedCandidate

        return FlowChipRow {
            Button(action: onRequestLocation) {
                Text(isFetchingLocation ? "測位中..." : "GPS")
                    .font(.caption.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
            }
            .buttonStyle(.bordered)
            .disabled(isFetchingLocation)

            if !items.isEmpty {
                ShotGpsCandidateButtonsView(
                    items: items,
                    selectedId: selectedId,
                    isDisabled: isFetchingLocation,
                    onSelect: onSelectGpsCandidate
                )
            }

            Text(buildShotRelativeAttributedString(hole: hole, shot: shot))
                .font(.caption2)
                .foregroundStyle(shot.hasLocation ? golfColors.primary : .secondary)
                .lineLimit(1)
        }
    }

    private var puttSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(String(format: "残りパット: %.1f m", shot.puttDistanceMeters))
                    .font(.subheadline.weight(.medium))
                Spacer()
                HStack(spacing: 4) {
                    Button("-0.5") {
                        var copy = shot
                        copy.puttDistanceMeters = max(0.5, shot.puttDistanceMeters - 0.5)
                        onUpdate(copy)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button("+0.5") {
                        var copy = shot
                        copy.puttDistanceMeters = min(30.0, shot.puttDistanceMeters + 0.5)
                        onUpdate(copy)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            Slider(
                value: Binding(
                    get: { min(max(shot.puttDistanceMeters, 0.5), 30.0) },
                    set: { raw in
                        var copy = shot
                        copy.puttDistanceMeters = (raw * 2.0).rounded() / 2.0
                        onUpdate(copy)
                    }
                ),
                in: 0.5...30.0,
                step: 0.5
            )
        }
    }

    private var fieldShotSection: some View {
        VStack(spacing: 8) {
            HStack {
                Text("クラブ")
                    .font(.caption.bold())
                Spacer()
                HStack(spacing: 6) {
                    Button("ー") {
                        guard !enabledClubs.isEmpty else { return }
                        let nextIdx = (currentClubIndex >= 0 && currentClubIndex < enabledClubs.count - 1)
                            ? currentClubIndex + 1 : 0
                        var copy = shot
                        copy.clubName = enabledClubs[nextIdx].label
                        onUpdate(copy)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Menu {
                        ForEach(enabledClubs) { club in
                            Button("\(club.label) (\(club.defaultDistanceYards)y)") {
                                var copy = shot
                                copy.clubName = club.label
                                onUpdate(copy)
                            }
                        }
                    } label: {
                        Text(shot.displayClubName)
                            .font(.body.bold())
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)

                    Button("＋") {
                        guard !enabledClubs.isEmpty else { return }
                        let prevIdx = currentClubIndex > 0 ? currentClubIndex - 1 : enabledClubs.count - 1
                        var copy = shot
                        copy.clubName = enabledClubs[prevIdx].label
                        onUpdate(copy)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            HStack {
                Text("残り距離")
                    .font(.caption.bold())
                Spacer()
                HStack(spacing: 6) {
                    Button("-\(step)y") {
                        isDistanceFocused = false
                        var copy = shot
                        copy.remainingDistanceYards = max(0, shot.remainingDistanceYards - step)
                        onUpdate(copy)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    TextField(
                        "yd",
                        text: Binding(
                            get: { shot.remainingDistanceYards == 0 ? "" : "\(shot.remainingDistanceYards)" },
                            set: { text in
                                let digits = text.filter(\.isNumber)
                                var copy = shot
                                copy.remainingDistanceYards = Int(digits) ?? 0
                                onUpdate(copy)
                            }
                        )
                    )
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 80)
                    .focused($isDistanceFocused)

                    Button("+\(step)y") {
                        isDistanceFocused = false
                        var copy = shot
                        copy.remainingDistanceYards = shot.remainingDistanceYards + step
                        onUpdate(copy)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完了") {
                        isDistanceFocused = false
                    }
                }
            }


            HStack {
                Text("方向")
                    .font(.caption.bold())
                Spacer()
                HStack(spacing: 6) {
                    ForEach(missDirectionOptions) { opt in
                        let isSelected = shot.missDirection == opt.code
                        SelectableChip(
                            title: opt.label,
                            isSelected: isSelected,
                            tint: golfColors.primary
                        ) {
                            var copy = shot
                            copy.missDirection = isSelected ? nil : opt.code
                            onUpdate(copy)
                        }
                    }
                }
            }
        }
    }

    private var troubleSelectionSheet: some View {
        NavigationStack {
            List {
                Section("該当する項目を複数選択できます") {
                    ForEach(TroubleType.allCases, id: \.self) { trouble in
                        let isChecked = tempTroubleTypes.contains(trouble)
                        Button {
                            if isChecked {
                                tempTroubleTypes.remove(trouble)
                            } else {
                                tempTroubleTypes.insert(trouble)
                            }
                        } label: {
                            HStack {
                                Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                                Text(trouble.label)
                                Spacer()
                            }
                        }
                        .buttonStyle(.plain)
                    }

                    if tempTroubleTypes.contains(.OTHER) {
                        TextField("詳細・メモ (未入力可)", text: $tempCustomText)
                    }
                }

                Section {
                    Button("解除 (トラブルなし)", role: .destructive) {
                        var copy = shot
                        copy.isTrouble = false
                        copy.troubleTypes = []
                        copy.customTroubleText = ""
                        onUpdate(copy)
                        showTroubleSheet = false
                    }
                }
            }
            .navigationTitle("トラブル種別を選択")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("閉じる") { showTroubleSheet = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("確定 / 保存") {
                        var copy = shot
                        copy.isTrouble = !tempTroubleTypes.isEmpty
                        copy.troubleTypes = tempTroubleTypes
                        copy.customTroubleText = tempCustomText
                        onUpdate(copy)
                        showTroubleSheet = false
                    }
                }
            }
        }
    }
}
private struct ShotGpsCandidateButtonsView: View {
    let items: [ShotGpsCandidateItem]
    let selectedId: Int
    let isDisabled: Bool
    let onSelect: (Int) -> Void

    @Environment(\.golfColors) private var golfColors

    var body: some View {
        ForEach(items.indices, id: \.self) { idx in
            let entry = items[idx]
            let isSelected = entry.id == selectedId
            SelectableChip(
                title: entry.label,
                isSelected: isSelected,
                tint: golfColors.primary
            ) {
                onSelect(entry.id)
            }
            .disabled(isDisabled)
        }
    }
}

private struct SelectableChip: View {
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

private struct FlowChipRow<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        _FlowLayout(spacing: 6) {
            content()
        }
    }
}

private struct _FlowLayout: Layout {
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

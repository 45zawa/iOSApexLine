import SwiftUI

struct SettingsView: View {
    let userSettings: UserSettings
    let onUpdateSettings: (@escaping (UserSettings) -> UserSettings) -> Void
    let onAddCustomClub: (String, Int) -> Void
    let onRemoveCustomClub: (String) -> Void
    var onMoveClubUp: (Int) -> Void = { _ in }
    var onMoveClubDown: (Int) -> Void = { _ in }
    var onChangeWedgeDegree: (String, Int) -> Void = { _, _ in }
    let onAddWedgeClub: (Int, Int) -> Void
    var onRestoreDefaultClubs: () -> Void = {}
    let onBack: () -> Void
    var onMoveClubUpInGroup: ((String) -> Void)? = nil
    var onMoveClubDownInGroup: ((String) -> Void)? = nil
    var onMoveClubInGroupToIndex: ((String, Int) -> Void)? = nil

    @Environment(\.golfColors) private var golfColors

    @State private var newClubLabel: String = "7W"
    @State private var newClubDist: String = "180"
    @State private var newWedgeDegree: String = "50"
    @State private var newWedgeDist: String = "95"
    @State private var showRestoreConfirmAlert: Bool = false
    @State private var isEditMode: Bool = false

    private let stepOptions = [1, 5, 10, 20]

    private var inBagClubs: [ClubSetting] {
        userSettings.clubSettings.filter { $0.enabled || $0.label == "PT" }
    }

    private var outBagClubs: [ClubSetting] {
        userSettings.clubSettings.filter { !$0.enabled && $0.label != "PT" }
    }

    private var swiftUIEditMode: Binding<EditMode> {
        Binding(
            get: { isEditMode ? .active : .inactive },
            set: { newMode in
                withAnimation(.easeInOut(duration: 0.2)) {
                    isEditMode = (newMode == .active)
                }
            }
        )
    }

    var body: some View {
        NavigationStack {
            List {
                distanceStepSection
                autoSelectSection
                addCustomClubSection
                addWedgeSection

                Section {
                    ForEach(inBagClubs) { clubSetting in
                        ClubSettingRowCard(
                            clubSetting: clubSetting,
                            isInBag: true,
                            isEditMode: isEditMode,
                            primaryTint: golfColors.primary,
                            onUpdateSettings: onUpdateSettings,
                            onRemoveCustomClub: onRemoveCustomClub
                        )
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    }
                    .onMove { source, destination in
                        moveClubsInGroup(isInBag: true, from: source, to: destination)
                    }
                } header: {
                    clubSectionHeaderWithControls(
                        title: "バッグ内 (\(inBagClubs.count)本)",
                        color: golfColors.primary,
                        showEditControls: true
                    )
                }

                if !outBagClubs.isEmpty {
                    Section {
                        ForEach(outBagClubs) { clubSetting in
                            ClubSettingRowCard(
                                clubSetting: clubSetting,
                                isInBag: false,
                                isEditMode: isEditMode,
                                primaryTint: golfColors.primary,
                                onUpdateSettings: onUpdateSettings,
                                onRemoveCustomClub: onRemoveCustomClub
                            )
                            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                        }
                        .onMove { source, destination in
                            moveClubsInGroup(isInBag: false, from: source, to: destination)
                        }
                    } header: {
                        Text("所持クラブ (バッグ外 - \(outBagClubs.count)本)")
                            .font(.subheadline.bold())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .listStyle(.plain)
            .environment(\.editMode, swiftUIEditMode)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("戻る", action: onBack)
                }
            }
            .alert("デフォルト構成を復元", isPresented: $showRestoreConfirmAlert) {
                Button("キャンセル", role: .cancel) {}
                Button("復元する", role: .destructive) {
                    onRestoreDefaultClubs()
                }
            } message: {
                Text("クラブ構成と飛距離設定を出荷時の標準状態に戻しますか？")
            }
        }
    }

    // MARK: - Sections

    private var distanceStepSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text("残り距離の増減幅（ヤード）")
                    .font(.headline.bold())

                HStack(spacing: 8) {
                    ForEach(stepOptions, id: \.self) { step in
                        let isSelected = userSettings.distanceStepYards == step
                        Button {
                            onUpdateSettings { settings in
                                var copy = settings
                                copy.distanceStepYards = step
                                return copy
                            }
                        } label: {
                            Text("\(step)y 刻み")
                                .font(.caption.weight(isSelected ? .bold : .medium))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(isSelected ? golfColors.primary.opacity(0.22) : Color(.tertiarySystemFill))
                                .foregroundStyle(isSelected ? golfColors.primary : Color.primary)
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
        }
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    private var autoSelectSection: some View {
        Section {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("2打目以降のクラブ自動選択")
                        .font(.headline.bold())
                    Text(
                        userSettings.autoSelectNextClub
                            ? "ON: 残り距離に最も近いクラブを自動提案します"
                            : "OFF: 残り距離からクラブを自動変更しません"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Toggle(
                    "",
                    isOn: Binding(
                        get: { userSettings.autoSelectNextClub },
                        set: { enabled in
                            onUpdateSettings { settings in
                                var copy = settings
                                copy.autoSelectNextClub = enabled
                                return copy
                            }
                        }
                    )
                )
                .labelsHidden()
            }
        }
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    private var addCustomClubSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text("新規クラブ")
                    .font(.headline.bold())

                HStack(spacing: 8) {
                    TextField("クラブ名", text: $newClubLabel)
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                        .frame(maxWidth: .infinity)

                    TextField("飛距離(yd)", text: $newClubDist)
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.numberPad)
                        .frame(width: 92)
                        .onChange(of: newClubDist) { _, newValue in
                            let digits = newValue.filter(\.isNumber)
                            if digits != newValue { newClubDist = digits }
                        }

                    Button("追加") {
                        let trimmed = newClubLabel.trimmingCharacters(in: .whitespacesAndNewlines)
                        let label = trimmed.isEmpty ? "7W" : trimmed
                        let dist = Int(newClubDist) ?? 180
                        onAddCustomClub(label, dist)
                        newClubLabel = "7W"
                        newClubDist = "180"
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    private var addWedgeSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text("新規ウェッジ")
                    .font(.headline.bold())

                HStack(spacing: 8) {
                    TextField("角度(°)", text: $newWedgeDegree)
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.numberPad)
                        .frame(width: 84)
                        .onChange(of: newWedgeDegree) { _, newValue in
                            let digits = newValue.filter(\.isNumber)
                            if digits != newValue { newWedgeDegree = digits }
                        }

                    TextField("目安飛距離(yd)", text: $newWedgeDist)
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.numberPad)
                        .frame(maxWidth: .infinity)
                        .onChange(of: newWedgeDist) { _, newValue in
                            let digits = newValue.filter(\.isNumber)
                            if digits != newValue { newWedgeDist = digits }
                        }

                    Button("追加") {
                        let rawDeg = Int(newWedgeDegree) ?? 50
                        let deg = min(max(rawDeg, 40), 70)
                        let dist = Int(newWedgeDist) ?? 95
                        onAddWedgeClub(deg, dist)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    private func clubSectionHeaderWithControls(
        title: String,
        color: Color,
        showEditControls: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if showEditControls {
                HStack(spacing: 8) {
                    Text("クラブ設定")
                        .font(.headline.bold())
                        .foregroundStyle(Color.primary)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Button("デフォルト復元") {
                        showRestoreConfirmAlert = true
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button(isEditMode ? "完了" : "編集") {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isEditMode.toggle()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }

            Text(title)
                .font(.subheadline.bold())
                .foregroundStyle(color)
        }
        .textCase(nil)
    }

    // MARK: - Reorder

    private func moveClubsInGroup(isInBag: Bool, from source: IndexSet, to destination: Int) {
        onUpdateSettings { settings in
            let all = settings.clubSettings
            let groupIndices = all.indices.filter { idx in
                let item = all[idx]
                return (item.enabled || item.label == "PT") == isInBag
            }
            var groupClubs = groupIndices.map { all[$0] }
            groupClubs.move(fromOffsets: source, toOffset: destination)

            var updated = all
            for (groupPos, originalIdx) in groupIndices.enumerated() {
                updated[originalIdx] = groupClubs[groupPos]
            }

            var copy = settings
            copy.clubSettings = updated
            return copy
        }
    }
}

private struct ClubSettingRowCard: View {
    let clubSetting: ClubSetting
    let isInBag: Bool
    let isEditMode: Bool
    let primaryTint: Color
    let onUpdateSettings: (@escaping (UserSettings) -> UserSettings) -> Void
    let onRemoveCustomClub: (String) -> Void

    private var isPutter: Bool { clubSetting.label == "PT" }

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Button {
                    guard !isPutter else { return }
                    let nextEnabled = !isInBag
                    onUpdateSettings { settings in
                        var copy = settings
                        copy.clubSettings = settings.clubSettings.map { item in
                            guard item.id == clubSetting.id else { return item }
                            var updated = item
                            updated.enabled = nextEnabled
                            return updated
                        }
                        return copy
                    }
                } label: {
                    Image(systemName: isInBag ? "checkmark.square.fill" : "square")
                        .foregroundStyle(isPutter ? .secondary : (isInBag ? primaryTint : .secondary))
                }
                .buttonStyle(.plain)
                .disabled(isPutter)

                Text(clubSetting.label)
                    .font(.headline.weight(isInBag ? .bold : .medium))

                if isPutter {
                    Text("(固定)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 4)

            HStack(spacing: 6) {
                if !isPutter {
                    HStack(spacing: 2) {
                        TextField(
                            "yd",
                            text: Binding(
                                get: { "\(clubSetting.defaultDistanceYards)" },
                                set: { raw in
                                    let yd = Int(raw.filter(\.isNumber)) ?? 0
                                    onUpdateSettings { settings in
                                        var copy = settings
                                        copy.clubSettings = settings.clubSettings.map { item in
                                            guard item.id == clubSetting.id else { return item }
                                            var updated = item
                                            updated.defaultDistanceYards = yd
                                            return updated
                                        }
                                        return copy
                                    }
                                }
                            )
                        )
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 54)

                        Text("yd")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(Color(.tertiarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }

                if isEditMode && !isPutter {
                    Button(role: .destructive) {
                        onRemoveCustomClub(clubSetting.id)
                    } label: {
                        Image(systemName: "trash")
                            .frame(width: 32, height: 32)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(isInBag ? Color(.secondarySystemBackground) : Color(.tertiarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

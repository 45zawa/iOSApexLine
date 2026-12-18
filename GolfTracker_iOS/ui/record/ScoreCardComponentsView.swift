import SwiftUI

struct RoundFinishedScorecardScreen: View {
    let round: Round
    let savedFileName: String
    let isSyncingRound: Bool
    let statusMessage: String?
    let onSyncRoundToFirestore: () -> Void
    let onSelectHole: (Int) -> Void
    let onShareRoundJson: () -> Void
    let onShareRoundKml: () -> Void
    let onBackToRecord: () -> Void

    @Environment(\.golfColors) private var golfColors

    private var totalScore: Int { round.holes.reduce(0) { $0 + $1.score } }
    private var totalPar: Int { round.holes.reduce(0) { $0 + $1.par } }
    private var totalPutts: Int { round.holes.reduce(0) { $0 + $1.putts } }
    private var diffLabel: String {
        let diff = totalScore - totalPar
        if diff > 0 { return "+\(diff)" }
        if diff == 0 { return "E" }
        return "\(diff)"
    }

    var body: some View {
        NavigationStack {
            List {
                if let statusMessage, !statusMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Section {
                        Text(statusMessage)
                            .font(.caption)
                    }
                }

                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(round.date) \(round.courseName)")
                            .font(.subheadline.bold())
                        Text("トータル: \(totalScore) (\(diffLabel)) / \(totalPutts) パット")
                            .font(.title2.bold())
                        if !savedFileName.isEmpty {
                            Text("保存ファイル: \(savedFileName)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .listRowBackground(golfColors.primary.opacity(0.18))
                }

                Section {
                    HStack {
                        Text("Hole").frame(maxWidth: .infinity, alignment: .leading)
                        Text("Par").frame(width: 44, alignment: .leading)
                        Text("距離").frame(width: 64, alignment: .leading)
                        Text("スコア(パット)").frame(width: 100, alignment: .trailing)
                    }
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)

                    ForEach(Array(round.holes.enumerated()), id: \.offset) { index, hole in
                        Button {
                            onSelectHole(index)
                        } label: {
                            HStack {
                                Text(hole.displayHoleLabel).frame(maxWidth: .infinity, alignment: .leading)
                                Text("\(hole.par)").frame(width: 44, alignment: .leading)
                                Text("\(hole.totalDistance)y").frame(width: 64, alignment: .leading)
                                Text("\(hole.score) (\(hole.putts))").frame(width: 100, alignment: .trailing)
                            }
                            .foregroundStyle(Color.primary)
                        }
                    }
                }
            }
            .navigationTitle("ラウンド完了・スコアカード")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("記録へ戻る", action: onBackToRecord)
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    Button(action: onSyncRoundToFirestore) {
                        Text(isSyncingRound ? "クラウド同期中..." : "クラウド保存（Firestore同期）")
                            .font(.body.bold())
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isSyncingRound)

                    HStack(spacing: 8) {
                        Button("JSONを共有", action: onShareRoundJson)
                            .buttonStyle(.bordered)
                            .frame(maxWidth: .infinity)

                        Button("KMLを共有", action: onShareRoundKml)
                            .buttonStyle(.bordered)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(12)
                .background(.regularMaterial)
            }
        }
    }
}

struct ScorecardScreen: View {
    let round: Round
    let savedFileName: String
    let onSelectHole: (Int) -> Void
    let onBack: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("自動保存先: \(savedFileName)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section {
                    HStack {
                        Text("Hole").frame(maxWidth: .infinity, alignment: .leading)
                        Text("Par").frame(width: 44, alignment: .leading)
                        Text("距離").frame(width: 64, alignment: .leading)
                        Text("スコア(パット)").frame(width: 100, alignment: .trailing)
                    }
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)

                    ForEach(Array(round.holes.enumerated()), id: \.offset) { index, hole in
                        Button {
                            onSelectHole(index)
                        } label: {
                            HStack {
                                Text(hole.displayHoleLabel).frame(maxWidth: .infinity, alignment: .leading)
                                Text("\(hole.par)").frame(width: 44, alignment: .leading)
                                Text("\(hole.totalDistance)y").frame(width: 64, alignment: .leading)
                                Text("\(hole.score) (\(hole.putts))").frame(width: 100, alignment: .trailing)
                            }
                            .foregroundStyle(Color.primary)
                        }
                    }
                }
            }
            .navigationTitle("スコアカード")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("戻る", action: onBack)
                }
            }
        }
    }
}

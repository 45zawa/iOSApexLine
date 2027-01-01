import SwiftUI

struct RecordHoleScreen: View {
    let state: GolfUiState
    let hole: Hole
    let onPrevHole: () -> Void
    let onNextHole: () -> Void
    let onUpdateHoleInfo: (Int, Int) -> Void
    let onAddShot: () -> Void
    let onUpdateShot: (Shot) -> Void
    let onRemoveShot: (String) -> Void
    var onToggleWedgeDegreeMode: (Bool) -> Void = { _ in }
    var onRequestShotLocation: (String) -> Void = { _ in }
    var onSelectGpsCandidate: (String, Int) -> Void = { _, _ in }
    var onSyncRoundToFirestore: () -> Void = {}
    var onExportAndShareRoundKml: () -> Void = {}
    var onExportAndShareHoleKml: () -> Void = {}
    var onExportAndShareRoundJson: () -> Void = {}
    var onPickKmlToImport: () -> Void = {}
    var onClearStatusMessage: () -> Void = {}
    let onNavigateScorecard: () -> Void
    var onBackToTop: () -> Void = {}
    var onEnterScreenOff: () -> Void = {}

    @State private var showFinishScorecard = false

    private var evaluatedShots: [EvaluatedShot] { hole.getEvaluatedShots() }

    var body: some View {
        if showFinishScorecard, let round = state.round {
            RoundFinishedScorecardScreen(
                round: round,
                savedFileName: state.lastSavedFileName,
                isSyncingRound: state.isSyncingRound,
                statusMessage: state.statusMessage,
                onSyncRoundToFirestore: onSyncRoundToFirestore,
                onSelectHole: { index in
                    showFinishScorecard = false
                    let diff = index - state.currentHoleIndex
                    if diff < 0 {
                        for _ in 0..<(-diff) { onPrevHole() }
                    } else if diff > 0 {
                        for _ in 0..<diff { onNextHole() }
                    }
                },
                onShareRoundJson: onExportAndShareRoundJson,
                onShareRoundKml: onExportAndShareRoundKml,
                onBackToRecord: { showFinishScorecard = false }
            )
        } else {
            VStack(spacing: 0) {
                HoleHeader(
                    hole: hole,
                    hasPrev: state.hasPrevHole,
                    hasNext: state.hasNextHole,
                    onPrev: onPrevHole,
                    onNext: onNextHole,
                    onBackToTop: onBackToTop,
                    onFinishRound: { showFinishScorecard = true },
                    onUpdateHoleInfo: onUpdateHoleInfo,
                    onOpenScorecard: onNavigateScorecard,
                    onEnterScreenOff: onEnterScreenOff
                )

                ScrollView {
                    LazyVStack(spacing: 12) {
                        if let msg = state.statusMessage, !msg.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            HStack {
                                Text(msg)
                                    .font(.caption)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Button("閉じる", action: onClearStatusMessage)
                                    .font(.caption)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color(.secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }

                        ForEach(evaluatedShots, id: \.shot.id) { evaluated in
                            let shotId = evaluated.shot.id
                            let candidates = state.shotGpsCandidates[shotId] ?? []
                            let candidateCount = candidates.count
                            let selectedIndex = state.selectedGpsCandidateIndex[shotId] ?? (candidateCount - 1)

                            let outcomeLabel: String = {
                                switch evaluated.outcome {
                                case .CupIn:
                                    return "結果 ➔ カップイン（または次打を追加）"
                                case .NextShot(let next):
                                    let distStr = next.surface == .GREEN
                                        ? String(format: "%.1fm", next.puttDistanceMeters)
                                        : "\(next.remainingDistanceYards)y"
                                    return "結果 ➔ 次打: \(next.surface.compactLabel()) (残り \(distStr))"
                                }
                            }()

                            ShotBlockCard(
                                strokeNumber: evaluated.shotNumber,
                                shot: evaluated.shot,
                                outcomeLabel: outcomeLabel,
                                userSettings: state.userSettings,
                                isFetchingLocation: state.isFetchingLocation,
                                onRequestLocation: { onRequestShotLocation(shotId) },
                                gpsCandidateCount: candidateCount,
                                selectedGpsCandidateIndex: selectedIndex,
                                onSelectGpsCandidate: { index in onSelectGpsCandidate(shotId, index) },
                                hole: hole,
                                onUpdate: onUpdateShot,
                                onDelete: { onRemoveShot(shotId) }
                            )
                        }

                        Button(action: onAddShot) {
                            Text("＋ 次のショットを追加")
                                .font(.body.bold())
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(12)
                }
            }
        }
    }
}

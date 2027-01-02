import SwiftUI

struct RecordHoleScreen: View {
    let state: GolfUiState
    let hole: Hole
    let onPrevHole: () -> Void
    let onNextHole: () -> Void
    let onUpdateHoleInfo: (Int, Int) -> Void
    let onAddShot: () -> Void
    var onConcedePuttAndNextHole: () -> Void = {}
    var tutorialStep: TutorialStep? = nil
    var onCupIn: () -> Void = {}
    var onTutorialBlocked: (String) -> Void = {}
    let onUpdateShot: (Shot) -> Void
    let onRemoveShot: (String) -> Void
    var onToggleWedgeDegreeMode: (Bool) -> Void = { _ in }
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

    private var tutorialActive: Bool { tutorialStep != nil }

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
                    highlightNextHole: tutorialStep == .h2NextHole,
                    onPrev: onPrevHole,
                    onNext: onNextHole,
                    onBackToTop: onBackToTop,
                    onFinishRound: {
                        if tutorialActive {
                            onTutorialBlocked("ガイド中は、指示されたボタンでホールを終えてください。")
                        } else {
                            showFinishScorecard = true
                        }
                    },
                    onUpdateHoleInfo: onUpdateHoleInfo,
                    onOpenScorecard: {
                        if tutorialActive {
                            onTutorialBlocked("ガイド中はスコアカードを開けません。")
                        } else {
                            onNavigateScorecard()
                        }
                    },
                    onEnterScreenOff: {
                        if tutorialActive {
                            onTutorialBlocked("ガイド中は画面オフを使えません。")
                        } else {
                            onEnterScreenOff()
                        }
                    }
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
                            let outcomeLabel: String = {
                                switch evaluated.outcome {
                                case .CupIn:
                                    return evaluated.shot.isConceded
                                        ? "結果 ➔ ホールアウト（OKパット）"
                                        : "結果 ➔ カップイン（または次打を追加）"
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
                                hole: hole,
                                isLastShot: {
                                    if case .CupIn = evaluated.outcome { return true }
                                    return false
                                }(),
                                highlightCupIn: tutorialStep == .h1CupIn,
                                highlightConcedePutt: tutorialStep == .h3Ok,
                                onCupIn: {
                                    if tutorialActive {
                                        onCupIn()
                                    } else if state.hasNextHole {
                                        onNextHole()
                                    } else {
                                        showFinishScorecard = true
                                    }
                                },
                                onConcedePutt: {
                                    onConcedePuttAndNextHole()
                                    if !tutorialActive && !state.hasNextHole {
                                        showFinishScorecard = true
                                    }
                                },
                                onUpdate: onUpdateShot,
                                onDelete: { onRemoveShot(evaluated.shot.id) }
                            )
                        }

                        if hole.shots.isEmpty {
                            Button(action: onAddShot) {
                                Text("ティーショットを追加")
                                    .font(.body.bold())
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tutorialHighlight(
                                tutorialStep == .h1AddTee
                                    || tutorialStep == .h2AddTee
                                    || tutorialStep == .h3AddTee
                            )
                            .padding(.top, 120)
                        } else {
                            Button(action: onAddShot) {
                                Text("＋ 次のショットを追加")
                                    .font(.body.bold())
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tutorialHighlight(
                                tutorialStep == .h1AddNext
                                    || tutorialStep == .h2AddNextAuto
                                    || tutorialStep == .h2AddApproachShots
                                    || tutorialStep == .h3AddApproach
                            )
                        }
                    }
                    .padding(12)
                    .padding(.bottom, tutorialActive ? 230 : 0)
                }
            }
        }
    }
}

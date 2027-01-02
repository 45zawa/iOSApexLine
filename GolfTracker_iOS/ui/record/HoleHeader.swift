import SwiftUI

struct HoleHeader: View {
    let hole: Hole
    let hasPrev: Bool
    let hasNext: Bool
    let onPrev: () -> Void
    let onNext: () -> Void
    var onBackToTop: () -> Void = {}
    var onFinishRound: () -> Void = {}
    let onUpdateHoleInfo: (Int, Int) -> Void
    let onOpenScorecard: () -> Void
    var onEnterScreenOff: () -> Void = {}
    var highlightNextHole: Bool = false

    @Environment(\.golfColors) private var golfColors

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                VStack(spacing: 2) {
                    Text("\(hole.displayHoleLabel)  Par \(hole.par) /\(hole.totalDistance)y")
                        .font(.headline.bold())
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    Text("スコア: \(hole.score) (\(hole.putts)パット)")
                        .font(.subheadline)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)

                HStack {
                    Button(action: onBackToTop) {
                        HStack(spacing: 2) {
                            Image(systemName: "chevron.left")
                                .font(.caption.weight(.semibold))
                            Text("トップ")
                                .font(.caption.weight(.medium))
                        }
                        .foregroundStyle(golfColors.primary)
                        .padding(.vertical, 4)
                    }
                    Spacer()
                }
            }


            HStack {
                Button(action: onPrev) {
                    Text("＜前H")
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                        .foregroundStyle(hasPrev ? golfColors.primary : golfColors.primary.opacity(0.35))
                        .padding(.vertical, 4)
                }
                .disabled(!hasPrev)

                Spacer()

                Button(action: onEnterScreenOff) {
                    Text("画面オフ")
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                        .foregroundStyle(golfColors.primary)
                        .padding(.vertical, 4)
                }

                Spacer()

                Button(action: onOpenScorecard) {
                    Text("スコアカード")
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                        .foregroundStyle(golfColors.primary)
                        .padding(.vertical, 4)
                }

                Spacer()

                Button(action: hasNext ? onNext : onFinishRound) {
                    Text(hasNext ? "次H＞" : "終了")
                        .font(.subheadline.weight(.bold))
                        .lineLimit(1)
                        .foregroundStyle(golfColors.primary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                }
                .tutorialHighlight(highlightNextHole, cornerRadius: 8)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.regularMaterial)
    }
}

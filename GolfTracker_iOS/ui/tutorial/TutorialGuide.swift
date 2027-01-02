import SwiftUI

/// 操作ガイドのステップ定義。ガイドは3つに分かれていて、それぞれ単独で
/// 開始・完了できる（分け方は `TutorialKind`）。
///
/// 文言と順序はAndroid版（ui/tutorial/TutorialGuide.kt）と同一にそろえる。
/// ガイド中のコース・ラウンド・クラブ変更はサンドボックスとして扱い、
/// 実データへ保存しない（保存抑止は各Helper側で行う）。
enum TutorialStep: String, CaseIterable, Equatable, Sendable {
    case courseNew
    case coursePhotoMethod
    case coursePhotoAlbum
    case coursePhotoPick
    case courseSave
    case h1AddTee
    case h1AddNext
    case h1Green
    case h1Slope
    case h1Distance3m
    case h1CupIn
    case h2AddTee
    case h2AddNextAuto
    case h2ChangeClub
    case h2ChangeLie
    case h2AddApproachShots
    case h2Green
    case h2NextHole
    case h3AddTee
    case h3AddApproach
    case h3Ok
    case clubAdd
    case clubToOutBag
    case clubBackToBag
    case clubDistance
    case clubDeleteEdit
    case clubDelete
    case complete

    var title: String {
        switch self {
        case .courseNew: return "コースを追加する"
        case .coursePhotoMethod: return "写真取り込みを選ぶ"
        case .coursePhotoAlbum: return "ガイド用画像を読み込む"
        case .coursePhotoPick: return "ガイド用画像を選ぶ"
        case .courseSave: return "読み取り結果を保存する"
        case .h1AddTee: return "1ホール目：ティーショット"
        case .h1AddNext: return "1ホール目：グリーンに乗ったことにする"
        case .h1Green: return "1ホール目：ライをグリーンにする"
        case .h1Slope: return "1ホール目：パットラインを選ぶ"
        case .h1Distance3m: return "1ホール目：距離を3mにする"
        case .h1CupIn: return "1ホール目：カップイン"
        case .h2AddTee: return "2ホール目：ティーショット"
        case .h2AddNextAuto: return "2ホール目：次のショットを追加"
        case .h2ChangeClub: return "2ホール目：クラブを変更する"
        case .h2ChangeLie: return "2ホール目：ライを変更する"
        case .h2AddApproachShots: return "2ホール目：アプローチまで進める"
        case .h2Green: return "2ホール目：グリーンに乗せる"
        case .h2NextHole: return "2ホール目：次Hで進む"
        case .h3AddTee: return "3ホール目：ティーショット"
        case .h3AddApproach: return "3ホール目：アプローチを追加"
        case .h3Ok: return "3ホール目：OKボタンを使う"
        case .clubAdd: return "クラブ設定：クラブを追加する"
        case .clubToOutBag: return "クラブ設定：バッグから外す"
        case .clubBackToBag: return "クラブ設定：バッグに戻す"
        case .clubDistance: return "クラブ設定：飛距離を設定する"
        case .clubDeleteEdit: return "クラブ設定：編集モードにする"
        case .clubDelete: return "クラブ設定：クラブを削除する"
        case .complete: return "操作ガイド完了"
        }
    }

    var bodyText: String {
        switch self {
        case .courseNew:
            return "まずは練習用コースを作ります。右上の「新規コース」を押してください。"
        case .coursePhotoMethod:
            return "「写真取り込み」を押してください。実際のスコアカードもこの流れで登録します。"
        case .coursePhotoAlbum:
            return "「アルバムから画像を選択（複数枚可）」か、その下の「ガイド用画像を使用」を押してください。"
        case .coursePhotoPick:
            return "アルバムに保存した「APEX LINE ガイド用スコアカード」の画像を選んでください。選べないときは「新規コース」→「写真取り込み」を開き直して、「ガイド用画像を使用」を押しても進めます。ガイド中は実際の読み取りを行わず、練習用コースを表示します。"
        case .courseSave:
            return "3ホール（パー3・パー5・パー3）になっていることを確認して、「保存」を押してください。"
        case .h1AddTee:
            return "パー3です。「ティーショットを追加」を押してください。"
        case .h1AddNext:
            return "ティーショットがグリーンに乗った想定で、「＋ 次のショットを追加」を押してください。次のカードがパットになります。"
        case .h1Green:
            return "2打目のカードで、ライの「ｸﾞﾘｰﾝ」を押してください。"
        case .h1Slope:
            return "パットラインから「上り」など、どれか1つを選んでください。傾斜を記録しておくと、後で振り返れます。"
        case .h1Distance3m:
            return "「+0.5」ボタンかスライダーで、残りパットを3.0mにしてください。"
        case .h1CupIn:
            return "2打目カードの「カップイン」を押してください。パー3を2打なのでバーディです。"
        case .h2AddTee:
            return "パー5です。「ティーショットを追加」を押してください。"
        case .h2AddNextAuto:
            return "「＋ 次のショットを追加」を押してください。残り距離が自動で減ることを確認します。"
        case .h2ChangeClub:
            return "2打目のクラブ名を押して、別のクラブに変更してください。残り距離に合わせて自動で選ばれたクラブを、自分で変えることもできます。"
        case .h2ChangeLie:
            return "2打目のライを「ﾗﾌ」に変更してください。ボールがある場所を記録します。"
        case .h2AddApproachShots:
            return "「＋ 次のショットを追加」を2回押して、4打目のカードまで作ってください。追加するたびに残り距離が自動で計算されます。"
        case .h2Green:
            return "4打目のライを「ｸﾞﾘｰﾝ」に変更してください。"
        case .h2NextHole:
            return "今度は「カップイン」ではなく、画面上の「次H＞」を押してください。ホールを進める方法は2つあります。"
        case .h3AddTee:
            return "最後のパー3です。「ティーショットを追加」を押してください。"
        case .h3AddApproach:
            return "「＋ 次のショットを追加」を押してください。2打目がカップ近くに寄った想定です。"
        case .h3Ok:
            return "2打目カードの「OK（＋1・次H）」を押してください。OKパット1打を足して、ホールを終えるボタンです。"
        case .clubAdd:
            return "クラブ設定です。「新規クラブ」に「ガイド用7W」が入っているので、「追加」を押してください。"
        case .clubToOutBag:
            return "下へスクロールして「ガイド用7W」のチェックを外してください。バッグ外へ移動します。"
        case .clubBackToBag:
            return "バッグ外にある「ガイド用7W」のチェックを付けて、バッグに戻してください。"
        case .clubDistance:
            return "「ガイド用7W」の飛距離を180ydから190ydに変更してください。この飛距離が、残り距離の自動計算に使われます。"
        case .clubDeleteEdit:
            return "「クラブ設定」の横にある「編集」を押してください。"
        case .clubDelete:
            return "「ガイド用7W」のゴミ箱アイコンを押して削除してください。ガイド用のクラブなので、実データには残りません。"
        case .complete:
            return "お疲れさまでした。ガイド中のデータは保存されていないので、元の画面に戻ります。"
        }
    }

    var isHoleStep: Bool {
        switch self {
        case .h1AddTee, .h1AddNext, .h1Green, .h1Slope, .h1Distance3m, .h1CupIn,
             .h2AddTee, .h2AddNextAuto, .h2ChangeClub, .h2ChangeLie,
             .h2AddApproachShots, .h2Green, .h2NextHole,
             .h3AddTee, .h3AddApproach, .h3Ok:
            return true
        default:
            return false
        }
    }

}

enum TutorialEvent: Equatable, Sendable {
    case newCourseTapped
    case photoMethodTapped
    case albumTapped
    case clubEditModeTapped
}

/// 操作ガイドの3つの入口。どれも単独で開始・完了でき、最後は共通の
/// `.complete` で終わる。進捗表示はこの steps の実数で出す。
/// Android版（TutorialKind）と同一にそろえる。
enum TutorialKind: String, CaseIterable, Equatable, Sendable, Identifiable {
    case course
    case round
    case club

    var id: String { rawValue }

    var title: String {
        switch self {
        case .course: return "コース追加方法"
        case .round: return "ラウンド記録方法"
        case .club: return "クラブ設定方法"
        }
    }

    var description: String {
        switch self {
        case .course: return "写真取り込みでコースを登録する流れ"
        case .round: return "練習用3ホールでショットを記録する流れ"
        case .club: return "クラブの追加・バッグの出し入れ・飛距離・削除"
        }
    }

    var steps: [TutorialStep] {
        switch self {
        case .course:
            return [
                .courseNew, .coursePhotoMethod, .coursePhotoAlbum,
                .coursePhotoPick, .courseSave, .complete
            ]
        case .round:
            return [
                .h1AddTee, .h1AddNext, .h1Green, .h1Slope, .h1Distance3m,
                .h1CupIn, .h2AddTee, .h2AddNextAuto, .h2ChangeClub,
                .h2ChangeLie, .h2AddApproachShots, .h2Green, .h2NextHole,
                .h3AddTee, .h3AddApproach, .h3Ok, .complete
            ]
        case .club:
            return [
                .clubAdd, .clubToOutBag, .clubBackToBag, .clubDistance,
                .clubDeleteEdit, .clubDelete, .complete
            ]
        }
    }

    var firstStep: TutorialStep { steps[0] }

    /// このガイドの中でのステップ番号（1始まり）。含まれないステップは1を返す。
    func stepNumber(of step: TutorialStep) -> Int {
        (steps.firstIndex(of: step) ?? 0) + 1
    }
}

enum TutorialData {
    static let courseId = "tutorial_guide_course"
    static let subCourseId = "tutorial_guide_sub_course"
    static let roundId = "tutorial_guide_round"
    static let courseName = "ガイド用コース"
    static let guideClubLabel = "ガイド用7W"
    static let guideClubInitialDistanceYards = 180
    static let guideClubTargetDistanceYards = 190
    /// Assets.xcassets内のガイド用スコアカード画像名。
    static let scorecardImageName = "tutorial_scorecard"

    static var course: GolfCourse {
        GolfCourse(
            id: courseId,
            name: courseName,
            teeNames: ["レギュラー"],
            subCourses: [
                SubCourse(
                    id: subCourseId,
                    name: "ガイド",
                    holes: [
                        HoleTemplate(
                            holeNumberInSubCourse: 1,
                            par: 3,
                            teeYardages: [TeeYardage(teeName: "レギュラー", yardage: 150)]
                        ),
                        HoleTemplate(
                            holeNumberInSubCourse: 2,
                            par: 5,
                            teeYardages: [TeeYardage(teeName: "レギュラー", yardage: 500)]
                        ),
                        HoleTemplate(
                            holeNumberInSubCourse: 3,
                            par: 3,
                            teeYardages: [TeeYardage(teeName: "レギュラー", yardage: 160)]
                        )
                    ]
                )
            ],
            sourceType: "TUTORIAL",
            isFavorite: false
        )
    }

    /// ラウンド記録ガイド用に内部で用意する練習用ラウンド。
    /// コース追加を経由せず記録操作から始めるため、ショットなしの3ホールで作る。
    /// 保存はせず、メモリ上のサンドボックスとしてだけ使う。
    static func round(date: String) -> Round {
        let holes = course.buildRoundHoles(
            frontSubCourseId: subCourseId,
            backSubCourseId: "NONE",
            selectedTee: "レギュラー"
        ).map { hole -> Hole in
            var copy = hole
            copy.shots = []
            return copy
        }
        return Round(
            id: roundId,
            date: date,
            courseName: courseName,
            holes: holes
        )
    }

    /// ガイド中はGeminiを呼ばず、この固定ドラフトを読み取り結果として扱う。
    static var scorecardDraft: ScorecardDraft {
        let holes = [
            ScorecardDraftHole(
                holeNumber: 1, par: 3,
                yardagesByTee: ["レギュラー": 150], confidence: 1.0
            ),
            ScorecardDraftHole(
                holeNumber: 2, par: 5,
                yardagesByTee: ["レギュラー": 500], confidence: 1.0
            ),
            ScorecardDraftHole(
                holeNumber: 3, par: 3,
                yardagesByTee: ["レギュラー": 160], confidence: 1.0
            )
        ]
        return ScorecardDraft(
            courseName: courseName,
            subCourseName: "ガイド",
            detectedTees: ["レギュラー"],
            holes: holes,
            subCourses: [
                ScorecardSubCourseDraft(subCourseName: "ガイド", holes: holes)
            ]
        )
    }
}

/// 画面下に重ねるガイドのコーチカード（進捗・指示・終了ボタン）。
struct TutorialCoachCard: View {
    let state: GolfUiState
    let kind: TutorialKind
    let step: TutorialStep
    let canResetHole: Bool
    let onEndTutorial: () -> Void
    let onResetHole: () -> Void
    let onPrimaryAction: () -> Void

    @Environment(\.golfColors) private var golfColors
    @Environment(\.colorScheme) private var colorScheme

    private var totalSteps: Int { kind.steps.count }
    private var stepNumber: Int { kind.stepNumber(of: step) }

    private var primaryActionLabel: String? {
        switch step {
        case .coursePhotoPick: return "アルバムを開く"
        case .complete: return "ガイドを終える"
        default: return nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(kind.title) \(stepNumber)/\(totalSteps)")
                    .font(.subheadline.bold())
                    .foregroundStyle(golfColors.primary)
                Spacer()
                if step != .complete {
                    Button("ガイドを終了", action: onEndTutorial)
                        .font(.subheadline)
                }
            }

            ProgressView(
                value: Double(stepNumber),
                total: Double(totalSteps)
            )
            .tint(golfColors.primary)

            Text(step.title)
                .font(.headline.bold())

            Text(tutorialBodyText)
                .font(.subheadline)

            if let statusMessage = state.statusMessage,
               !statusMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(statusMessage)
                    .font(.caption.bold())
                    .foregroundStyle(.red)
            }

            if canResetHole || primaryActionLabel != nil {
                HStack {
                    Spacer()
                    if canResetHole {
                        Button("このホールをやり直す", action: onResetHole)
                            .font(.subheadline)
                    }
                    if let primaryActionLabel {
                        Button(primaryActionLabel, action: onPrimaryAction)
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            colorScheme == .dark
                ? Color.apexPrimaryContainerDark
                : Color.apexPrimaryContainer
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(golfColors.primary, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(radius: 8)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private var tutorialBodyText: String {
        switch step {
        case .h1Distance3m:
            let shots = state.currentHole?.shots ?? []
            if shots.count > 1, shots[1].puttDistanceMeters > 0 {
                return "今は\(String(format: "%.1f", shots[1].puttDistanceMeters))mです。「+0.5」「-0.5」ボタンかスライダーで、残りパットを3.0mにしてください。"
            }
            return step.bodyText
        case .h2ChangeClub:
            let shots = state.currentHole?.shots ?? []
            if shots.count > 1 {
                let secondShot = shots[1]
                return "残り距離は自動で\(secondShot.remainingDistanceYards)yになりました。今のクラブは\(secondShot.displayClubName)です。クラブ名を押して、別のクラブに変更してください。"
            }
            return step.bodyText
        case .clubDistance:
            if let guideClub = state.userSettings.clubSettings.first(
                where: { $0.id == state.tutorialGuideClubId }
            ) {
                return "「ガイド用7W」は今\(guideClub.defaultDistanceYards)ydです。190ydに変更してください。この飛距離が、残り距離の自動計算に使われます。"
            }
            return step.bodyText
        case .complete:
            switch kind {
            case .course:
                return "お疲れさまでした。コース追加の流れはこれで終わりです。ガイド中のデータは保存されていないので、元の画面に戻ります。"
            case .round:
                return "お疲れさまでした。3ホールの記録の流れはこれで終わりです。ガイド中のデータは保存されていないので、元の画面に戻ります。"
            case .club:
                return "お疲れさまでした。クラブ設定の流れはこれで終わりです。ガイド中のデータは保存されていないので、元の画面に戻ります。"
            }
        default:
            return step.bodyText
        }
    }
}

/// ガイドで今操作してほしい対象に付けるハイライト（脈動する枠線）。
///
/// 座標オーバーレイではなく対象自体に枠を付ける方式なので、シート内でも
/// 効き、スクロール位置やキーボード表示で対象が隠れてもガイドは壊れない
/// （対象が見えているときだけ枠が見える）。
/// Android版（Modifier.tutorialHighlight）と見た目をそろえる。
struct TutorialHighlightModifier: ViewModifier {
    let active: Bool
    var cornerRadius: CGFloat = 12

    @Environment(\.golfColors) private var golfColors
    @State private var pulsing: Bool = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if active {
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .stroke(
                            golfColors.primary.opacity(pulsing ? 1 : 0.35),
                            lineWidth: 3
                        )
                }
            }
            .onAppear {
                if active { startPulsing() }
            }
            .onChange(of: active) { _, newValue in
                if newValue {
                    startPulsing()
                } else {
                    pulsing = false
                }
            }
    }

    private func startPulsing() {
        pulsing = false
        withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) {
            pulsing = true
        }
    }
}

extension View {
    func tutorialHighlight(
        _ active: Bool,
        cornerRadius: CGFloat = 12
    ) -> some View {
        modifier(TutorialHighlightModifier(active: active, cornerRadius: cornerRadius))
    }
}

/// 「操作ガイド」を押したとき下に展開する3つの選択肢。
/// ホーム・設定で共通に使う（初回ダイアログはボタン形式のため別）。
struct TutorialKindOptionsView: View {
    let onSelect: (TutorialKind) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(TutorialKind.allCases) { kind in
                Button {
                    onSelect(kind)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(kind.title)
                            .font(.subheadline.bold())
                        Text("\(kind.description)（全\(kind.steps.count)ステップ）")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.bordered)
            }
        }
    }
}

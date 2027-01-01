import SwiftUI

struct FileManagerView: View {
    let savedFiles: [String]
    let savedKmlFiles: [String]
    let onLoadRound: (String) -> Void
    var onLoadRoundData: (String) -> Round? = { _ in nil }
    let onDeleteFile: (String) -> Void
    let onDeleteKmlFile: (String) -> Void
    let onShareKmlFileName: (String) -> Void
    let onPickKmlToImport: () -> Void
    let onBack: () -> Void

    @Environment(\.golfColors) private var golfColors

    @State private var selectedRoundSheetItem: RoundSheetItem? = nil

    private struct RoundSheetItem: Identifiable {
        let id: String
        let round: Round
        let fileName: String
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    Text("保存済みラウンドJSON (\(savedFiles.count)件)")
                        .font(.headline.bold())

                    if savedFiles.isEmpty {
                        Text("保存されているJSONファイルはありません。")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(savedFiles, id: \.self) { fileName in
                            roundFileCard(fileName: fileName)
                        }
                    }

                    Divider()
                        .padding(.vertical, 8)

                    HStack(alignment: .center) {
                        Text("保存済みKML (\(savedKmlFiles.count)件)")
                            .font(.headline.bold())
                            .frame(maxWidth: .infinity, alignment: .leading)

                        Button("KML取込", action: onPickKmlToImport)
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }

                    if savedKmlFiles.isEmpty {
                        Text("保存されているKMLファイルはありません。")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(savedKmlFiles, id: \.self) { kmlName in
                            kmlFileCard(kmlName: kmlName)
                        }
                    }
                }
                .padding(16)
            }
            .navigationTitle("ファイル管理")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("戻る", action: onBack)
                }
            }
            .sheet(item: $selectedRoundSheetItem) { item in
                roundScorecardSheet(item: item)
                    .presentationDetents([.medium, .large])
            }
        }
    }

    // MARK: - Cards

    private func roundFileCard(fileName: String) -> some View {
        let round = onLoadRoundData(fileName)

        return VStack(alignment: .leading, spacing: 6) {
            if let round {
                let summary = makeRoundSummary(round: round)

                Text("\(round.date) \(round.courseName)")
                    .font(.headline.bold())

                Text("スコア: \(summary.totalScore) (\(summary.diffStr)) / パット: \(summary.totalPutts) / \(summary.recordedHolesCount)H記録")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(golfColors.primary)

                Text(fileName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text(fileName)
                    .font(.subheadline.bold())
            }

            HStack(spacing: 4) {
                Spacer()

                if let round {
                    Button("スコアカード") {
                        selectedRoundSheetItem = RoundSheetItem(
                            id: fileName,
                            round: round,
                            fileName: fileName
                        )
                    }
                    .font(.caption.bold())
                }

                Button("開く") {
                    onLoadRound(fileName)
                }
                .font(.caption.bold())

                Button("削除", role: .destructive) {
                    onDeleteFile(fileName)
                }
                .font(.caption.bold())
            }
        }
        .padding(12)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func kmlFileCard(kmlName: String) -> some View {
        HStack(spacing: 8) {
            Text(kmlName)
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button("共有") {
                onShareKmlFileName(kmlName)
            }
            .font(.caption.bold())

            Button("削除", role: .destructive) {
                onDeleteKmlFile(kmlName)
            }
            .font(.caption.bold())
        }
        .padding(12)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Scorecard Sheet

    private func roundScorecardSheet(item: RoundSheetItem) -> some View {
        let round = item.round
        let summary = makeRoundSummary(round: round)

        return NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text("\(round.date) - \(round.courseName)")
                    .font(.headline.bold())

                Text("スコア: \(summary.totalScore) (\(summary.diffStr)) / パット: \(summary.totalPutts) / \(summary.recordedHolesCount)H記録")
                    .font(.subheadline.bold())
                    .foregroundStyle(golfColors.primary)

                Text("ファイル: \(item.fileName)")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Divider()

                Text("ホール別スコアカード")
                    .font(.subheadline.bold())

                HStack {
                    Text("Hole")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("Par")
                        .frame(width: 44, alignment: .leading)
                    Text("距離")
                        .frame(width: 68, alignment: .leading)
                    Text("スコア(パット)")
                        .frame(width: 108, alignment: .leading)
                }
                .font(.caption.bold())

                Divider()

                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(Array(round.holes.enumerated()), id: \.offset) { _, hole in
                            HStack {
                                Text("\(hole.holeNumber)H (\(hole.subCourseName))")
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Text("\(hole.par)")
                                    .frame(width: 44, alignment: .leading)
                                Text("\(hole.totalDistance)y")
                                    .frame(width: 68, alignment: .leading)
                                Text("\(hole.score) (\(hole.putts))")
                                    .frame(width: 108, alignment: .leading)
                            }
                            .font(.caption)
                            .padding(.vertical, 4)
                        }
                    }
                }

                HStack(spacing: 8) {
                    Button {
                        let targetFile = item.fileName
                        selectedRoundSheetItem = nil
                        onLoadRound(targetFile)
                    } label: {
                        Text("このラウンドを開く")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)

                    Button("閉じる") {
                        selectedRoundSheetItem = nil
                    }
                    .buttonStyle(.bordered)
                }
                .padding(.vertical, 4)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .navigationTitle("スコアカード")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    // MARK: - Summary Helper

    private struct RoundSummary {
        let totalScore: Int
        let diffStr: String
        let totalPutts: Int
        let recordedHolesCount: Int
    }

    private func makeRoundSummary(round: Round) -> RoundSummary {
        let totalPar = round.holes.reduce(0) { $0 + $1.par }
        let totalScore = round.holes.reduce(0) { $0 + $1.score }
        let diff = totalScore - totalPar
        let diffStr: String
        if diff > 0 {
            diffStr = "+\(diff)"
        } else if diff == 0 {
            diffStr = "E"
        } else {
            diffStr = "\(diff)"
        }
        let totalPutts = round.holes.reduce(0) { $0 + $1.putts }
        let recordedHolesCount = round.holes.count(where: { !$0.shots.isEmpty })

        return RoundSummary(
            totalScore: totalScore,
            diffStr: diffStr,
            totalPutts: totalPutts,
            recordedHolesCount: recordedHolesCount
        )
    }
}

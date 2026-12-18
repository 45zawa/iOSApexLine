import SwiftUI
import PhotosUI
import CoreLocation
import UniformTypeIdentifiers

struct ContentView: View {
    private let storage = RoundStorage()
    private let locationTracker = LocationTracker()
    private let scorecardExtractor = GeminiScorecardExtractor()
    private let kmlExporter = KmlExporter()
    private let kmlImporter = KmlImporter()

    @State private var permissionManager = CLLocationManager()
    @State private var selectedPhotoItems: [PhotosPickerItem] = []

    @State private var latestRound: Round?
    @State private var latestKmlURL: URL?
    @State private var latestScorecardDraft: ScorecardDraft?
    @State private var statusMessage = "各ボタンから既存機能の動作確認ができます。"
    @State private var logLines: [String] = []
    @State private var isBusy = false
    @State private var showKmlImporter = false

    // RecordHoleScreen テスト用
    @State private var showRecordHoleSheet = false
    @State private var activeHoleIndex = 0
    @State private var wedgeDegreeMode = false
    @State private var gpsCandidateCounts: [String: Int] = [:]
    @State private var selectedGpsCandidateIndices: [String: Int] = [:]
    @State private var statusBannerMessage: String? = nil

    var body: some View {
        NavigationStack {
            GolfTrackerTheme(darkTheme: true) {
                List {
                    statusSection
                    recordHoleSection
                    testRoundSection
                    kmlSection
                    gpsSection
                    scorecardSection
                    logSection
                }
                .navigationTitle("APEX LINE (検証メニュー)")
                .disabled(isBusy)
                .onChange(of: selectedPhotoItems) { _, newItems in
                    guard !newItems.isEmpty else { return }
                    Task {
                        await extractScorecard(from: newItems)
                    }
                }
                .fileImporter(
                    isPresented: $showKmlImporter,
                    allowedContentTypes: [.xml, .data, UTType(filenameExtension: "kml") ?? .xml, UTType(filenameExtension: "kmz") ?? .data],
                    allowsMultipleSelection: false
                ) { result in
                    handleKmlImportResult(result)
                }
                .sheet(isPresented: $showRecordHoleSheet) {
                    recordHoleSheet
                }
            }
        }
    }

    // MARK: - Sections

    private var recordHoleSection: some View {
        Section("0. RecordHoleScreen テスト") {
            Button("RecordHoleScreen を開く") {
                _ = ensureEditableRound()
                activeHoleIndex = 0
                showRecordHoleSheet = true
            }
            .buttonStyle(.borderedProminent)

            Button("18Hテストラウンドを用意して開く") {
                createTestRound()
                activeHoleIndex = 0
                showRecordHoleSheet = true
            }

            if let round = latestRound, !round.holes.isEmpty {
                let idx = min(max(0, activeHoleIndex), round.holes.count - 1)
                let hole = round.holes[idx]
                Text("対象: \(round.courseName) / H\(hole.holeNumber) (\(hole.shots.count)打)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var statusSection: some View {
        Section("現在のステータス") {
            HStack(spacing: 10) {
                if isBusy {
                    ProgressView()
                }
                Text(statusMessage)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var testRoundSection: some View {
        Section("1. テストラウンド生成") {
            Button("18Hテストラウンドを生成して保存") {
                createTestRound()
            }

            if let round = latestRound {
                VStack(alignment: .leading, spacing: 4) {
                    Text("対象ラウンド: \(round.courseName)")
                        .font(.subheadline.bold())
                    Text("日付: \(round.date) / ホール数: \(round.holes.count)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            let savedFiles = storage.listSavedFiles()
            Text("保存済みラウンドJSON件数: \(savedFiles.count)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var kmlSection: some View {
        Section("2. KML 出力・共有・取込") {
            Button("テストラウンドからKMLを生成して保存") {
                exportKmlFromLatestRound()
            }

            if let kmlURL = latestKmlURL {
                Text("生成KML: \(kmlURL.lastPathComponent)")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Button("共有シートを開く") {
                    let ok = KmlShareHelper.shareKmlFile(kmlFileURL: kmlURL)
                    appendLog("KML共有シート起動: \(ok)")
                }

                Button("Google Earth（または共有）で開く") {
                    let ok = KmlShareHelper.openKmlInGoogleEarth(kmlFileURL: kmlURL)
                    appendLog("Google Earth起動/フォールバック: \(ok)")
                }
            }

            Button("KML / KMZ ファイルを取り込む") {
                showKmlImporter = true
            }
        }
    }

    private var gpsSection: some View {
        Section("3. GPS 測位") {
            Button("位置情報権限をリクエスト") {
                permissionManager.requestWhenInUseAuthorization()
                appendLog("位置情報権限リクエスト送信（現在: \(locationTracker.hasLocationPermission())）")
            }

            Button("現在地を取得（＋検証ログ保存）") {
                Task {
                    await fetchCurrentLocation()
                }
            }
        }
    }

    private var scorecardSection: some View {
        Section("4. スコアカード抽出（Gemini）") {
            PhotosPicker(
                selection: $selectedPhotoItems,
                maxSelectionCount: 4,
                matching: .images
            ) {
                Label("スコアカード画像を選択して解析", systemImage: "doc.text.viewfinder")
            }

            if let draft = latestScorecardDraft {
                VStack(alignment: .leading, spacing: 4) {
                    Text("抽出コース名: \(draft.courseName.isEmpty ? "(未取得)" : draft.courseName)")
                        .font(.subheadline.bold())
                    Text("ティー数: \(draft.detectedTees.count) / サブコース数: \(draft.subCourses.count)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var logSection: some View {
        Section("実行ログ") {
            if logLines.isEmpty {
                Text("ログはまだありません。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(logLines.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.caption.monospaced())
                }
            }
        }
    }

    // MARK: - RecordHoleScreen Sheet

    private var recordHoleSheet: some View {
        let round = ensureEditableRound()
        let safeIndex = min(max(0, activeHoleIndex), max(0, round.holes.count - 1))
        let hole = round.holes[safeIndex]
        let uiState = makeGolfUiState(for: round, holeIndex: safeIndex)

        return NavigationStack {
            RecordHoleScreen(
                state: uiState,
                hole: hole,
                onPrevHole: {
                    activeHoleIndex = max(0, safeIndex - 1)
                },
                onNextHole: {
                    activeHoleIndex = min(max(0, round.holes.count - 1), safeIndex + 1)
                },
                onUpdateHoleInfo: { par, yardage in
                    updateHoleInfo(holeIndex: safeIndex, par: par, yardage: yardage)
                },
                onAddShot: {
                    addShot(toHoleIndex: safeIndex)
                },
                onUpdateShot: { updatedShot in
                    updateShot(inHoleIndex: safeIndex, updatedShot: updatedShot)
                },
                onRemoveShot: { shotId in
                    removeShot(inHoleIndex: safeIndex, shotId: shotId)
                },
                onToggleWedgeDegreeMode: { enabled in
                    wedgeDegreeMode = enabled
                },
                onRequestShotLocation: { shotId in
                    Task {
                        await requestLocationForShot(holeIndex: safeIndex, shotId: shotId)
                    }
                },
                onSelectGpsCandidate: { shotId, candidateIndex in
                    selectedGpsCandidateIndices[shotId] = candidateIndex
                    appendLog("GPS候補選択: shot=\(shotId), idx=\(candidateIndex)")
                },
                onSyncRoundToFirestore: {
                    appendLog("Firestore同期ボタン押下（検証メニュー）")
                },
                onExportAndShareRoundKml: {
                    exportKmlFromLatestRound()
                },
                onExportAndShareHoleKml: {
                    exportKmlFromLatestRound()
                },
                onExportAndShareRoundJson: {
                    saveLatestRoundToStorage()
                },
                onPickKmlToImport: {
                    showKmlImporter = true
                },
                onClearStatusMessage: {
                    statusBannerMessage = nil
                },
                onNavigateScorecard: {
                    showRecordHoleSheet = false
                },
                onEnterScreenOff: {
                    appendLog("省電力モード要求（検証メニュー）")
                }
            )
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("閉じる") {
                        showRecordHoleSheet = false
                    }
                }
            }
        }
    }

    // MARK: - Helpers

    private func ensureEditableRound() -> Round {
        if let current = latestRound, !current.holes.isEmpty {
            return current
        }
        if let firstFile = storage.listSavedFiles().first,
           let loaded = storage.loadRound(fileName: firstFile),
           !loaded.holes.isEmpty {
            latestRound = loaded
            return loaded
        }
        if let created = try? storage.createAndSaveTestRound().round, !created.holes.isEmpty {
            latestRound = created
            return created
        }
        fatalError("テスト用ラウンドを生成できませんでした")
    }

    private func makeGolfUiState(for round: Round, holeIndex: Int) -> GolfUiState {
        var uiState = GolfUiState(
            savedFileNames: storage.listSavedFiles(),
            savedKmlFileNames: storage.listSavedKmlFiles(),
            savedCourses: storage.loadCourses(),
            devTestGpsFileNames: storage.listDevTestGpsFiles(),
            userSettings: storage.loadSettings(),
            pastRounds: storage.loadAllRounds()
        )
        uiState.currentHoleIndex = holeIndex
        uiState.statusMessage = statusBannerMessage
        return uiState
    }


    private func updateHoleInfo(holeIndex: Int, par: Int, yardage: Int) {
        guard var round = latestRound, round.holes.indices.contains(holeIndex) else { return }
        round.holes[holeIndex].par = par
        round.holes[holeIndex].totalDistance = yardage
        latestRound = round
    }


    private func addShot(toHoleIndex holeIndex: Int) {
        guard var round = latestRound, round.holes.indices.contains(holeIndex) else { return }
        let nextStroke = round.holes[holeIndex].shots.count + 1
        let newShot = Shot(
            clubName: nextStroke == 1 ? "1W" : "7I",
            remainingDistanceYards: nextStroke == 1 ? 380 : 150,
            surface: nextStroke == 1 ? .TEE : .FAIRWAY
        )
        round.holes[holeIndex].shots.append(newShot)
        latestRound = round
        appendLog("打数追加: H\(holeIndex + 1) \(nextStroke)打目")
    }

    private func updateShot(inHoleIndex holeIndex: Int, updatedShot: Shot) {
        guard var round = latestRound, round.holes.indices.contains(holeIndex) else { return }
        if let idx = round.holes[holeIndex].shots.firstIndex(where: { $0.id == updatedShot.id }) {
            round.holes[holeIndex].shots[idx] = updatedShot
            latestRound = round
        }
    }

    private func removeShot(inHoleIndex holeIndex: Int, shotId: String) {
        guard var round = latestRound, round.holes.indices.contains(holeIndex) else { return }
        round.holes[holeIndex].shots.removeAll { $0.id == shotId }
        latestRound = round
        appendLog("打数削除: H\(holeIndex + 1)")
    }


    private func requestLocationForShot(holeIndex: Int, shotId: String) async {
        let fetchResult = await locationTracker.getCurrentLocation()
        switch fetchResult {
        case .success(let coords):
            guard var round = latestRound,
                  round.holes.indices.contains(holeIndex),
                  let idx = round.holes[holeIndex].shots.firstIndex(where: { $0.id == shotId }) else { return }
            round.holes[holeIndex].shots[idx].latitude = coords.latitude
            round.holes[holeIndex].shots[idx].longitude = coords.longitude
            round.holes[holeIndex].shots[idx].altitudeMeters = coords.altitudeMeters
            latestRound = round
            let nextCount = (gpsCandidateCounts[shotId] ?? 0) + 1
            gpsCandidateCounts[shotId] = nextCount
            selectedGpsCandidateIndices[shotId] = nextCount - 1
            appendLog("GPS反映: H\(holeIndex + 1) #\(nextCount)")
        case .permissionRequired:
            statusBannerMessage = "位置情報権限が必要です。"
        case .locationDisabled:
            statusBannerMessage = "端末の位置情報サービスが無効です。"
        case .timeout:
            statusBannerMessage = "GPS測位がタイムアウトしました。"
        case .error(let message):
            statusBannerMessage = "GPSエラー: \(message)"
        }
    }


    private func saveLatestRoundToStorage() {
        guard let round = latestRound else { return }
        do {
            let url = try storage.saveRound(round)
            statusBannerMessage = "保存完了: \(url.lastPathComponent)"
            appendLog("ラウンド保存完了: \(url.lastPathComponent)")
        } catch {
            statusBannerMessage = "保存エラー: \(error.localizedDescription)"
            appendLog("ERROR 保存: \(error.localizedDescription)")
        }
    }

    // MARK: - Existing Actions

    private func createTestRound() {
        do {
            let result = try storage.createAndSaveTestRound()
            latestRound = result.round
            statusMessage = "18Hテストラウンドを保存しました: \(result.fileURL.lastPathComponent)"
            appendLog("テストラウンド保存完了: \(result.fileURL.lastPathComponent)")
        } catch {
            statusMessage = "テストラウンド生成エラー: \(error.localizedDescription)"
            appendLog("ERROR テストラウンド: \(error.localizedDescription)")
        }
    }

    private func exportKmlFromLatestRound() {
        let targetRound: Round
        if let current = latestRound {
            targetRound = current
        } else if let firstFile = storage.listSavedFiles().first,
                  let loaded = storage.loadRound(fileName: firstFile) {
            targetRound = loaded
            latestRound = loaded
        } else {
            do {
                targetRound = try storage.createAndSaveTestRound().round
                latestRound = targetRound
            } catch {
                statusMessage = "ラウンド用意に失敗: \(error.localizedDescription)"
                return
            }
        }

        let settings = storage.loadSettings()
        let kmlXml = kmlExporter.exportRound(round: targetRound, settings: settings)
        do {
            let baseName = "\(targetRound.date)_\(targetRound.courseName)"
            let url = try storage.saveKmlFile(baseName: baseName, kmlContent: kmlXml)
            latestKmlURL = url
            statusMessage = "KMLを保存しました: \(url.lastPathComponent)"
            appendLog("KML出力完了: \(url.lastPathComponent) (\(kmlXml.utf8.count) bytes)")
        } catch {
            statusMessage = "KML保存エラー: \(error.localizedDescription)"
            appendLog("ERROR KML保存: \(error.localizedDescription)")
        }
    }

    private func handleKmlImportResult(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer {
                if accessed { url.stopAccessingSecurityScopedResource() }
            }

            do {
                let data = try Data(contentsOf: url)
                let baseRound: Round
                if let current = latestRound {
                    baseRound = current
                } else {
                    baseRound = try storage.createAndSaveTestRound().round
                }
                let importResult = try kmlImporter.importFromBytes(
                    bytes: data,
                    fileName: url.lastPathComponent,
                    targetRound: baseRound
                )

                latestRound = importResult.updatedRound
                statusMessage = "KML取込完了: \(importResult.updatedShotCount)打目更新（全\(importResult.totalPlacemarksRead)件）"
                appendLog("KML取込完了: \(url.lastPathComponent) / 更新\(importResult.updatedShotCount)打")
            } catch {
                statusMessage = "KML取込エラー: \(error.localizedDescription)"
                appendLog("ERROR KML取込: \(error.localizedDescription)")
            }

        case .failure(let error):
            statusMessage = "ファイル選択エラー: \(error.localizedDescription)"
            appendLog("ERROR ファイル選択: \(error.localizedDescription)")
        }
    }

    private func fetchCurrentLocation() async {
        isBusy = true
        statusMessage = "GPS測位中..."
        defer { isBusy = false }

        let fetchResult = await locationTracker.getCurrentLocation()
        switch fetchResult {
        case .success(let coords):
            let altText = coords.altitudeMeters.map { String(format: "%.1fm", $0) } ?? "なし"
            let accText = coords.accuracyMeters.map { String(format: "%.1fm", $0) } ?? "不明"
            statusMessage = String(
                format: "測位成功 (%.6f, %.6f) 精度:%@ 高度:%@ [%@]",
                coords.latitude,
                coords.longitude,
                accText,
                altText,
                coords.sourceType
            )
            appendLog("GPS成功: lat=\(coords.latitude), lon=\(coords.longitude), type=\(coords.sourceType)")

            if let savedLogURL = try? storage.saveDevTestGpsRecord(coords: coords) {
                appendLog("検証用GPSログ保存: \(savedLogURL.lastPathComponent)")
            }

        case .permissionRequired:
            statusMessage = "位置情報権限が必要です。先に権限リクエストを実行してください。"
            appendLog("GPS失敗: permissionRequired")

        case .locationDisabled:
            statusMessage = "端末の位置情報サービスが無効です。"
            appendLog("GPS失敗: locationDisabled")

        case .timeout:
            statusMessage = "GPS測位がタイムアウトしました。"
            appendLog("GPS失敗: timeout")

        case .error(let message):
            statusMessage = "GPSエラー: \(message)"
            appendLog("ERROR GPS: \(message)")
        }
    }

    private func extractScorecard(from items: [PhotosPickerItem]) async {
        isBusy = true
        statusMessage = "スコアカード画像を読み込み・解析中..."
        defer {
            isBusy = false
            selectedPhotoItems = []
        }

        var tempPaths: [String] = []
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("scorecard_verify_\(UUID().uuidString)", isDirectory: true)

        do {
            try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
            defer {
                try? FileManager.default.removeItem(at: tempDir)
            }

            for (index, item) in items.enumerated() {
                if let data = try await item.loadTransferable(type: Data.self) {
                    let fileURL = tempDir.appendingPathComponent("card_\(index).jpg")
                    try data.write(to: fileURL)
                    tempPaths.append(fileURL.path)
                }
            }

            let draft = try await scorecardExtractor.extractDraftFromImageUris(tempPaths)
            latestScorecardDraft = draft
            statusMessage = "スコアカード抽出完了: \(draft.courseName.isEmpty ? "コース名なし" : draft.courseName)"
            appendLog("Gemini抽出完了: course=\(draft.courseName), tees=\(draft.detectedTees.joined(separator: ","))")
        } catch {
            statusMessage = "スコアカード抽出エラー: \(error.localizedDescription)"
            appendLog("ERROR スコアカード抽出: \(error.localizedDescription)")
        }
    }

    private func appendLog(_ message: String) {
        logLines.insert(message, at: 0)
        if logLines.count > 30 {
            logLines.removeLast(logLines.count - 30)
        }
    }
}

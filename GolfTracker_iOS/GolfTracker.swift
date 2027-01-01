import SwiftUI
import PhotosUI
import CoreLocation
import UniformTypeIdentifiers
import UIKit
import GoogleSignIn
import FirebaseCore
import FirebaseAuth
import FirebaseAppCheck

@main
struct GolfTrackerApp: App {
    @State private var viewModel: RoundViewModel
    private let storage: RoundStorage
    private let locationTracker: LocationTracker
    private let scorecardExtractor: GeminiScorecardExtractor
    private let kmlExporter: KmlExporter
    private let kmlImporter: KmlImporter

    @State private var permissionManager = CLLocationManager()
    @State private var pendingShotId: String? = nil
    @State private var originalScreenBrightness: CGFloat? = nil

    // スコアカード撮影・複数画像選択の状態
    @State private var scorecardCaptureUris: [String] = []
    @State private var activeCaptureFileURL: URL? = nil
    @State private var autoExtractOnSingleCapture: Bool = false
    @State private var showCameraSheet: Bool = false
    @State private var showPhotosPicker: Bool = false
    @State private var selectedPhotoItems: [PhotosPickerItem] = []

    // KML / KMZ インポート
    @State private var showKmlImporter: Bool = false

    init() {
        if FirebaseApp.app() == nil {
            #if DEBUG
            let providerFactory = AppCheckDebugProviderFactory()
            AppCheck.setAppCheckProviderFactory(providerFactory)
            #endif
            FirebaseApp.configure()
        }

        let storage = RoundStorage()
        let kmlExporter = KmlExporter()
        let kmlImporter = KmlImporter()
        let scorecardExtractor = GeminiScorecardExtractor()
        let locationTracker = LocationTracker()

        self.storage = storage
        self.locationTracker = locationTracker
        self.scorecardExtractor = scorecardExtractor
        self.kmlExporter = kmlExporter
        self.kmlImporter = kmlImporter
        _viewModel = State(
            wrappedValue: RoundViewModel(
                storage: storage,
                kmlExporter: kmlExporter,
                kmlImporter: kmlImporter,
                scorecardExtractor: scorecardExtractor
            )
        )
    }

    var body: some Scene {
        WindowGroup {
            GolfTrackerTheme(darkTheme: true) {
                AppScreenView(
                    viewModel: viewModel,
                    onGoogleLogin: { startGoogleLogin() },
                    onGoogleLogout: { startGoogleLogout() },
                    onRequestShotLocation: { shotId in
                        requestLocationForShot(shotId: shotId)
                    },
                    onExportRoundKmlOnly: {
                        viewModel.exportRoundKml()
                    },
                    onExportHoleKmlOnly: {
                        viewModel.exportCurrentHoleKml()
                    },
                    onExportAndShareRoundKml: {
                        if let url = viewModel.exportRoundKml() {
                            shareFile(url: url)
                        }
                    },
                    onExportAndShareHoleKml: {
                        if let url = viewModel.exportCurrentHoleKml() {
                            shareFile(url: url)
                        }
                    },
                    onExportAndShareRoundJson: {
                        if let url = viewModel.exportCurrentRoundJsonFile() {
                            shareFile(url: url)
                        }
                    },
                    onShareExistingKmlFile: { url in
                        shareFile(url: url)
                    },
                    onOpenKmlInGoogleEarth: { url in
                        openKmlInGoogleEarth(url: url)
                    },
                    onPickKmlToImport: {
                        showKmlImporter = true
                    },
                    onScreenOffStateChanged: { isOff in
                        applyScreenOffBrightness(dimmed: isOff)
                    },
                    scorecardCaptureUris: scorecardCaptureUris,
                    onCaptureSingleScorecardAndExtract: {
                        requestScorecardCamera(immediateExtract: true)
                    },
                    onAddScorecardPhotoForMultiScan: {
                        requestScorecardCamera(immediateExtract: false)
                    },
                    onRemoveScorecardCaptureUri: { targetUri in
                        scorecardCaptureUris.removeAll { $0 == targetUri }
                    },
                    onClearScorecardCaptureUris: {
                        scorecardCaptureUris.removeAll()
                    },
                    onExtractCapturedScorecardPhotos: {
                        let uris = scorecardCaptureUris
                        scorecardCaptureUris.removeAll()
                        viewModel.extractCourseFromScorecardUris(uris)
                    },
                    onPickScorecardImagesFromGallery: {
                        showPhotosPicker = true
                    }
                )
            }
            .onOpenURL { url in
                GIDSignIn.sharedInstance.handle(url)
            }
            .photosPicker(
                isPresented: $showPhotosPicker,
                selection: $selectedPhotoItems,
                maxSelectionCount: 4,
                matching: .images
            )
            .onChange(of: selectedPhotoItems) { _, newItems in
                guard !newItems.isEmpty else { return }
                Task {
                    await handlePickedScorecardPhotos(newItems)
                }
            }
            .sheet(isPresented: $showCameraSheet) {
                ScorecardCameraSheet(
                    onCapture: { image in
                        handleCapturedScorecardImage(image)
                    },
                    onCancel: {
                        handleCameraCancelled()
                    }
                )
            }
            .fileImporter(
                isPresented: $showKmlImporter,
                allowedContentTypes: [
                    .xml,
                    .data,
                    UTType(filenameExtension: "kml") ?? .xml,
                    UTType(filenameExtension: "kmz") ?? .data
                ],
                allowsMultipleSelection: false
            ) { result in
                handleKmlImportResult(result)
            }
            .onDisappear {
                applyScreenOffBrightness(dimmed: false)
            }
        }
    }

    // MARK: - Auth (Google Sign-In / Firebase Auth)

    private func startGoogleLogin() {
        guard !viewModel.uiState.isAuthLoading else { return }
        guard let clientID = FirebaseApp.app()?.options.clientID else {
            let msg = "GoogleService-Info.plist の CLIENT_ID が見つかりません。"
            viewModel.setAuthError(msg)
            viewModel.setStatusMessage(msg)
            return
        }
        guard let presentingVC = topViewControllerForAuth() else {
            let msg = "ログイン画面を表示できませんでした。"
            viewModel.setAuthError(msg)
            viewModel.setStatusMessage(msg)
            return
        }

        viewModel.setAuthLoading(true)
        viewModel.setAuthError(nil)

        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        GIDSignIn.sharedInstance.signIn(withPresenting: presentingVC) { result, error in
            Task { @MainActor in
                if let error {
                    let msg = "Googleログインに失敗しました: \(error.localizedDescription)"
                    viewModel.setAuthError(msg)
                    viewModel.setStatusMessage(msg)
                    viewModel.setAuthLoading(false)
                    return
                }

                guard let user = result?.user,
                      let idToken = user.idToken?.tokenString else {
                    let msg = "Googleトークンを取得できませんでした。"
                    viewModel.setAuthError(msg)
                    viewModel.setStatusMessage(msg)
                    viewModel.setAuthLoading(false)
                    return
                }

                let credential = GoogleAuthProvider.credential(
                    withIDToken: idToken,
                    accessToken: user.accessToken.tokenString
                )

                do {
                    _ = try await Auth.auth().signIn(with: credential)
                    viewModel.refreshAuthUser()
                    viewModel.setAuthError(nil)
                    viewModel.setStatusMessage("Googleログインが完了しました。")
                } catch {
                    let msg = "Firebase認証に失敗しました: \(error.localizedDescription)"
                    viewModel.setAuthError(msg)
                    viewModel.setStatusMessage(msg)
                }
                viewModel.setAuthLoading(false)
            }
        }
    }

    private func startGoogleLogout() {
        guard !viewModel.uiState.isAuthLoading else { return }
        viewModel.setAuthLoading(true)
        GIDSignIn.sharedInstance.signOut()
        do {
            try Auth.auth().signOut()
            viewModel.refreshAuthUser()
            viewModel.setAuthError(nil)
            viewModel.setStatusMessage("ログアウトしました。")
        } catch {
            let msg = "ログアウトに失敗しました: \(error.localizedDescription)"
            viewModel.setAuthError(msg)
            viewModel.setStatusMessage(msg)
        }
        viewModel.setAuthLoading(false)
    }

    private func topViewControllerForAuth() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let root = scenes
            .first(where: { $0.activationState == .foregroundActive })?
            .windows.first(where: { $0.isKeyWindow })?.rootViewController
            ?? scenes.flatMap(\.windows).first?.rootViewController

        var current = root
        while let presented = current?.presentedViewController {
            current = presented
        }
        return current
    }

    // MARK: - Location

    private func requestLocationForShot(shotId: String) {
        let status = permissionManager.authorizationStatus
        if status == .authorizedWhenInUse || status == .authorizedAlways {
            triggerLocationFetch(shotId: shotId)
        } else if status == .notDetermined {
            pendingShotId = shotId
            permissionManager.requestWhenInUseAuthorization()
            viewModel.setStatusMessage("位置情報の権限を確認しています。許可後に再度お試しください。")
        } else {
            viewModel.setFetchingLocation(false)
            viewModel.setStatusMessage("位置情報の権限が許可されていません。設定アプリから許可してください。")
        }
    }

    private func triggerLocationFetch(shotId: String) {
        guard !viewModel.uiState.isFetchingLocation else { return }
        viewModel.setFetchingLocation(true)
        Task {
            let result = await locationTracker.getCurrentLocation()
            await MainActor.run {
                viewModel.handleLocationFetchResult(shotId: shotId, result: result)
            }
        }
    }

    // MARK: - Scorecard Camera & Gallery

    private func requestScorecardCamera(immediateExtract: Bool) {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            viewModel.setStatusMessage("この端末ではカメラ撮影を利用できません。ギャラリーから選択してください。")
            return
        }
        autoExtractOnSingleCapture = immediateExtract
        showCameraSheet = true
    }

    private func handleCapturedScorecardImage(_ image: UIImage) {
        showCameraSheet = false
        let immediate = autoExtractOnSingleCapture
        autoExtractOnSingleCapture = false

        guard let data = image.jpegData(compressionQuality: 0.85) else {
            viewModel.setStatusMessage("撮影した画像の変換に失敗しました。")
            return
        }

        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("scorecard_captures", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let fileURL = dir.appendingPathComponent("scorecard_\(UUID().uuidString.prefix(8)).jpg")

        do {
            try data.write(to: fileURL)
            activeCaptureFileURL = fileURL
            let updated = scorecardCaptureUris + [fileURL.path]
            scorecardCaptureUris = updated

            if immediate {
                viewModel.extractCourseFromScorecardUris(updated)
                scorecardCaptureUris = []
            } else {
                viewModel.setStatusMessage("画像を\(updated.count)枚追加しました。裏面を追加するか「解析を開始」を押してください。")
            }
        } catch {
            viewModel.setStatusMessage("撮影画像の保存に失敗しました: \(error.localizedDescription)")
        }
    }

    private func handleCameraCancelled() {
        showCameraSheet = false
        autoExtractOnSingleCapture = false
        activeCaptureFileURL = nil
        viewModel.setStatusMessage("撮影がキャンセルされました。")
    }

    private func handlePickedScorecardPhotos(_ items: [PhotosPickerItem]) async {
        defer {
            Task { @MainActor in
                selectedPhotoItems = []
            }
        }

        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("scorecard_picked", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        var paths: [String] = []
        for (index, item) in items.enumerated() {
            if let data = try? await item.loadTransferable(type: Data.self) {
                let url = dir.appendingPathComponent("picked_\(index)_\(UUID().uuidString.prefix(6)).jpg")
                if (try? data.write(to: url)) != nil {
                    paths.append(url.path)
                }
            }
        }

        await MainActor.run {
            if paths.isEmpty {
                viewModel.setStatusMessage("画像が選択されませんでした。")
            } else {
                viewModel.extractCourseFromScorecardUris(paths)
                scorecardCaptureUris = []
            }
        }
    }

    // MARK: - KML Import / Share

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
                viewModel.importKmlData(data, fileName: url.lastPathComponent)
            } catch {
                viewModel.setStatusMessage("ファイル読込エラー: \(error.localizedDescription)")
            }

        case .failure(let error):
            viewModel.setStatusMessage("ファイル選択エラー: \(error.localizedDescription)")
        }
    }

    private func shareFile(url: URL) {
        let ok = KmlShareHelper.shareKmlFile(kmlFileURL: url)
        if !ok {
            viewModel.setStatusMessage("共有シートを開けませんでした: \(url.lastPathComponent)")
        }
    }

    private func openKmlInGoogleEarth(url: URL) {
        let ok = KmlShareHelper.openKmlInGoogleEarth(kmlFileURL: url)
        if !ok {
            viewModel.setStatusMessage("Google Earthを開けませんでした。他のアプリで共有をお試しください。")
        }
    }

    // MARK: - Screen Off Brightness

    private func applyScreenOffBrightness(dimmed: Bool) {
        if dimmed {
            if originalScreenBrightness == nil {
                originalScreenBrightness = UIScreen.main.brightness
            }
            UIScreen.main.brightness = 0.01
        } else if let restored = originalScreenBrightness {
            UIScreen.main.brightness = restored
            originalScreenBrightness = nil
        }
    }
}

// MARK: - Camera Sheet

private struct ScorecardCameraSheet: UIViewControllerRepresentable {
    let onCapture: (UIImage) -> Void
    let onCancel: () -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onCapture: onCapture, onCancel: onCancel)
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onCapture: (UIImage) -> Void
        let onCancel: () -> Void

        init(onCapture: @escaping (UIImage) -> Void, onCancel: @escaping () -> Void) {
            self.onCapture = onCapture
            self.onCancel = onCancel
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                onCapture(image)
            } else {
                onCancel()
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onCancel()
        }
    }
}

import SwiftUI
import PhotosUI
import CoreLocation
import UniformTypeIdentifiers
import UIKit
import GoogleSignIn
import AuthenticationServices
import CryptoKit
import Security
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

    // Sign in with Apple 用の生nonce（リクエスト時に生成し、完了時にFirebaseへ渡す）
    @State private var currentAppleNonce: String? = nil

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
            GolfTrackerTheme {
                AppScreenView(
                    viewModel: viewModel,
                    onGoogleLogin: { startGoogleLogin() },
                    onAppleLoginRequest: { request in configureAppleLoginRequest(request) },
                    onAppleLoginCompletion: { result in handleAppleLoginCompletion(result) },
                    onLogout: { startLogout() },
                    onDeleteAccount: { startAccountDeletion() },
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

    // MARK: - Auth (Google / Apple Sign-In / Firebase Auth)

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

        // setAuthLoading(true) がエラー表示もクリアする（setAuthErrorはloadingをfalseに戻すため後置しない）
        viewModel.setAuthLoading(true)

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

    // SignInWithAppleButton のリクエスト設定。nonceはSHA256ハッシュ化してAppleへ渡し、
    // 生nonceは完了時にFirebase credentialへ渡す（リプレイ防止の標準手順）。
    private func configureAppleLoginRequest(_ request: ASAuthorizationAppleIDRequest) {
        let nonce = randomNonceString()
        currentAppleNonce = nonce
        request.requestedScopes = [.fullName, .email]
        request.nonce = sha256(nonce)
    }

    private func handleAppleLoginCompletion(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .failure(let error):
            currentAppleNonce = nil
            // ユーザーがシートを閉じただけのキャンセルは騒がしくしない
            if let authError = error as? ASAuthorizationError, authError.code == .canceled {
                return
            }
            let msg = "Appleログインに失敗しました: \(error.localizedDescription)"
            viewModel.setAuthError(msg)
            viewModel.setStatusMessage(msg)

        case .success(let authorization):
            guard let appleIDCredential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let nonce = currentAppleNonce,
                  let identityToken = appleIDCredential.identityToken,
                  let idTokenString = String(data: identityToken, encoding: .utf8) else {
                currentAppleNonce = nil
                let msg = "Appleトークンを取得できませんでした。"
                viewModel.setAuthError(msg)
                viewModel.setStatusMessage(msg)
                return
            }
            currentAppleNonce = nil

            // 氏名・メールは初回認証時のみ渡る。fullNameはcredentialに含めて
            // Firebaseの表示名に反映させる（取れなければ既存の「未設定」表示のまま）。
            let fullName = appleIDCredential.fullName
            let credential = OAuthProvider.appleCredential(
                withIDToken: idTokenString,
                rawNonce: nonce,
                fullName: fullName
            )

            viewModel.setAuthLoading(true)

            Task { @MainActor in
                do {
                    let authResult = try await Auth.auth().signIn(with: credential)

                    // credential経由で表示名が入らなかった場合の保険（初回のみ氏名が取れるため）
                    if (authResult.user.displayName ?? "").isEmpty,
                       let fullName {
                        let formattedName = PersonNameComponentsFormatter().string(from: fullName)
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        if !formattedName.isEmpty {
                            let changeRequest = authResult.user.createProfileChangeRequest()
                            changeRequest.displayName = formattedName
                            try? await changeRequest.commitChanges()
                        }
                    }

                    viewModel.refreshAuthUser()
                    viewModel.setAuthError(nil)
                    viewModel.setStatusMessage("Appleログインが完了しました。")
                } catch {
                    let msg = "Firebase認証に失敗しました: \(error.localizedDescription)"
                    viewModel.setAuthError(msg)
                    viewModel.setStatusMessage(msg)
                }
                viewModel.setAuthLoading(false)
            }
        }
    }

    private func randomNonceString(length: Int = 32) -> String {
        precondition(length > 0)
        var randomBytes = [UInt8](repeating: 0, count: length)
        let errorCode = SecRandomCopyBytes(kSecRandomDefault, randomBytes.count, &randomBytes)
        precondition(errorCode == errSecSuccess, "nonce生成に失敗しました: \(errorCode)")

        let charset: [Character] =
            Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        return String(randomBytes.map { charset[Int($0) % charset.count] })
    }

    private func sha256(_ input: String) -> String {
        let hashedData = SHA256.hash(data: Data(input.utf8))
        return hashedData.map { String(format: "%02x", $0) }.joined()
    }

    // Apple側にsignOutはないため、GoogleのsignOutとFirebaseのsignOutで両対応する
    private func startLogout() {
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

    // MARK: - Account Deletion (審査ガイドライン5.1.1(v))

    // 流れ: 本人確認（再認証）→ Appleトークン失効（Appleの場合）→
    // クラウドデータ削除（users/{uid}/rounds/* と users/{uid}）→ Firebase Authユーザー削除。
    // 再認証を最初に行うことで、削除途中で requiresRecentLogin に当たって
    // 「データだけ消えた」状態になるのを避ける。
    // 端末内のラウンド記録・コース・設定はアカウントに紐付いていない
    // （ログイン前や別アカウントでも同じファイルを共有する）ため削除せず残し、
    // 確認ダイアログでもその旨を明記している。
    private func startAccountDeletion() {
        guard !viewModel.uiState.isAuthLoading else { return }
        guard let user = Auth.auth().currentUser else {
            let msg = "ログインしていないため、アカウントを削除できません。"
            viewModel.setAuthError(msg)
            viewModel.setStatusMessage(msg)
            return
        }
        viewModel.setAuthLoading(true)
        viewModel.setStatusMessage("アカウント削除の本人確認をしています...")
        Task { @MainActor in
            await performAccountDeletion(user: user)
        }
    }

    @MainActor
    private func performAccountDeletion(user: User) async {
        // 1. 本人確認（再認証）。Appleの場合は失効用のauthorizationCodeも受け取る
        var appleAuthorizationCode: String? = nil
        let providerIDs = user.providerData.map(\.providerID)
        do {
            if providerIDs.contains("apple.com") {
                appleAuthorizationCode = try await reauthenticateWithApple(user: user)
            } else if providerIDs.contains("google.com") {
                try await reauthenticateWithGoogle(user: user)
            }
            // Google/Apple以外のプロバイダはこのアプリでは作成されないため、
            // その場合は再認証なしで進み、requiresRecentLoginなら下で案内する
        } catch {
            if isAuthCancellation(error) {
                viewModel.setAuthError(nil)
                viewModel.setStatusMessage("アカウント削除をキャンセルしました。何も削除されていません。")
            } else {
                let msg = "本人確認に失敗したため、アカウント削除を中止しました。何も削除されていません: \(error.localizedDescription)"
                viewModel.setAuthError(msg)
                viewModel.setStatusMessage(msg)
            }
            viewModel.setAuthLoading(false)
            return
        }

        // 2. Appleトークンの失効（Sign in with Apple利用時の要件）。
        //    Firebase側にServices IDとOAuthコードフロー設定（Team ID・Key ID・.p8キー）が
        //    入っていないと失敗する。その場合でもアカウント削除自体は止めず、
        //    完了メッセージで失効できなかったことを伝える。
        var appleRevokeFailure: String? = nil
        if let appleAuthorizationCode {
            do {
                try await Auth.auth().revokeToken(withAuthorizationCode: appleAuthorizationCode)
            } catch {
                appleRevokeFailure = error.localizedDescription
            }
        }

        // 3. クラウドデータの削除（Authユーザーより先。逆だと権限で消せなくなる）
        do {
            try await viewModel.deleteCloudData(uid: user.uid)
        } catch {
            var msg = "クラウドデータの削除に失敗したため、アカウントは削除されていません。通信環境を確認して、もう一度お試しください: \(error.localizedDescription)"
            if let appleRevokeFailure {
                msg += "（Appleトークンの失効も失敗しています: \(appleRevokeFailure)）"
            }
            viewModel.setAuthError(msg)
            viewModel.setStatusMessage(msg)
            viewModel.setAuthLoading(false)
            return
        }

        // 4. Firebase Authユーザー本体の削除
        do {
            try await user.delete()
        } catch {
            let nsError = error as NSError
            let msg: String
            if nsError.code == AuthErrorCode.requiresRecentLogin.rawValue {
                msg = "クラウドデータは削除しましたが、アカウント本体の削除には再ログインが必要です。一度ログアウトして再ログインした直後に、もう一度「アカウントを削除」を実行してください。"
            } else {
                msg = "クラウドデータは削除しましたが、アカウント本体の削除に失敗しました。もう一度「アカウントを削除」を実行してください: \(error.localizedDescription)"
            }
            viewModel.refreshAuthUser()
            viewModel.setAuthError(msg)
            viewModel.setStatusMessage(msg)
            viewModel.setAuthLoading(false)
            return
        }

        GIDSignIn.sharedInstance.signOut()
        currentAppleNonce = nil
        viewModel.refreshAuthUser()
        viewModel.setAuthError(nil)
        if let appleRevokeFailure {
            viewModel.setStatusMessage("アカウントとクラウドデータを削除しました。ただしAppleトークンの失効に失敗しました（\(appleRevokeFailure)）。設定アプリの「Appleでサインイン」から連携を解除できます。端末内のラウンド記録は残っています。")
        } else {
            viewModel.setStatusMessage("アカウントとクラウドデータを削除しました。端末内のラウンド記録は残っています。")
        }
        viewModel.setAuthLoading(false)
    }

    private func reauthenticateWithGoogle(user: User) async throws {
        guard let clientID = FirebaseApp.app()?.options.clientID else {
            throw AccountDeletionError(message: "GoogleService-Info.plist の CLIENT_ID が見つかりません。")
        }
        guard let presentingVC = topViewControllerForAuth() else {
            throw AccountDeletionError(message: "本人確認画面を表示できませんでした。")
        }

        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        let credential: AuthCredential = try await withCheckedThrowingContinuation { continuation in
            GIDSignIn.sharedInstance.signIn(withPresenting: presentingVC) { result, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let googleUser = result?.user,
                      let idToken = googleUser.idToken?.tokenString else {
                    continuation.resume(throwing: AccountDeletionError(message: "Googleトークンを取得できませんでした。"))
                    return
                }
                continuation.resume(returning: GoogleAuthProvider.credential(
                    withIDToken: idToken,
                    accessToken: googleUser.accessToken.tokenString
                ))
            }
        }
        // 別アカウントを選んだ場合はここで失敗し、何も削除されない
        _ = try await user.reauthenticate(with: credential)
    }

    /// 戻り値はAppleトークン失効用のauthorizationCode（取れなければnil）
    private func reauthenticateWithApple(user: User) async throws -> String? {
        let nonce = randomNonceString()
        let appleIDCredential = try await AppleReauthenticationPresenter.authorize(nonceHash: sha256(nonce))
        guard let identityToken = appleIDCredential.identityToken,
              let idTokenString = String(data: identityToken, encoding: .utf8) else {
            throw AccountDeletionError(message: "Appleトークンを取得できませんでした。")
        }
        let credential = OAuthProvider.appleCredential(
            withIDToken: idTokenString,
            rawNonce: nonce,
            fullName: appleIDCredential.fullName
        )
        _ = try await user.reauthenticate(with: credential)
        guard let authorizationCode = appleIDCredential.authorizationCode else { return nil }
        return String(data: authorizationCode, encoding: .utf8)
    }

    private func isAuthCancellation(_ error: Error) -> Bool {
        if let authError = error as? ASAuthorizationError, authError.code == .canceled {
            return true
        }
        // GoogleSignInのキャンセルは GIDSignInError.canceled（-5）
        let nsError = error as NSError
        return nsError.domain == "com.google.GIDSignIn" && nsError.code == -5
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
        if viewModel.isTutorialActive {
            viewModel.setStatusMessage("ガイド中はアルバムからガイド用画像を選んでください。")
            return
        }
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
        // ガイド中は、アルバムへ保存したガイド用画像が選ばれたか先に確認する。
        if viewModel.isTutorialActive {
            let assetIds = items.map { $0.itemIdentifier }
            let accepted = await MainActor.run {
                viewModel.validateTutorialPhotoSelection(assetIds: assetIds)
            }
            if !accepted {
                await MainActor.run {
                    selectedPhotoItems = []
                }
                return
            }
        }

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

// MARK: - Account Deletion Helpers

private struct AccountDeletionError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// アカウント削除の本人確認用に、Sign in with Appleのシートをプログラムから出す。
/// （ログイン用のSignInWithAppleButtonはボタン押下でしか出せないため）
private final class AppleReauthenticationPresenter: NSObject,
    ASAuthorizationControllerDelegate,
    ASAuthorizationControllerPresentationContextProviding {

    private var continuation: CheckedContinuation<ASAuthorizationAppleIDCredential, Error>?
    // シート表示中は自分を保持し、完了したら解放する
    private var selfRetain: AppleReauthenticationPresenter?

    @MainActor
    static func authorize(nonceHash: String) async throws -> ASAuthorizationAppleIDCredential {
        let presenter = AppleReauthenticationPresenter()
        return try await presenter.authorize(nonceHash: nonceHash)
    }

    @MainActor
    private func authorize(nonceHash: String) async throws -> ASAuthorizationAppleIDCredential {
        selfRetain = self
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            let request = ASAuthorizationAppleIDProvider().createRequest()
            request.requestedScopes = [.fullName, .email]
            request.nonce = nonceHash
            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = self
            controller.presentationContextProvider = self
            controller.performRequests()
        }
    }

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        defer { selfRetain = nil }
        if let credential = authorization.credential as? ASAuthorizationAppleIDCredential {
            continuation?.resume(returning: credential)
        } else {
            continuation?.resume(throwing: AccountDeletionError(message: "Appleトークンを取得できませんでした。"))
        }
        continuation = nil
    }

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithError error: Error
    ) {
        defer { selfRetain = nil }
        continuation?.resume(throwing: error)
        continuation = nil
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first(where: { $0.activationState == .foregroundActive })?
            .windows.first(where: { $0.isKeyWindow })
            ?? scenes.flatMap(\.windows).first
            ?? ASPresentationAnchor()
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

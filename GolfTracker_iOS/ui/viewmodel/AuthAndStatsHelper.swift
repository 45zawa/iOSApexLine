import Foundation
import FirebaseAuth
import FirebaseFirestore

@MainActor
final class AuthAndStatsHelper {
    private let firebaseAuth: Auth
    private let firestore: Firestore
    private let stateBridge: ViewModelStateBridge

    private let jsonEncoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        return encoder
    }()

    init(
        firebaseAuth: Auth = Auth.auth(),
        firestore: Firestore = Firestore.firestore(),
        stateBridge: ViewModelStateBridge
    ) {
        self.firebaseAuth = firebaseAuth
        self.firestore = firestore
        self.stateBridge = stateBridge
    }

    private func applyFirebaseUser(_ user: User?) {
        stateBridge.updateState { state in
            state.isSignedIn = (user != nil)
            state.authDisplayName = user?.displayName
            state.authEmail = user?.email
            state.authUid = user?.uid
        }
    }

    func refreshAuthUser() {
        applyFirebaseUser(firebaseAuth.currentUser)
    }

    func setAuthLoading(_ loading: Bool) {
        stateBridge.updateState { state in
            state.isAuthLoading = loading
            if loading {
                state.authErrorMessage = nil
            }
        }
    }

    func setAuthError(_ message: String?) {
        stateBridge.updateState { state in
            state.isAuthLoading = false
            state.authErrorMessage = message
        }
    }

    func syncRoundToFirestore(targetRound: Round? = nil) {
        if stateBridge.getState().isSyncingRound { return }

        guard let currentUser = firebaseAuth.currentUser else {
            applyFirebaseUser(nil)
            setStatusMessage("Googleログイン後にクラウド同期できます")
            return
        }
        let uid = currentUser.uid

        guard let roundToSync = targetRound ?? stateBridge.getState().round else {
            setStatusMessage("クラウド同期対象のラウンドデータがありません。")
            return
        }

        stateBridge.updateState { state in
            state.isSyncingRound = true
            state.statusMessage = "クラウドへ同期中..."
            state.isSignedIn = true
            state.authDisplayName = currentUser.displayName
            state.authEmail = currentUser.email
            state.authUid = currentUser.uid
        }

        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let jsonData = try self.jsonEncoder.encode(roundToSync)
                let serializedJson = String(data: jsonData, encoding: .utf8) ?? "{}"

                let userDocRef = self.firestore.collection("users").document(uid)
                let roundDocRef = userDocRef.collection("rounds").document(roundToSync.id)

                var userMeta: [String: Any] = [
                    "uid": uid,
                    "updatedAt": FieldValue.serverTimestamp()
                ]
                if let email = currentUser.email { userMeta["email"] = email }
                if let displayName = currentUser.displayName { userMeta["displayName"] = displayName }

                let roundPayload: [String: Any] = [
                    "roundId": roundToSync.id,
                    "date": roundToSync.date,
                    "courseName": roundToSync.courseName,
                    "weather": roundToSync.weather.rawValue,
                    "wind": roundToSync.wind.rawValue,
                    "holeCount": roundToSync.holes.count,
                    "roundJson": serializedJson,
                    "updatedAt": FieldValue.serverTimestamp()
                ]

                try await userDocRef.setData(userMeta, merge: true)
                try await roundDocRef.setData(roundPayload, merge: true)

                self.stateBridge.updateState { state in
                    state.isSyncingRound = false
                    state.statusMessage = "クラウド同期が完了しました（\(roundToSync.date) \(roundToSync.courseName)）"
                }
            } catch {
                let detail = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
                let message = detail.isEmpty ? "通信エラーが発生しました。" : detail
                self.stateBridge.updateState { state in
                    state.isSyncingRound = false
                    state.statusMessage = "クラウド同期に失敗しました: \(message)"
                }
            }
        }
    }

    private func setStatusMessage(_ message: String) {
        stateBridge.updateState { state in
            state.statusMessage = message
        }
    }
}

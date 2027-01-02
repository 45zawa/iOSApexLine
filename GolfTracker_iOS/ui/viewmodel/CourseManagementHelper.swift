import Foundation

@MainActor
final class CourseManagementHelper {
    private let storage: RoundStorage
    private let scorecardExtractor: GeminiScorecardExtractor?
    private let stateBridge: ViewModelStateBridge

    init(
        storage: RoundStorage,
        scorecardExtractor: GeminiScorecardExtractor?,
        stateBridge: ViewModelStateBridge
    ) {
        self.storage = storage
        self.scorecardExtractor = scorecardExtractor
        self.stateBridge = stateBridge
    }

    func setCourseSearchQuery(_ query: String) {
        stateBridge.updateState { state in
            state.courseSearchQuery = query
        }
    }

    func setCourseTeeFilter(_ tee: String) {
        stateBridge.updateState { state in
            state.selectedCourseTeeFilter = tee
        }
    }

    func saveOrUpdateCourse(_ course: GolfCourse) {
        let isTutorial = stateBridge.getState().tutorialStep != nil
        var normalized: GolfCourse
        if isTutorial {
            // ガイド中は編集内容によらず固定の練習用コースとして扱い、実データへ保存しない。
            normalized = TutorialData.course
        } else {
            let trimmed = course.name.trimmingCharacters(in: .whitespacesAndNewlines)
            normalized = course
            normalized.name = trimmed.isEmpty ? "名称未設定コース" : trimmed
            normalized.updatedAtEpochMillis = Int64(Date().timeIntervalSince1970 * 1000.0)
        }

        stateBridge.updateState { state in
            var current = state.savedCourses
            if let idx = current.firstIndex(where: { $0.id == normalized.id }) {
                current[idx] = normalized
            } else {
                current.insert(normalized, at: 0)
            }
            if !isTutorial {
                _ = try? storage.saveCourses(current)
            }
            state.savedCourses = current
            state.pendingScorecardCourse = nil
            state.pendingScorecardReviewMeta = nil
            state.statusMessage = "コース「\(normalized.name)」を保存しました（\(normalized.subCourses.count)サブコース / \(normalized.totalHolesCount)H）。"
        }
    }

    func deleteCourse(_ courseId: String) {
        stateBridge.updateState { state in
            let updated = state.savedCourses.filter { $0.id != courseId }
            let finalList = updated.isEmpty ? [GolfCourse.fromTomeiPreset()] : updated
            if state.tutorialStep == nil {
                _ = try? storage.saveCourses(finalList)
            }
            state.savedCourses = finalList
            state.statusMessage = "コースを削除しました。"
        }
    }

    func toggleCourseFavorite(_ courseId: String) {
        stateBridge.updateState { state in
            let updated = state.savedCourses.map { course -> GolfCourse in
                guard course.id == courseId else { return course }
                var copy = course
                copy.isFavorite = !course.isFavorite
                return copy
            }
            if state.tutorialStep == nil {
                _ = try? storage.saveCourses(updated)
            }
            state.savedCourses = updated
        }
    }

    func applyScorecardDraft(_ draft: ScorecardDraft) {
        saveOrUpdateCourse(draft.toGolfCourse())
    }

    func clearPendingScorecardReview() {
        stateBridge.updateState { state in
            state.pendingScorecardCourse = nil
            state.pendingScorecardReviewMeta = nil
        }
    }

    /// ガイド中の「ガイド用画像を使用」ボタン用。
    /// アルバム選択を経由せず、固定の練習用コースを読み取り結果として表示する。
    /// ガイドの写真取り込み手順以外では何もしない。
    func useTutorialScorecardImage() {
        let step = stateBridge.getState().tutorialStep
        if step != .coursePhotoAlbum && step != .coursePhotoPick {
            return
        }
        applyTutorialScorecardResult()
    }

    private func applyTutorialScorecardResult() {
        // ガイド中はGeminiを呼ばず、固定の練習用コースを読み取り結果として表示する。
        stateBridge.updateState { state in
            state.isExtractingScorecard = false
            state.pendingScorecardCourse = TutorialData.course
            state.pendingScorecardReviewMeta = ScorecardReviewMetadata()
            state.statusMessage = "ガイド用スコアカードを読み取りました。内容を確認して保存してください。"
        }
    }

    func extractCourseFromScorecardUris(_ imageUris: [String]) {
        if stateBridge.getState().isExtractingScorecard { return }

        let cleanUris = imageUris
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        if cleanUris.isEmpty {
            setStatusMessage("解析する画像を選択または撮影してください。")
            return
        }

        if stateBridge.getState().tutorialStep != nil {
            applyTutorialScorecardResult()
            return
        }

        guard let extractor = scorecardExtractor else {
            setStatusMessage("スコアカード解析器が初期化されていません。")
            return
        }

        stateBridge.updateState { state in
            state.isExtractingScorecard = true
            state.statusMessage = nil
        }

        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let draft = try await extractor.extractDraftFromImageUris(cleanUris)
                let reviewMeta = draft.toReviewMetadata(lowConfidenceThreshold: 0.8)
                let draftCourse = draft.toDraftGolfCoursePreservingNulls()

                let message: String
                if reviewMeta.hasAnyError() {
                    message = "スコアカードを読み取りました。赤枠の未読込項目を入力してください。"
                } else if reviewMeta.hasAnyWarning() {
                    message = "スコアカードを読み取りました。黄枠の低信頼度項目をご確認ください。"
                } else {
                    message = "スコアカードを読み取りました。内容を確認して保存してください。"
                }

                self.stateBridge.updateState { state in
                    state.isExtractingScorecard = false
                    state.pendingScorecardCourse = draftCourse
                    state.pendingScorecardReviewMeta = reviewMeta
                    state.statusMessage = message
                }
            } catch {
                let localized = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
                let detail = localized.isEmpty ? "解析に失敗しました。" : localized
                self.stateBridge.updateState { state in
                    state.isExtractingScorecard = false
                    state.statusMessage = "スコアカード解析エラー: \(detail)"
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

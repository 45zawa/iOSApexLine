import Foundation
import UIKit
import ImageIO
import FirebaseAILogic

// MARK: - Errors

enum GeminiScorecardExtractorError: LocalizedError, Equatable, Sendable {
    case noImagesSelected
    case failedToLoadImages
    case emptyResponse
    case invalidJsonResponse

    var errorDescription: String? {
        switch self {
        case .noImagesSelected:
            return "解析対象のスコアカード画像が選択されていません。"
        case .failedToLoadImages:
            return "選択された画像を読み込めませんでした。別の画像をお試しください。"
        case .emptyResponse:
            return "Geminiから空の応答が返されました。"
        case .invalidJsonResponse:
            return "GeminiからのJSON応答の解析に失敗しました。"
        }
    }
}

// MARK: - Internal Response Payloads

private struct GeminiScorecardResponse: Decodable {
    let courseName: String?
    let subCourses: [GeminiSubCoursePayload]
    let detectedTees: [String]

    enum CodingKeys: String, CodingKey {
        case courseName
        case subCourses
        case detectedTees
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.courseName = try container.decodeIfPresent(String.self, forKey: .courseName)
        self.subCourses = try container.decodeIfPresent([GeminiSubCoursePayload].self, forKey: .subCourses) ?? []
        self.detectedTees = try container.decodeIfPresent([String].self, forKey: .detectedTees) ?? []
    }
}

private struct GeminiSubCoursePayload: Decodable {
    let subCourseName: String?
    let tees: [String]
    let holes: [GeminiHolePayload]

    enum CodingKeys: String, CodingKey {
        case subCourseName
        case tees
        case holes
    }

    init(subCourseName: String? = nil, tees: [String] = [], holes: [GeminiHolePayload] = []) {
        self.subCourseName = subCourseName
        self.tees = tees
        self.holes = holes
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.subCourseName = try container.decodeIfPresent(String.self, forKey: .subCourseName)
        self.tees = try container.decodeIfPresent([String].self, forKey: .tees) ?? []
        self.holes = try container.decodeIfPresent([GeminiHolePayload].self, forKey: .holes) ?? []
    }
}

private struct GeminiHolePayload: Decodable {
    let holeNumber: Int?
    let par: Int?
    let yardagesByTee: [String: Int?]
    let confidence: Float?

    enum CodingKeys: String, CodingKey {
        case holeNumber
        case par
        case yardagesByTee
        case confidence
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.holeNumber = try container.decodeIfPresent(Int.self, forKey: .holeNumber)
        self.par = try container.decodeIfPresent(Int.self, forKey: .par)
        self.yardagesByTee = try container.decodeIfPresent([String: Int?].self, forKey: .yardagesByTee) ?? [:]
        self.confidence = try container.decodeIfPresent(Float.self, forKey: .confidence)
    }
}

// MARK: - GeminiScorecardExtractor

final class GeminiScorecardExtractor: Sendable {
    private let modelName: String
    private let maxDimensionPx: CGFloat
    private let jpegQuality: CGFloat

    init(
        modelName: String = "gemini-3.5-flash-lite",
        maxDimensionPx: Int = 1600,
        jpegQuality: Int = 82
    ) {
        self.modelName = modelName
        self.maxDimensionPx = CGFloat(maxDimensionPx)
        self.jpegQuality = CGFloat(jpegQuality) / 100.0
    }

    func extractDraftFromImageUris(_ imageUris: [String]) async throws -> ScorecardDraft {
        let validUriStrings = imageUris
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard !validUriStrings.isEmpty else {
            throw GeminiScorecardExtractorError.noImagesSelected
        }

        let maxDimension = self.maxDimensionPx
        let quality = self.jpegQuality

        let preparedImages: [UIImage] = await Task.detached(priority: .userInitiated) {
            validUriStrings.compactMap { uriStr in
                Self.loadAndCompressImage(
                    from: uriStr,
                    maxDimensionPx: maxDimension,
                    jpegQuality: quality
                )
            }
        }.value

        guard !preparedImages.isEmpty else {
            throw GeminiScorecardExtractorError.failedToLoadImages
        }

        let config = GenerationConfig(
            responseMIMEType: "application/json"
        )

        let generativeModel = FirebaseAI.firebaseAI(backend: .googleAI())
            .generativeModel(
                modelName: modelName,
                generationConfig: config
            )

        let promptText = buildExtractionPrompt(imageCount: preparedImages.count)

        var parts: [any PartsRepresentable] = preparedImages
        parts.append(promptText)

        let response = try await generativeModel.generateContent(parts)

        let rawText = response.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !rawText.isEmpty else {
            throw GeminiScorecardExtractorError.emptyResponse
        }

        let cleanedJson = stripMarkdownCodeFence(rawText)
        guard let jsonData = cleanedJson.data(using: .utf8) else {
            throw GeminiScorecardExtractorError.invalidJsonResponse
        }

        let parsed: GeminiScorecardResponse
        do {
            parsed = try JSONDecoder().decode(GeminiScorecardResponse.self, from: jsonData)
        } catch {
            throw GeminiScorecardExtractorError.invalidJsonResponse
        }

        return mergeParsedScorecard(
            parsed: parsed,
            rawImageUris: validUriStrings
        )
    }



    // MARK: - Prompt

    private func buildExtractionPrompt(imageCount: Int) -> String {
        """
        あなたはゴルフコースの印刷スコアカード画像を解析する高精度OCR・構造化抽出エンジンです。
        提示された\(imageCount)枚の画像（表面・裏面、または複数サブコース・複数ホール画像）から、印刷されたコース情報のみを抽出し、指定されたJSONフォーマットのみで出力してください。

        【絶対厳守ルール】
        1. 抽出対象：
           - 印刷されたゴルフコース名（例: 「東名カントリークラブ」「〇〇ゴルフ倶楽部」など）。
           - 印刷されたサブコース名（例: 「OUT」「IN」「東」「中」「西」「裾野」「桃園」「愛鷹」など）。1枚の画像に複数のサブコースがある場合は、それぞれ別々の `subCourses` 要素として分けて抽出してください。複数画像で同一サブコースが分割されている場合も、ホール番号順に整理して出力してください。
           - 印刷されたティー区分名と、各ホール（通常1〜9番など）の `par` と各ティーの距離（ヤード、整数 `Int`）。
        2. ティー名の正規化：
           - ティー名にコースレーティング・スロープ（例: `72.2/135`、`CR 71.8 / SR 128` 等）が併記されている場合は、必ずティー名のみを抽出し、レーティング・スロープ数値は除外してください（例: `Back (72.2/135)` -> `Back`、`レギュラー 71.0/125` -> `レギュラー`）。
        3. 手書きデータの完全無視：
           - プレイヤーが手書きで記入したスコア数値、パット数、○×△□、線、メモなどの書き込みはすべて無視してください。印刷されたコース仕様（Par・距離・コース名・サブコース名・ティー名）のみを抽出してください。
        4. 不明・判別不能値の `null` 厳守：
           - かすれ、光反射、ピンボケ、切れ、指や物の遮蔽などにより文字・数値が判別できない場合は、絶対に推測や補完（例: `4` や `350` などの仮置き）をせず、必ず `null` にしてください。
        5. 読み取り自信度（`confidence`）：
           - 各ホール（`holes` の各要素）について、そのホールの `par` および各ティー距離の読み取り確実性を `0.0` 〜 `1.0` の小数で出力してください（鮮明で確実なら `0.9`〜`1.0`、やや不明瞭なら `0.5`〜`0.79`、判別不能部分がある場合は `0.0`〜`0.49`）。

        【出力JSONスキーマ】
        {
          "courseName": "文字列またはnull",
          "detectedTees": ["ティー名1", "ティー名2"],
          "subCourses": [
            {
              "subCourseName": "サブコース名",
              "tees": ["ティー名1", "ティー名2"],
              "holes": [
                {
                  "holeNumber": 1,
                  "par": 4,
                  "yardagesByTee": {
                    "ティー名1": 380,
                    "ティー名2": null
                  },
                  "confidence": 0.95
                }
              ]
            }
          ]
        }

        JSON以外の説明文や余計なテキストは一切含めないでください。
        """
    }

    // MARK: - Image Preprocessing (EXIF + Resize + JPEG Compress)

    nonisolated private static func loadAndCompressImage(
        from uriString: String,
        maxDimensionPx: CGFloat,
        jpegQuality: CGFloat
    ) -> UIImage? {
        // 既存の読み込み・圧縮処理
        let url: URL
        if let parsedUrl = URL(string: uriString), parsedUrl.scheme != nil {
            url = parsedUrl
        } else {
            url = URL(fileURLWithPath: uriString)
        }

        guard let rawData = try? Data(contentsOf: url),
              let source = CGImageSourceCreateWithData(rawData as CFData, nil) else {
            return nil
        }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxDimensionPx
        ]

        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }

        let normalizedImage = UIImage(cgImage: cgImage, scale: 1.0, orientation: .up)
        guard let compressedData = normalizedImage.jpegData(compressionQuality: jpegQuality),
              let finalImage = UIImage(data: compressedData) else {
            return normalizedImage
        }
        return finalImage
    }

    // MARK: - JSON Cleaning & Tee Normalization

    private func stripMarkdownCodeFence(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let firstNewLine = text.firstIndex(of: "\n") {
                text = String(text[text.index(after: firstNewLine)...])
            }
            if text.hasSuffix("```") {
                text = String(text.dropLast(3)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return text
    }

    private func sanitizeTeeName(_ rawTee: String) -> String {
        let withoutRatingSlash = rawTee.components(separatedBy: "/").first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let withoutParenRating = withoutRatingSlash
            .replacingOccurrences(of: #"\s*\([^)]*\)"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let withoutTrailingRating = withoutParenRating
            .replacingOccurrences(
                of: #"\s+(?:CR|SR|RATING|SLOPE)\b.*$"#,
                with: "",
                options: [.regularExpression, .caseInsensitive]
            )
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return withoutTrailingRating.isEmpty
            ? rawTee.trimmingCharacters(in: .whitespacesAndNewlines)
            : withoutTrailingRating
    }

    // MARK: - Merge & Normalize Draft

    private func mergeParsedScorecard(
        parsed: GeminiScorecardResponse,
        rawImageUris: [String]
    ) -> ScorecardDraft {
        var mergedSubCourses: [(name: String, holes: [ScorecardDraftHole])] = []
        var subCourseIndexByName: [String: Int] = [:]

        var orderedTeeNames: [String] = []
        var seenTeeNames = Set<String>()

        func addTeeIfNeeded(_ raw: String) {
            let cleaned = sanitizeTeeName(raw)
            if !cleaned.isEmpty && !seenTeeNames.contains(cleaned) {
                seenTeeNames.insert(cleaned)
                orderedTeeNames.append(cleaned)
            }
        }

        parsed.detectedTees.forEach(addTeeIfNeeded)

        let rawSubs = parsed.subCourses.isEmpty
            ? [GeminiSubCoursePayload(subCourseName: "メイン", holes: [])]
            : parsed.subCourses

        for (subIdx, subPayload) in rawSubs.enumerated() {
            let trimmedSub = subPayload.subCourseName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let subName = trimmedSub.isEmpty ? "コース\(subIdx + 1)" : trimmedSub

            subPayload.tees.forEach(addTeeIfNeeded)

            let targetSubIdx: Int
            if let existing = subCourseIndexByName[subName] {
                targetSubIdx = existing
            } else {
                targetSubIdx = mergedSubCourses.count
                subCourseIndexByName[subName] = targetSubIdx
                mergedSubCourses.append((name: subName, holes: []))
            }

            for (hIdx, holePayload) in subPayload.holes.enumerated() {
                let holeNumber = (holePayload.holeNumber ?? 0) > 0 ? holePayload.holeNumber! : (hIdx + 1)
                let sanitizedPar = holePayload.par.flatMap { (3...6).contains($0) ? $0 : nil }
                let rawConf = holePayload.confidence ?? 0.5
                let sanitizedConfidence = min(max(rawConf, 0.0), 1.0)

                var cleanedYardages: [String: Int?] = [:]
                for (rawTeeKey, rawYdVal) in holePayload.yardagesByTee {
                    let teeName = sanitizeTeeName(rawTeeKey)
                    if !teeName.isEmpty {
                        addTeeIfNeeded(teeName)
                        let validYd = (rawYdVal ?? nil).flatMap { (30...999).contains($0) ? $0 : nil }
                        cleanedYardages[teeName] = validYd
                    }
                }

                if let existingHoleIdx = mergedSubCourses[targetSubIdx].holes.firstIndex(where: { $0.holeNumber == holeNumber }) {
                    var existing = mergedSubCourses[targetSubIdx].holes[existingHoleIdx]
                    var combinedYardages = existing.yardagesByTee
                    for (k, v) in cleanedYardages {
                        if v != nil || (combinedYardages[k] ?? nil) == nil {
                            combinedYardages[k] = v
                        }
                    }
                    existing.par = sanitizedPar ?? existing.par
                    existing.yardagesByTee = combinedYardages
                    existing.confidence = min(existing.confidence, sanitizedConfidence)
                    mergedSubCourses[targetSubIdx].holes[existingHoleIdx] = existing
                } else {
                    mergedSubCourses[targetSubIdx].holes.append(
                        ScorecardDraftHole(
                            holeNumber: holeNumber,
                            par: sanitizedPar,
                            yardagesByTee: cleanedYardages,
                            confidence: sanitizedConfidence
                        )
                    )
                }
            }
        }

        let finalTees = orderedTeeNames.isEmpty ? ["レギュラー"] : orderedTeeNames

        let finalSubCourseDrafts: [ScorecardSubCourseDraft] = mergedSubCourses.map { entry in
            let sortedHoles = entry.holes
                .sorted { $0.holeNumber < $1.holeNumber }
                .map { h -> ScorecardDraftHole in
                    var normalizedMap: [String: Int?] = [:]
                    for tee in finalTees {
                        normalizedMap[tee] = h.yardagesByTee[tee] ?? nil
                    }
                    var copy = h
                    copy.yardagesByTee = normalizedMap
                    return copy
                }
            return ScorecardSubCourseDraft(
                subCourseName: entry.name,
                holes: sortedHoles
            )
        }

        let primarySub = finalSubCourseDrafts.first

        return ScorecardDraft(
            courseName: parsed.courseName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            subCourseName: primarySub?.subCourseName ?? "",
            detectedTees: finalTees,
            holes: primarySub?.holes ?? [],
            subCourses: finalSubCourseDrafts,
            rawImageUri: rawImageUris.first,
            rawImageUris: rawImageUris
        )
    }
}

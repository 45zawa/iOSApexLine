import Foundation

// MARK: - TeeYardage

struct TeeYardage: Codable, Equatable, Hashable, Sendable {
    var teeName: String
    var yardage: Int

    init(teeName: String, yardage: Int) {
        self.teeName = teeName
        self.yardage = yardage
    }
}

// MARK: - HoleTemplate

struct HoleTemplate: Codable, Equatable, Hashable, Sendable {
    var holeNumberInSubCourse: Int
    var par: Int = 4
    var teeYardages: [TeeYardage] = [
        TeeYardage(teeName: "レギュラー", yardage: 380)
    ]

    init(
        holeNumberInSubCourse: Int,
        par: Int = 4,
        teeYardages: [TeeYardage] = [TeeYardage(teeName: "レギュラー", yardage: 380)]
    ) {
        self.holeNumberInSubCourse = holeNumberInSubCourse
        self.par = par
        self.teeYardages = teeYardages
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.holeNumberInSubCourse = try container.decode(Int.self, forKey: .holeNumberInSubCourse)
        self.par = try container.decodeIfPresent(Int.self, forKey: .par) ?? 4
        self.teeYardages = try container.decodeIfPresent([TeeYardage].self, forKey: .teeYardages)
            ?? [TeeYardage(teeName: "レギュラー", yardage: 380)]
    }

    func yardageForTee(_ teeName: String) -> Int {
        return teeYardages.first(where: { $0.teeName == teeName })?.yardage
            ?? teeYardages.first?.yardage
            ?? 350
    }
}

// MARK: - SubCourse

struct SubCourse: Codable, Identifiable, Equatable, Hashable, Sendable {
    var id: String = UUID().uuidString
    var name: String
    var holes: [HoleTemplate] = SubCourse.defaultNineHoles()

    init(
        id: String = UUID().uuidString,
        name: String,
        holes: [HoleTemplate] = SubCourse.defaultNineHoles()
    ) {
        self.id = id
        self.name = name
        self.holes = holes
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        self.name = try container.decode(String.self, forKey: .name)
        self.holes = try container.decodeIfPresent([HoleTemplate].self, forKey: .holes)
            ?? SubCourse.defaultNineHoles()
    }

    static func defaultNineHoles(defaultPar: Int = 4, defaultYardage: Int = 370) -> [HoleTemplate] {
        return (1...9).map { num in
            HoleTemplate(
                holeNumberInSubCourse: num,
                par: defaultPar,
                teeYardages: [
                    TeeYardage(teeName: "レギュラー", yardage: defaultYardage),
                    TeeYardage(teeName: "バック", yardage: defaultYardage + 25),
                    TeeYardage(teeName: "フロント", yardage: max(defaultYardage - 30, 100))
                ]
            )
        }
    }
}

// MARK: - GolfCourse

struct GolfCourse: Codable, Identifiable, Equatable, Hashable, Sendable {
    var id: String = UUID().uuidString
    var name: String
    var teeNames: [String] = ["レギュラー"]
    var subCourses: [SubCourse] = []
    var sourceType: String = "MANUAL"
    var isFavorite: Bool = false
    var updatedAtEpochMillis: Int64 = Int64(Date().timeIntervalSince1970 * 1000.0)

    init(
        id: String = UUID().uuidString,
        name: String,
        teeNames: [String] = ["レギュラー"],
        subCourses: [SubCourse] = [],
        sourceType: String = "MANUAL",
        isFavorite: Bool = false,
        updatedAtEpochMillis: Int64 = Int64(Date().timeIntervalSince1970 * 1000.0)
    ) {
        self.id = id
        self.name = name
        self.teeNames = teeNames
        self.subCourses = subCourses
        self.sourceType = sourceType
        self.isFavorite = isFavorite
        self.updatedAtEpochMillis = updatedAtEpochMillis
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        self.name = try container.decode(String.self, forKey: .name)
        self.teeNames = try container.decodeIfPresent([String].self, forKey: .teeNames) ?? ["レギュラー"]
        self.subCourses = try container.decodeIfPresent([SubCourse].self, forKey: .subCourses) ?? []
        self.sourceType = try container.decodeIfPresent(String.self, forKey: .sourceType) ?? "MANUAL"
        self.isFavorite = try container.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
        self.updatedAtEpochMillis = try container.decodeIfPresent(Int64.self, forKey: .updatedAtEpochMillis)
            ?? Int64(Date().timeIntervalSince1970 * 1000.0)
    }

    var totalHolesCount: Int {
        subCourses.reduce(0) { $0 + $1.holes.count }
    }

    func buildRoundHoles(
        frontSubCourseId: String,
        backSubCourseId: String,
        selectedTee: String,
        defaultClubForTee: (_ par: Int, _ yardage: Int) -> String = { par, _ in
            par == 3 ? "7I" : "1W"
        }
    ) -> [Hole] {
        let front = subCourses.first(where: { $0.id == frontSubCourseId }) ?? subCourses.first
        let isNineHoleOnly = backSubCourseId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || backSubCourseId == "NONE"
            || subCourses.count <= 1
        let back: SubCourse?
        if isNineHoleOnly {
            back = nil
        } else {
            back = subCourses.first(where: { $0.id == backSubCourseId })
                ?? (subCourses.count > 1 ? subCourses[1] : nil)
                ?? front
        }

        var combined: [(String, HoleTemplate)] = []
        if let front {
            for (idx, tmpl) in front.holes.enumerated() {
                let subHoleNum = tmpl.holeNumberInSubCourse > 0 ? tmpl.holeNumberInSubCourse : idx + 1
                var copy = tmpl
                copy.holeNumberInSubCourse = subHoleNum
                combined.append((front.name, copy))
            }
        }
        if let back {
            for (idx, tmpl) in back.holes.enumerated() {
                let subHoleNum = tmpl.holeNumberInSubCourse > 0 ? tmpl.holeNumberInSubCourse : idx + 1
                var copy = tmpl
                copy.holeNumberInSubCourse = subHoleNum
                combined.append((back.name, copy))
            }
        }

        return combined.enumerated().map { (index, item) in
            let (subName, tmpl) = item
            let yd = tmpl.yardageForTee(selectedTee)
            let clubLabel = defaultClubForTee(tmpl.par, yd)
            return Hole(
                holeNumber: index + 1,
                subCourseName: subName,
                par: tmpl.par,
                totalDistance: yd,
                shots: [
                    Shot(
                        clubName: clubLabel,
                        remainingDistanceYards: yd,
                        surface: .TEE
                    )
                ],
                subCourseHoleNumber: tmpl.holeNumberInSubCourse
            )
        }
    }

    static func fromTomeiPreset() -> GolfCourse {
        func specToSubCourse(name: String, specs: [HoleSpec]) -> SubCourse {
            SubCourse(
                id: "tomei_\(name)",
                name: name,
                holes: specs.enumerated().map { (idx, spec) in
                    HoleTemplate(
                        holeNumberInSubCourse: idx + 1,
                        par: spec.par,
                        teeYardages: [
                            TeeYardage(teeName: "レギュラー", yardage: spec.yardage),
                            TeeYardage(teeName: "バック", yardage: spec.yardage + 25),
                            TeeYardage(teeName: "フロント", yardage: max(spec.yardage - 30, 100))
                        ]
                    )
                }
            )
        }

        return GolfCourse(
            id: "preset_tomei_cc",
            name: "東名カントリークラブ",
            teeNames: ["レギュラー", "バック", "フロント"],
            subCourses: [
                specToSubCourse(name: "裾野", specs: CourseMaster.SUSONO),
                specToSubCourse(name: "桃園", specs: CourseMaster.MOMOZONO),
                specToSubCourse(name: "愛鷹", specs: CourseMaster.ASHITAKA)
            ],
            sourceType: "PRESET",
            isFavorite: true
        )
    }
}

// MARK: - Scorecard Draft & Review Models

struct ScorecardDraftHole: Codable, Equatable, Hashable, Sendable {
    var holeNumber: Int
    var par: Int?
    var yardagesByTee: [String: Int?] = [:]
    var confidence: Float = 0.0

    init(
        holeNumber: Int,
        par: Int?,
        yardagesByTee: [String: Int?] = [:],
        confidence: Float = 0.0
    ) {
        self.holeNumber = holeNumber
        self.par = par
        self.yardagesByTee = yardagesByTee
        self.confidence = confidence
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.holeNumber = try container.decode(Int.self, forKey: .holeNumber)
        self.par = try container.decodeIfPresent(Int.self, forKey: .par)
        self.yardagesByTee = try container.decodeIfPresent([String: Int?].self, forKey: .yardagesByTee) ?? [:]
        self.confidence = try container.decodeIfPresent(Float.self, forKey: .confidence) ?? 0.0
    }
}

struct ScorecardSubCourseDraft: Codable, Equatable, Hashable, Sendable {
    var subCourseName: String
    var holes: [ScorecardDraftHole] = []

    init(subCourseName: String, holes: [ScorecardDraftHole] = []) {
        self.subCourseName = subCourseName
        self.holes = holes
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.subCourseName = try container.decode(String.self, forKey: .subCourseName)
        self.holes = try container.decodeIfPresent([ScorecardDraftHole].self, forKey: .holes) ?? []
    }
}

struct ScorecardDraft: Codable, Equatable, Hashable, Sendable {
    var courseName: String = ""
    var subCourseName: String = ""
    var detectedTees: [String] = []
    var holes: [ScorecardDraftHole] = []
    var subCourses: [ScorecardSubCourseDraft] = []
    var rawImageUri: String? = nil
    var rawImageUris: [String] = []

    init(
        courseName: String = "",
        subCourseName: String = "",
        detectedTees: [String] = [],
        holes: [ScorecardDraftHole] = [],
        subCourses: [ScorecardSubCourseDraft] = [],
        rawImageUri: String? = nil,
        rawImageUris: [String] = []
    ) {
        self.courseName = courseName
        self.subCourseName = subCourseName
        self.detectedTees = detectedTees
        self.holes = holes
        self.subCourses = subCourses
        self.rawImageUri = rawImageUri
        self.rawImageUris = rawImageUris
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.courseName = try container.decodeIfPresent(String.self, forKey: .courseName) ?? ""
        self.subCourseName = try container.decodeIfPresent(String.self, forKey: .subCourseName) ?? ""
        self.detectedTees = try container.decodeIfPresent([String].self, forKey: .detectedTees) ?? []
        self.holes = try container.decodeIfPresent([ScorecardDraftHole].self, forKey: .holes) ?? []
        self.subCourses = try container.decodeIfPresent([ScorecardSubCourseDraft].self, forKey: .subCourses) ?? []
        self.rawImageUri = try container.decodeIfPresent(String.self, forKey: .rawImageUri)
        self.rawImageUris = try container.decodeIfPresent([String].self, forKey: .rawImageUris) ?? []
    }

    func effectiveSubCourses() -> [ScorecardSubCourseDraft] {
        if !subCourses.isEmpty {
            return subCourses
        }
        let fallbackName = subCourseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "メイン" : subCourseName
        return [ScorecardSubCourseDraft(subCourseName: fallbackName, holes: holes)]
    }

    func effectiveImageUris() -> [String] {
        if !rawImageUris.isEmpty {
            return rawImageUris
        }
        if let rawImageUri {
            return [rawImageUri]
        }
        return []
    }

    private func resolveTees(from resolvedSubs: [ScorecardSubCourseDraft]) -> [String] {
        if !detectedTees.isEmpty {
            return detectedTees
        }
        var seen = Set<String>()
        var ordered: [String] = []
        for sub in resolvedSubs {
            for hole in sub.holes {
                for key in hole.yardagesByTee.keys {
                    if !seen.contains(key) {
                        seen.insert(key)
                        ordered.append(key)
                    }
                }
            }
        }
        return ordered.isEmpty ? ["レギュラー"] : ordered
    }

    func toReviewMetadata(lowConfidenceThreshold: Float = 0.8) -> ScorecardReviewMetadata {
        var missingParKeys = Set<String>()
        var missingYardageKeys = Set<String>()
        var lowConfidenceParKeys = Set<String>()
        var lowConfidenceYardageKeys = Set<String>()

        let resolvedSubs = effectiveSubCourses()
        let tees = resolveTees(from: resolvedSubs)

        for (subIdx, sub) in resolvedSubs.enumerated() {
            let sortedHoles = sub.holes.sorted { $0.holeNumber < $1.holeNumber }
            for (holeIdx, hole) in sortedHoles.enumerated() {
                let isLowConfidence = hole.confidence < lowConfidenceThreshold
                if hole.par == nil {
                    missingParKeys.insert(ScorecardReviewMetadata.parKey(subCourseIndex: subIdx, holeIndex: holeIdx))
                } else if isLowConfidence {
                    lowConfidenceParKeys.insert(ScorecardReviewMetadata.parKey(subCourseIndex: subIdx, holeIndex: holeIdx))
                }

                for teeName in tees {
                    let yd = hole.yardagesByTee[teeName] ?? nil
                    if yd == nil {
                        missingYardageKeys.insert(ScorecardReviewMetadata.yardageKey(subCourseIndex: subIdx, holeIndex: holeIdx, teeName: teeName))
                    } else if isLowConfidence {
                        lowConfidenceYardageKeys.insert(ScorecardReviewMetadata.yardageKey(subCourseIndex: subIdx, holeIndex: holeIdx, teeName: teeName))
                    }
                }
            }
        }

        return ScorecardReviewMetadata(
            missingParKeys: missingParKeys,
            missingYardageKeys: missingYardageKeys,
            lowConfidenceParKeys: lowConfidenceParKeys,
            lowConfidenceYardageKeys: lowConfidenceYardageKeys
        )
    }

    /// 編集画面での未読込（nil）セルを仮値で勝手に埋めず -1 として保持する中間コースモデルを生成する。
    /// 画面側で未読込を空欄・赤エラーとして扱い、確定時に有効値へ変換する。
    func toDraftGolfCoursePreservingNulls() -> GolfCourse {
        let resolvedSubs = effectiveSubCourses()
        let tees = resolveTees(from: resolvedSubs)

        let builtSubs = resolvedSubs.enumerated().map { (idx, subDraft) -> SubCourse in
            let sortedHoles = subDraft.holes.sorted { $0.holeNumber < $1.holeNumber }
            let holeTemplates = sortedHoles.enumerated().map { (hIdx, draftHole) -> HoleTemplate in
                let teeList = tees.map { tee in
                    TeeYardage(
                        teeName: tee,
                        yardage: (draftHole.yardagesByTee[tee] ?? nil) ?? -1
                    )
                }
                return HoleTemplate(
                    holeNumberInSubCourse: draftHole.holeNumber > 0 ? draftHole.holeNumber : (hIdx + 1),
                    par: draftHole.par ?? -1,
                    teeYardages: teeList
                )
            }
            let name = subDraft.subCourseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "コース\(idx + 1)"
                : subDraft.subCourseName
            return SubCourse(name: name, holes: holeTemplates)
        }

        return GolfCourse(
            name: courseName.trimmingCharacters(in: .whitespacesAndNewlines),
            teeNames: tees,
            subCourses: builtSubs,
            sourceType: "SCORECARD_PHOTO"
        )
    }

    func toGolfCourse() -> GolfCourse {
        let resolvedSubs = effectiveSubCourses()
        let tees = resolveTees(from: resolvedSubs)

        let builtSubs = resolvedSubs.enumerated().map { (idx, subDraft) -> SubCourse in
            let sortedHoles = subDraft.holes.sorted { $0.holeNumber < $1.holeNumber }
            let holeTemplates = sortedHoles.enumerated().map { (index, draftHole) -> HoleTemplate in
                let teeList = tees.map { tee in
                    TeeYardage(
                        teeName: tee,
                        yardage: (draftHole.yardagesByTee[tee] ?? nil) ?? 350
                    )
                }
                return HoleTemplate(
                    holeNumberInSubCourse: index + 1,
                    par: draftHole.par ?? 4,
                    teeYardages: teeList
                )
            }
            let fallbackName: String
            if idx == 0 && !subCourseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                fallbackName = subCourseName
            } else {
                fallbackName = "コース\(idx + 1)"
            }
            let name = subDraft.subCourseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? fallbackName
                : subDraft.subCourseName
            return SubCourse(
                name: name,
                holes: holeTemplates.isEmpty ? SubCourse.defaultNineHoles() : holeTemplates
            )
        }

        let resolvedCourseName = courseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "新規コース"
            : courseName
        let finalSubs = builtSubs.isEmpty
            ? [SubCourse(
                name: subCourseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "メイン" : subCourseName,
                holes: SubCourse.defaultNineHoles()
            )]
            : builtSubs

        return GolfCourse(
            name: resolvedCourseName,
            teeNames: tees,
            subCourses: finalSubs,
            sourceType: "SCORECARD_PHOTO"
        )
    }
}

struct ScorecardReviewMetadata: Equatable, Hashable, Sendable {
    var missingParKeys: Set<String> = []
    var missingYardageKeys: Set<String> = []
    var lowConfidenceParKeys: Set<String> = []
    var lowConfidenceYardageKeys: Set<String> = []

    init(
        missingParKeys: Set<String> = [],
        missingYardageKeys: Set<String> = [],
        lowConfidenceParKeys: Set<String> = [],
        lowConfidenceYardageKeys: Set<String> = []
    ) {
        self.missingParKeys = missingParKeys
        self.missingYardageKeys = missingYardageKeys
        self.lowConfidenceParKeys = lowConfidenceParKeys
        self.lowConfidenceYardageKeys = lowConfidenceYardageKeys
    }

    func hasAnyError() -> Bool {
        !missingParKeys.isEmpty || !missingYardageKeys.isEmpty
    }

    func hasAnyWarning() -> Bool {
        !lowConfidenceParKeys.isEmpty || !lowConfidenceYardageKeys.isEmpty
    }

    static func parKey(subCourseIndex: Int, holeIndex: Int) -> String {
        "par:\(subCourseIndex):\(holeIndex)"
    }

    static func yardageKey(subCourseIndex: Int, holeIndex: Int, teeName: String) -> String {
        "yd:\(subCourseIndex):\(holeIndex):\(teeName)"
    }
}

// MARK: - ScorecardPhotoExtractor

protocol ScorecardPhotoExtractor: Sendable {
    func extractDraftFromImageUri(_ imageUri: String) async throws -> ScorecardDraft
}

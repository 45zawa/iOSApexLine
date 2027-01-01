import Foundation

// MARK: - Enums

enum LieSurface: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    case TEE
    case FAIRWAY
    case ROUGH
    case SAND
    case GREEN

    var label: String {
        switch self {
        case .TEE: return "ティ"
        case .FAIRWAY: return "FW"
        case .ROUGH: return "ラフ"
        case .SAND: return "砂"
        case .GREEN: return "グリーン"
        }
    }
}

enum PenaltyType: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    case NONE
    case OB
    case OB_PLAY4
    case WATER

    var label: String {
        switch self {
        case .NONE: return "なし"
        case .OB: return "OB (打ち直し)"
        case .OB_PLAY4: return "OB (4打目から)"
        case .WATER: return "池・ペナルティ"
        }
    }

    var strokes: Int {
        switch self {
        case .NONE: return 0
        case .OB: return 1
        case .OB_PLAY4: return 2
        case .WATER: return 1
        }
    }
}

enum TroubleType: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    case WOODS
    case STYMIE
    case STEEP_SLOPE
    case BUNKER_LIP
    case OTHER

    var label: String {
        switch self {
        case .WOODS: return "林"
        case .STYMIE: return "スタイミー"
        case .STEEP_SLOPE: return "急傾斜"
        case .BUNKER_LIP: return "バンカー顎"
        case .OTHER: return "その他"
        }
    }
}

enum Slope: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    case TOE_UP
    case TOE_DOWN
    case LEFT_UP
    case LEFT_DOWN

    var label: String {
        switch self {
        case .TOE_UP: return "つま先上がり"
        case .TOE_DOWN: return "つま先下がり"
        case .LEFT_UP: return "左足上がり"
        case .LEFT_DOWN: return "左足下がり"
        }
    }
}

enum PuttLine: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    case UPHILL
    case DOWNHILL
    case SLICE
    case HOOK

    var label: String {
        switch self {
        case .UPHILL: return "上り"
        case .DOWNHILL: return "下り"
        case .SLICE: return "スライス"
        case .HOOK: return "フック"
        }
    }
}

enum ClubSelectionMode: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    case DROPDOWN
    case STEP_BUTTON

    var label: String {
        switch self {
        case .DROPDOWN: return "ドロップダウン"
        case .STEP_BUTTON: return "＋/－ボタン"
        }
    }
}

enum KmlIconPattern: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    case PATTERN_A
    case PATTERN_B
    case PATTERN_C

    var label: String {
        switch self {
        case .PATTERN_A: return "A: ライ色＋状況形"
        case .PATTERN_B: return "B: 傾斜・ライン矢印"
        case .PATTERN_C: return "C: 打数番号ピン＋ライ色"
        }
    }

    var description: String {
        switch self {
        case .PATTERN_A: return "ライに応じた色とショット状況のアイコンで出力します"
        case .PATTERN_B: return "傾斜やパットラインの向きが分かるピンで出力します"
        case .PATTERN_C: return "打数番号付きのピンにライ色を反映して出力します"
        }
    }
}

enum WeatherCondition: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    case SUNNY
    case CLOUDY
    case RAINY

    var label: String {
        switch self {
        case .SUNNY: return "晴"
        case .CLOUDY: return "曇"
        case .RAINY: return "雨"
        }
    }
}

enum WindStrength: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    case STRONG
    case MODERATE
    case LIGHT

    var label: String {
        switch self {
        case .STRONG: return "強"
        case .MODERATE: return "中"
        case .LIGHT: return "微"
        }
    }
}

// MARK: - ClubSetting & UserSettings

struct ClubSetting: Codable, Identifiable, Equatable, Hashable, Sendable {
    var id: String
    var label: String
    var enabled: Bool = true
    var defaultDistanceYards: Int = 100
    var isCustom: Bool = false
    var isWedgeDegree: Bool = false

    init(
        id: String,
        label: String,
        enabled: Bool = true,
        defaultDistanceYards: Int = 100,
        isCustom: Bool = false,
        isWedgeDegree: Bool = false
    ) {
        self.id = id
        self.label = label
        self.enabled = enabled
        self.defaultDistanceYards = defaultDistanceYards
        self.isCustom = isCustom
        self.isWedgeDegree = isWedgeDegree
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.label = try container.decode(String.self, forKey: .label)
        self.enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        self.defaultDistanceYards = try container.decodeIfPresent(Int.self, forKey: .defaultDistanceYards) ?? 100
        self.isCustom = try container.decodeIfPresent(Bool.self, forKey: .isCustom) ?? false
        self.isWedgeDegree = try container.decodeIfPresent(Bool.self, forKey: .isWedgeDegree) ?? false
    }
}

struct UserSettings: Codable, Equatable, Hashable, Sendable {
    var clubSelectionMode: ClubSelectionMode = .DROPDOWN
    var distanceStepYards: Int = 5
    var isWedgeDegreeMode: Bool = false
    var kmlIconPattern: KmlIconPattern = .PATTERN_A
    var clubSettings: [ClubSetting] = UserSettings.defaultClubSettings()
    var savedAwSwBackup: [ClubSetting] = []
    var autoSelectNextClub: Bool = true
    var savedDegreeWedgeBackup: [ClubSetting] = []

    init(
        clubSelectionMode: ClubSelectionMode = .DROPDOWN,
        distanceStepYards: Int = 5,
        isWedgeDegreeMode: Bool = false,
        kmlIconPattern: KmlIconPattern = .PATTERN_A,
        clubSettings: [ClubSetting] = UserSettings.defaultClubSettings(),
        savedAwSwBackup: [ClubSetting] = [],
        autoSelectNextClub: Bool = true,
        savedDegreeWedgeBackup: [ClubSetting] = []
    ) {
        self.clubSelectionMode = clubSelectionMode
        self.distanceStepYards = distanceStepYards
        self.isWedgeDegreeMode = isWedgeDegreeMode
        self.kmlIconPattern = kmlIconPattern
        self.clubSettings = clubSettings
        self.savedAwSwBackup = savedAwSwBackup
        self.autoSelectNextClub = autoSelectNextClub
        self.savedDegreeWedgeBackup = savedDegreeWedgeBackup
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.clubSelectionMode = try container.decodeIfPresent(ClubSelectionMode.self, forKey: .clubSelectionMode) ?? .DROPDOWN
        self.distanceStepYards = try container.decodeIfPresent(Int.self, forKey: .distanceStepYards) ?? 5
        self.isWedgeDegreeMode = try container.decodeIfPresent(Bool.self, forKey: .isWedgeDegreeMode) ?? false
        self.kmlIconPattern = try container.decodeIfPresent(KmlIconPattern.self, forKey: .kmlIconPattern) ?? .PATTERN_A
        self.clubSettings = try container.decodeIfPresent([ClubSetting].self, forKey: .clubSettings) ?? UserSettings.defaultClubSettings()
        self.savedAwSwBackup = try container.decodeIfPresent([ClubSetting].self, forKey: .savedAwSwBackup) ?? []
        self.autoSelectNextClub = try container.decodeIfPresent(Bool.self, forKey: .autoSelectNextClub) ?? true
        self.savedDegreeWedgeBackup = try container.decodeIfPresent([ClubSetting].self, forKey: .savedDegreeWedgeBackup) ?? []
    }

    var enabledClubSettings: [ClubSetting] {
        let enabled = clubSettings.filter { $0.enabled }
        return enabled.isEmpty ? UserSettings.defaultClubSettings() : enabled
    }

    func getDistanceForName(_ name: String) -> Int {
        if let found = clubSettings.first(where: { $0.label == name }) {
            return found.defaultDistanceYards
        }
        return 100
    }

    func getClosestClubSetting(remainingYards: Int) -> ClubSetting {
        let enabled = enabledClubSettings
        let candidates = enabled.filter { $0.label != "PT" && $0.defaultDistanceYards > 0 }
        if candidates.isEmpty {
            return enabled.first(where: { $0.label != "PT" }) ?? enabled[0]
        }
        return candidates.min(by: { abs($0.defaultDistanceYards - remainingYards) < abs($1.defaultDistanceYards - remainingYards) }) ?? candidates[0]
    }

    static func defaultClubSettings() -> [ClubSetting] {
        let defaults: [(String, String, Int)] = [
            ("STD_DR", "1W", 250),
            ("STD_W3", "3W", 225),
            ("STD_W5", "5W", 210),
            ("STD_U4", "4U", 195),
            ("STD_U5", "5U", 185),
            ("STD_I5", "5I", 175),
            ("STD_I6", "6I", 165),
            ("STD_I7", "7I", 155),
            ("STD_I8", "8I", 145),
            ("STD_I9", "9I", 130),
            ("STD_PW", "PW", 115),
            ("STD_W52", "52°", 95),
            ("STD_W58", "58°", 75),
            ("STD_PT", "PT", 0)
        ]
        return defaults.map { (id, label, dist) in
            ClubSetting(
                id: id,
                label: label,
                enabled: true,
                defaultDistanceYards: dist,
                isCustom: false,
                isWedgeDegree: label.hasSuffix("°")
            )
        }
    }

    static func initialDegreeWedges() -> [ClubSetting] {
        return [
            ClubSetting(
                id: "DEG_52_\(UUID().uuidString)",
                label: "52°",
                enabled: true,
                defaultDistanceYards: 95,
                isCustom: false,
                isWedgeDegree: true
            ),
            ClubSetting(
                id: "DEG_58_\(UUID().uuidString)",
                label: "58°",
                enabled: true,
                defaultDistanceYards: 75,
                isCustom: false,
                isWedgeDegree: true
            )
        ]
    }
}

// MARK: - Shot

struct Shot: Codable, Identifiable, Equatable, Hashable, Sendable {
    var id: String = UUID().uuidString
    var clubName: String = "1W"
    var remainingDistanceYards: Int = 0
    var puttDistanceMeters: Float = 0.0
    var surface: LieSurface = .FAIRWAY
    var penalty: PenaltyType = .NONE
    var isTrouble: Bool = false
    var troubleTypes: Set<TroubleType> = []
    var customTroubleText: String = ""
    var slopes: Set<Slope> = []
    var puttLines: Set<PuttLine> = []
    var latitude: Double? = nil
    var longitude: Double? = nil
    var altitudeMeters: Double? = nil
    var missDirection: String? = nil
    /// OKパット（ホールアウト確定の1打）かどうか。Android版と同一フィールド。
    var isConceded: Bool = false

    init(
        id: String = UUID().uuidString,
        clubName: String = "1W",
        remainingDistanceYards: Int = 0,
        puttDistanceMeters: Float = 0.0,
        surface: LieSurface = .FAIRWAY,
        penalty: PenaltyType = .NONE,
        isTrouble: Bool = false,
        troubleTypes: Set<TroubleType> = [],
        customTroubleText: String = "",
        slopes: Set<Slope> = [],
        puttLines: Set<PuttLine> = [],
        latitude: Double? = nil,
        longitude: Double? = nil,
        altitudeMeters: Double? = nil,
        missDirection: String? = nil,
        isConceded: Bool = false
    ) {
        self.id = id
        self.clubName = clubName
        self.remainingDistanceYards = remainingDistanceYards
        self.puttDistanceMeters = puttDistanceMeters
        self.surface = surface
        self.penalty = penalty
        self.isTrouble = isTrouble
        self.troubleTypes = troubleTypes
        self.customTroubleText = customTroubleText
        self.slopes = slopes
        self.puttLines = puttLines
        self.latitude = latitude
        self.longitude = longitude
        self.altitudeMeters = altitudeMeters
        self.missDirection = missDirection
        self.isConceded = isConceded
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        self.clubName = try container.decodeIfPresent(String.self, forKey: .clubName) ?? "1W"
        self.remainingDistanceYards = try container.decodeIfPresent(Int.self, forKey: .remainingDistanceYards) ?? 0
        self.puttDistanceMeters = try container.decodeIfPresent(Float.self, forKey: .puttDistanceMeters) ?? 0.0
        self.surface = try container.decodeIfPresent(LieSurface.self, forKey: .surface) ?? .FAIRWAY
        self.penalty = try container.decodeIfPresent(PenaltyType.self, forKey: .penalty) ?? .NONE
        self.isTrouble = try container.decodeIfPresent(Bool.self, forKey: .isTrouble) ?? false
        self.troubleTypes = try container.decodeIfPresent(Set<TroubleType>.self, forKey: .troubleTypes) ?? []
        self.customTroubleText = try container.decodeIfPresent(String.self, forKey: .customTroubleText) ?? ""
        self.slopes = try container.decodeIfPresent(Set<Slope>.self, forKey: .slopes) ?? []
        self.puttLines = try container.decodeIfPresent(Set<PuttLine>.self, forKey: .puttLines) ?? []
        self.latitude = try container.decodeIfPresent(Double.self, forKey: .latitude)
        self.longitude = try container.decodeIfPresent(Double.self, forKey: .longitude)
        self.altitudeMeters = try container.decodeIfPresent(Double.self, forKey: .altitudeMeters)
        self.missDirection = try container.decodeIfPresent(String.self, forKey: .missDirection)
        self.isConceded = try container.decodeIfPresent(Bool.self, forKey: .isConceded) ?? false
    }

    var displayClubName: String {
        clubName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "1W" : clubName
    }

    var hasTrouble: Bool {
        isTrouble || !troubleTypes.isEmpty
    }

    var isFlatSlope: Bool {
        surface != .TEE && surface != .GREEN && slopes.isEmpty
    }

    var isStraightPutt: Bool {
        surface == .GREEN && puttLines.isEmpty
    }

    var hasLocation: Bool {
        latitude != nil && longitude != nil
    }

    var hasAltitude: Bool {
        guard let alt = altitudeMeters else { return false }
        return !alt.isNaN
    }
}

// MARK: - ShotOutcome & EvaluatedShot

enum ShotOutcome: Equatable, Hashable, Sendable {
    case CupIn
    case NextShot(next: Shot)
}

struct EvaluatedShot: Equatable, Hashable, Sendable {
    var shotNumber: Int
    var par: Int = 4
    var shot: Shot
    var outcome: ShotOutcome
}

// MARK: - Relative Position Calculation

func calculateRelativePositionText(
    targetLat: Double?,
    targetLon: Double?,
    targetAlt: Double?,
    baseLat: Double,
    baseLon: Double,
    baseAlt: Double?
) -> String {
    guard
        let targetLat, let targetLon,
        !targetLat.isNaN, !targetLon.isNaN,
        !targetLat.isInfinite, !targetLon.isInfinite,
        !baseLat.isNaN, !baseLon.isNaN,
        !baseLat.isInfinite, !baseLon.isInfinite
    else {
        return "未取得"
    }

    let dLatRad = (targetLat - baseLat) * .pi / 180.0
    let dLonRad = (targetLon - baseLon) * .pi / 180.0
    let baseLatRad = baseLat * .pi / 180.0

    let northMeters = Int((dLatRad * 6371000.0).rounded())
    let eastMeters = Int((dLonRad * 6371000.0 * cos(baseLatRad)).rounded())

    let eastText: String
    if eastMeters > 0 {
        eastText = "東\(eastMeters)m"
    } else if eastMeters < 0 {
        eastText = "西\(abs(eastMeters))m"
    } else {
        eastText = "東0m"
    }

    let northText: String
    if northMeters > 0 {
        northText = "北\(northMeters)m"
    } else if northMeters < 0 {
        northText = "南\(abs(northMeters))m"
    } else {
        northText = "北0m"
    }

    let heightText: String
    if let targetAlt, let baseAlt,
       !targetAlt.isNaN, !targetAlt.isInfinite,
       !baseAlt.isNaN, !baseAlt.isInfinite {
        let diffAlt = Int((targetAlt - baseAlt).rounded())
        if diffAlt > 0 {
            heightText = "高さ+\(diffAlt)m"
        } else if diffAlt < 0 {
            heightText = "高さ\(diffAlt)m"
        } else {
            heightText = "高さ0m"
        }
    } else {
        heightText = "高さ--"
    }

    return "\(eastText),\(northText),\(heightText)"
}

// MARK: - Hole

struct Hole: Codable, Equatable, Hashable, Sendable {
    var holeNumber: Int
    var subCourseName: String = ""
    var par: Int = 4
    var totalDistance: Int = 350
    var shots: [Shot] = []
    var subCourseHoleNumber: Int? = nil

    init(
        holeNumber: Int,
        subCourseName: String = "",
        par: Int = 4,
        totalDistance: Int = 350,
        shots: [Shot] = [],
        subCourseHoleNumber: Int? = nil
    ) {
        self.holeNumber = holeNumber
        self.subCourseName = subCourseName
        self.par = par
        self.totalDistance = totalDistance
        self.shots = shots
        self.subCourseHoleNumber = subCourseHoleNumber
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.holeNumber = try container.decode(Int.self, forKey: .holeNumber)
        self.subCourseName = try container.decodeIfPresent(String.self, forKey: .subCourseName) ?? ""
        self.par = try container.decodeIfPresent(Int.self, forKey: .par) ?? 4
        self.totalDistance = try container.decodeIfPresent(Int.self, forKey: .totalDistance) ?? 350
        self.shots = try container.decodeIfPresent([Shot].self, forKey: .shots) ?? []
        self.subCourseHoleNumber = try container.decodeIfPresent(Int.self, forKey: .subCourseHoleNumber)
    }

    var displayHoleNumber: Int {
        subCourseHoleNumber ?? ((max(holeNumber - 1, 0) % 9) + 1)
    }

    var displayHoleLabel: String {
        let isBlank = subCourseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return isBlank ? "\(displayHoleNumber)番" : "\(subCourseName) \(displayHoleNumber)番"
    }

    var displayShortLabel: String {
        let isBlank = subCourseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return isBlank ? "\(displayHoleNumber)H" : "\(subCourseName) \(displayHoleNumber)H"
    }

    var anchorShot: Shot? {
        if let first = shots.first, first.hasLocation {
            return first
        }
        return shots.first(where: { $0.hasLocation })
    }

    func getRelativePositionTextForShot(_ shot: Shot) -> String {
        guard shot.hasLocation, let targetLat = shot.latitude, let targetLon = shot.longitude else {
            return "未取得"
        }
        guard let anchor = anchorShot, anchor.hasLocation, let baseLat = anchor.latitude, let baseLon = anchor.longitude else {
            return "未取得"
        }
        return calculateRelativePositionText(
            targetLat: targetLat,
            targetLon: targetLon,
            targetAlt: shot.altitudeMeters,
            baseLat: baseLat,
            baseLon: baseLon,
            baseAlt: anchor.altitudeMeters
        )
    }

    var score: Int {
        shots.reduce(0) { $0 + 1 + $1.penalty.strokes }
    }

    var putts: Int {
        shots.filter { $0.surface == .GREEN }.count
    }

    var isParOn: Bool {
        guard !shots.isEmpty else { return false }
        var strokeCount = 0
        for shot in shots {
            if shot.surface == .GREEN {
                return strokeCount <= (par - 2)
            }
            strokeCount += 1 + shot.penalty.strokes
        }
        return false
    }

    func getEvaluatedShots() -> [EvaluatedShot] {
        guard !shots.isEmpty else { return [] }
        var currentStroke = 1
        return shots.enumerated().map { (index, shot) in
            let shotNum = currentStroke
            currentStroke += 1 + shot.penalty.strokes

            let outcome: ShotOutcome
            if index + 1 < shots.count {
                outcome = .NextShot(next: shots[index + 1])
            } else {
                outcome = .CupIn
            }
            return EvaluatedShot(
                shotNumber: shotNum,
                par: self.par,
                shot: shot,
                outcome: outcome
            )
        }
    }
}

// MARK: - Round

struct Round: Codable, Identifiable, Equatable, Hashable, Sendable {
    var id: String = UUID().uuidString
    var date: String
    var courseName: String
    var weather: WeatherCondition = .SUNNY
    var wind: WindStrength = .LIGHT
    var holes: [Hole] = []

    init(
        id: String = UUID().uuidString,
        date: String,
        courseName: String,
        weather: WeatherCondition = .SUNNY,
        wind: WindStrength = .LIGHT,
        holes: [Hole] = []
    ) {
        self.id = id
        self.date = date
        self.courseName = courseName
        self.weather = weather
        self.wind = wind
        self.holes = holes
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        self.date = try container.decode(String.self, forKey: .date)
        self.courseName = try container.decode(String.self, forKey: .courseName)
        self.weather = try container.decodeIfPresent(WeatherCondition.self, forKey: .weather) ?? .SUNNY
        self.wind = try container.decodeIfPresent(WindStrength.self, forKey: .wind) ?? .LIGHT
        self.holes = try container.decodeIfPresent([Hole].self, forKey: .holes) ?? []
    }
}

// MARK: - HoleSpec, CourseMaster & TomeiCourseRoute

struct HoleSpec: Equatable, Hashable, Sendable {
    var par: Int
    var yardage: Int
}

enum CourseMaster {
    static let ASHITAKA: [HoleSpec] = [
        HoleSpec(par: 4, yardage: 335), HoleSpec(par: 4, yardage: 377), HoleSpec(par: 5, yardage: 547),
        HoleSpec(par: 3, yardage: 172), HoleSpec(par: 4, yardage: 326), HoleSpec(par: 4, yardage: 411),
        HoleSpec(par: 3, yardage: 162), HoleSpec(par: 5, yardage: 513), HoleSpec(par: 4, yardage: 405)
    ]

    static let SUSONO: [HoleSpec] = [
        HoleSpec(par: 4, yardage: 348), HoleSpec(par: 4, yardage: 375), HoleSpec(par: 5, yardage: 487),
        HoleSpec(par: 3, yardage: 152), HoleSpec(par: 4, yardage: 397), HoleSpec(par: 3, yardage: 173),
        HoleSpec(par: 4, yardage: 354), HoleSpec(par: 5, yardage: 468), HoleSpec(par: 4, yardage: 407)
    ]

    static let MOMOZONO: [HoleSpec] = [
        HoleSpec(par: 3, yardage: 189), HoleSpec(par: 5, yardage: 510), HoleSpec(par: 4, yardage: 287),
        HoleSpec(par: 4, yardage: 384), HoleSpec(par: 4, yardage: 376), HoleSpec(par: 4, yardage: 389),
        HoleSpec(par: 3, yardage: 137), HoleSpec(par: 4, yardage: 374), HoleSpec(par: 5, yardage: 536)
    ]
}

enum TomeiCourseRoute: String, CaseIterable, Equatable, Hashable, Sendable {
    case SUSONO_MOMO
    case MOMO_ASHITAKA
    case ASHITAKA_SUSONO

    var displayName: String {
        switch self {
        case .SUSONO_MOMO: return "裾野 ➔ 桃園 (18H)"
        case .MOMO_ASHITAKA: return "桃園 ➔ 愛鷹 (18H)"
        case .ASHITAKA_SUSONO: return "愛鷹 ➔ 裾野 (18H)"
        }
    }

    var fileSafeName: String {
        switch self {
        case .SUSONO_MOMO: return "東名CC_裾野_桃園"
        case .MOMO_ASHITAKA: return "東名CC_桃園_愛鷹"
        case .ASHITAKA_SUSONO: return "東名CC_愛鷹_裾野"
        }
    }

    private var firstNine: [HoleSpec] {
        switch self {
        case .SUSONO_MOMO: return CourseMaster.SUSONO
        case .MOMO_ASHITAKA: return CourseMaster.MOMOZONO
        case .ASHITAKA_SUSONO: return CourseMaster.ASHITAKA
        }
    }

    private var firstName: String {
        switch self {
        case .SUSONO_MOMO: return "裾野"
        case .MOMO_ASHITAKA: return "桃園"
        case .ASHITAKA_SUSONO: return "愛鷹"
        }
    }

    private var secondNine: [HoleSpec] {
        switch self {
        case .SUSONO_MOMO: return CourseMaster.MOMOZONO
        case .MOMO_ASHITAKA: return CourseMaster.ASHITAKA
        case .ASHITAKA_SUSONO: return CourseMaster.SUSONO
        }
    }

    private var secondName: String {
        switch self {
        case .SUSONO_MOMO: return "桃園"
        case .MOMO_ASHITAKA: return "愛鷹"
        case .ASHITAKA_SUSONO: return "裾野"
        }
    }

    func createInitialHoles() -> [Hole] {
        let firstPart = firstNine.enumerated().map { (idx, spec) in (firstName, idx + 1, spec) }
        let secondPart = secondNine.enumerated().map { (idx, spec) in (secondName, idx + 1, spec) }
        let allSpecs = firstPart + secondPart

        return allSpecs.enumerated().map { (idx, item) in
            let (subName, subHoleNum, spec) = item
            let defaultClub = spec.par == 3 ? "7I" : "1W"
            return Hole(
                holeNumber: idx + 1,
                subCourseName: subName,
                par: spec.par,
                totalDistance: spec.yardage,
                shots: [
                    Shot(
                        clubName: defaultClub,
                        remainingDistanceYards: spec.yardage,
                        surface: .TEE
                    )
                ],
                subCourseHoleNumber: subHoleNum
            )
        }
    }
}

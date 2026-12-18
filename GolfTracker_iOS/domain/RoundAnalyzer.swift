import Foundation

// MARK: - DistanceBoxPlotStats & RoundStatsSummary

struct DistanceBoxPlotStats: Equatable, Hashable, Sendable {
    var clubName: String
    var count: Int
    var minYards: Double
    var q1Yards: Double
    var medianYards: Double
    var q3Yards: Double
    var maxYards: Double
    var rawDistancesYards: [Double]
}

struct RoundStatsSummary: Equatable, Hashable, Sendable {
    var totalScore: Int
    var totalPutts: Int
    var parOnCount: Int
    var bogeyOnCount: Int
    var recoveryCount: Int
    var parOnRate: Float
    var bogeyOnRate: Float
    var fairwayKeepRate: Float
    var obCount: Int
    var waterCount: Int
    var troubleShotCount: Int
    var slopeShotCounts: [String: Int]
    var teeClubBoxPlots: [DistanceBoxPlotStats]
}

// MARK: - ElevationDistanceAdjuster

/// 飛距離の高度補正用フック（箱）。
/// 将来、高低差補正ロジックを実装する際はこのプロトコル／型を適合させて渡す。
protocol ElevationDistanceAdjuster: Sendable {
    func adjustYards(
        baseDistanceYards: Double,
        startLat: Double?,
        startLon: Double?,
        startAltMeters: Double?,
        endLat: Double?,
        endLon: Double?,
        endAltMeters: Double?
    ) -> Double?
}

// MARK: - RoundAnalyzer

final class RoundAnalyzer: Sendable {
    private let elevationAdjuster: (any ElevationDistanceAdjuster)?

    init(elevationAdjuster: (any ElevationDistanceAdjuster)? = nil) {
        self.elevationAdjuster = elevationAdjuster
    }

    func analyze(
        round: Round,
        excludeMissingElevationData: Bool = false
    ) -> RoundStatsSummary {
        let playedHoles = round.holes.filter { !$0.shots.isEmpty }
        if playedHoles.isEmpty {
            return RoundStatsSummary(
                totalScore: 0,
                totalPutts: 0,
                parOnCount: 0,
                bogeyOnCount: 0,
                recoveryCount: 0,
                parOnRate: 0.0,
                bogeyOnRate: 0.0,
                fairwayKeepRate: 0.0,
                obCount: 0,
                waterCount: 0,
                troubleShotCount: 0,
                slopeShotCounts: [:],
                teeClubBoxPlots: []
            )
        }

        let allEvaluated = playedHoles.flatMap { $0.getEvaluatedShots() }
        let allShots = allEvaluated.map { $0.shot }

        let parOnCount = playedHoles.filter { $0.isParOn }.count
        let bogeyOnCount = playedHoles.filter { $0.isBogeyOn }.count
        let recoveryCount = playedHoles.filter { !$0.isParOn && $0.score <= $0.par }.count

        let playedCountFloat = Float(playedHoles.count)

        return RoundStatsSummary(
            totalScore: playedHoles.reduce(0) { $0 + $1.score },
            totalPutts: playedHoles.reduce(0) { $0 + $1.putts },
            parOnCount: parOnCount,
            bogeyOnCount: bogeyOnCount,
            recoveryCount: recoveryCount,
            parOnRate: (Float(parOnCount) / playedCountFloat) * 100.0,
            bogeyOnRate: (Float(bogeyOnCount) / playedCountFloat) * 100.0,
            fairwayKeepRate: calculateFairwayKeepRate(allEvaluated),
            obCount: allShots.filter { $0.penalty == .OB || $0.penalty == .OB_PLAY4 }.count,
            waterCount: allShots.filter { $0.penalty == .WATER }.count,
            troubleShotCount: allShots.filter { $0.isTrouble }.count,
            slopeShotCounts: countShotsBySlope(allShots),
            teeClubBoxPlots: calculateTeeClubBoxPlots(
                evaluatedShots: allEvaluated,
                excludeMissingElevationData: excludeMissingElevationData
            )
        )
    }

    private func isBogeyOn(hole: Hole) -> Bool {
        guard !hole.shots.isEmpty else { return false }
        var strokeCount = 0
        for shot in hole.shots {
            if shot.surface == .GREEN {
                return strokeCount <= (hole.par - 1)
            }
            strokeCount += 1 + shot.penalty.strokes
        }
        return hole.score <= hole.par
    }

    private func calculateFairwayKeepRate(_ shots: [EvaluatedShot]) -> Float {
        let teeShots = shots.filter { $0.shotNumber == 1 && $0.par >= 4 }
        guard !teeShots.isEmpty else { return 0.0 }

        let successCount = teeShots.filter { evaluated in
            guard evaluated.shot.penalty == .NONE,
                  case .NextShot(let next) = evaluated.outcome else {
                return false
            }
            return next.surface == .FAIRWAY
        }.count

        return (Float(successCount) / Float(teeShots.count)) * 100.0
    }

    private func countShotsBySlope(_ shots: [Shot]) -> [String: Int] {
        let fieldShots = shots.filter { $0.surface != .TEE && $0.surface != .GREEN }
        var map: [String: Int] = [:]
        map["平坦"] = fieldShots.filter { $0.isFlatSlope }.count
        for slope in Slope.allCases {
            map[slope.label] = fieldShots.filter { $0.slopes.contains(slope) }.count
        }
        return map
    }

    private func calculateTeeClubBoxPlots(
        evaluatedShots: [EvaluatedShot],
        excludeMissingElevationData: Bool
    ) -> [DistanceBoxPlotStats] {
        let nonPar3TeeShots = evaluatedShots.filter { ev in
            ev.par != 3 &&
            ev.shotNumber == 1 &&
            ev.shot.surface == .TEE &&
            ev.shot.penalty == .NONE
        }

        let grouped = Dictionary(grouping: nonPar3TeeShots, by: { $0.shot.displayClubName })

        return grouped.compactMap { (clubName, items) -> DistanceBoxPlotStats? in
            let distances = items.compactMap { ev in
                resolveShotDistanceYards(
                    evaluatedShot: ev,
                    excludeMissingElevationData: excludeMissingElevationData
                )
            }.sorted()

            guard !distances.isEmpty else { return nil }

            return DistanceBoxPlotStats(
                clubName: clubName,
                count: distances.count,
                minYards: distances.first!,
                q1Yards: percentile(distances, p: 0.25),
                medianYards: percentile(distances, p: 0.50),
                q3Yards: percentile(distances, p: 0.75),
                maxYards: distances.last!,
                rawDistancesYards: distances
            )
        }
    }

    private func resolveShotDistanceYards(
        evaluatedShot: EvaluatedShot,
        excludeMissingElevationData: Bool
    ) -> Double? {
        let shot = evaluatedShot.shot
        let nextShot: Shot?
        if case .NextShot(let next) = evaluatedShot.outcome {
            nextShot = next
        } else {
            nextShot = nil
        }

        let hasElevationPair = shot.hasAltitude && (nextShot?.hasAltitude == true)
        if excludeMissingElevationData && !hasElevationPair {
            return nil
        }

        let horizontalYards: Double?
        if shot.hasLocation && (nextShot?.hasLocation == true),
           let sLat = shot.latitude,
           let sLon = shot.longitude,
           let eLat = nextShot?.latitude,
           let eLon = nextShot?.longitude {
            horizontalYards = haversineMeters(lat1: sLat, lon1: sLon, lat2: eLat, lon2: eLon) * 1.0936133
        } else {
            horizontalYards = nil
        }

        if let elevationAdjuster,
           let horizontalYards,
           hasElevationPair,
           let adjusted = elevationAdjuster.adjustYards(
               baseDistanceYards: horizontalYards,
               startLat: shot.latitude,
               startLon: shot.longitude,
               startAltMeters: shot.altitudeMeters,
               endLat: nextShot?.latitude,
               endLon: nextShot?.longitude,
               endAltMeters: nextShot?.altitudeMeters
           ) {
            return adjusted
        }

        if let horizontalYards {
            return horizontalYards
        }

        if let nextShot, nextShot.surface != .GREEN {
            let diff = shot.remainingDistanceYards - nextShot.remainingDistanceYards
            if diff > 0 {
                return Double(diff)
            }
        }

        return nil
    }

    private func percentile(_ sortedValues: [Double], p: Double) -> Double {
        guard !sortedValues.isEmpty else { return 0.0 }
        if sortedValues.count == 1 { return sortedValues[0] }
        let index = p * Double(sortedValues.count - 1)
        let lower = Int(index)
        let upper = min(Int(ceil(index)), sortedValues.count - 1)
        let weight = index - Double(lower)
        return sortedValues[lower] * (1.0 - weight) + sortedValues[upper] * weight
    }

    private func haversineMeters(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Double {
        let r = 6371000.0
        let dLat = (lat2 - lat1) * .pi / 180.0
        let dLon = (lon2 - lon1) * .pi / 180.0
        let a = sin(dLat / 2.0) * sin(dLat / 2.0) +
                cos(lat1 * .pi / 180.0) * cos(lat2 * .pi / 180.0) *
                sin(dLon / 2.0) * sin(dLon / 2.0)
        let c = 2.0 * atan2(sqrt(a), sqrt(max(0.0, 1.0 - a)))
        return r * c
    }
}

private extension Hole {
    var isBogeyOn: Bool {
        guard !shots.isEmpty else { return false }
        var strokeCount = 0
        for shot in shots {
            if shot.surface == .GREEN {
                return strokeCount <= (par - 1)
            }
            strokeCount += 1 + shot.penalty.strokes
        }
        return score <= par
    }
}

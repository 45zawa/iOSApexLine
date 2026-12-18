import Foundation

// MARK: - KmlExporter

final class KmlExporter: Sendable {

    init() {}

    func exportRound(round: Round, settings: UserSettings) -> String {
        let holesWithGps = round.holes.filter { hole in
            hole.shots.contains(where: { $0.hasLocation })
        }
        let firstShot = holesWithGps.first?.shots.first(where: { $0.hasLocation })

        var xml = ""
        xml += "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        xml += "<kml xmlns=\"http://www.opengis.net/kml/2.2\">\n"
        xml += "<Document>\n"
        xml += "  <name>\(escapeXml("\(round.date)_\(round.courseName)"))</name>\n"
        xml += "  <description>Pattern: \(escapeXml(settings.kmlIconPattern.label))</description>\n"
        if let firstShot {
            xml += buildLookAtXml(firstShot)
        }
        for hole in holesWithGps {
            xml += buildHoleFolderXml(hole: hole, pattern: settings.kmlIconPattern)
        }
        xml += "</Document>\n"
        xml += "</kml>\n"
        return xml
    }

    func exportSingleHole(round: Round, hole: Hole, settings: UserSettings) -> String {
        let firstLoc = hole.shots.first(where: { $0.hasLocation })

        var xml = ""
        xml += "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        xml += "<kml xmlns=\"http://www.opengis.net/kml/2.2\">\n"
        xml += "<Document>\n"
        xml += "  <name>\(escapeXml("\(round.date)_\(round.courseName)_\(hole.displayShortLabel)"))</name>\n"
        xml += "  <description>Pattern: \(escapeXml(settings.kmlIconPattern.label))</description>\n"
        if let firstLoc {
            xml += buildLookAtXml(firstLoc)
        }
        xml += buildHoleFolderXml(hole: hole, pattern: settings.kmlIconPattern)
        xml += "</Document>\n"
        xml += "</kml>\n"
        return xml
    }

    private func buildHoleFolderXml(hole: Hole, pattern: KmlIconPattern) -> String {
        let evaluated = hole.getEvaluatedShots().filter { $0.shot.hasLocation }

        var xml = ""
        xml += "  <Folder>\n"
        xml += "    <name>\(escapeXml("\(hole.displayHoleLabel) Par\(hole.par)"))</name>\n"

        for ev in evaluated {
            let shot = ev.shot
            let styleId = styleIdForShot(shotNumber: ev.shotNumber, shot: shot, pattern: pattern)
            let title = "\(hole.displayShortLabel) \(ev.shotNumber)打目 [\(shot.displayClubName) / \(shot.surface.label)]"

            var desc = "打数: \(ev.shotNumber) / クラブ: \(shot.displayClubName) / ライ: \(shot.surface.label)"
            if shot.hasAltitude, let alt = shot.altitudeMeters {
                desc += " / 標高: \(String(format: "%.1f", alt))m"
            }
            if shot.isTrouble {
                desc += " / トラブル"
            }
            if shot.penalty != .NONE {
                desc += " / \(shot.penalty.label)"
            }

            xml += "    <Placemark>\n"
            xml += "      <name>\(escapeXml(title))</name>\n"
            xml += "      <description>\(escapeXml(desc))</description>\n"
            xml += "      <styleUrl>#\(styleId)</styleUrl>\n"
            xml += "      <Point>\n"
            xml += "        <coordinates>\(formatCoordinate(shot))</coordinates>\n"
            xml += "      </Point>\n"
            xml += "    </Placemark>\n"
        }

        if evaluated.count >= 2 {
            let coordsLine = evaluated.map { formatCoordinate($0.shot) }.joined(separator: " ")
            xml += "    <Placemark>\n"
            xml += "      <name>\(escapeXml("\(hole.displayShortLabel) 軌跡"))</name>\n"
            xml += "      <LineString>\n"
            xml += "        <tessellate>1</tessellate>\n"
            xml += "        <coordinates>\(coordsLine)</coordinates>\n"
            xml += "      </LineString>\n"
            xml += "    </Placemark>\n"
        }

        xml += "  </Folder>\n"
        return xml
    }

    private func buildLookAtXml(_ shot: Shot) -> String {
        let lon = shot.longitude ?? 0.0
        let lat = shot.latitude ?? 0.0
        let alt = shot.hasAltitude ? (shot.altitudeMeters ?? 0.0) : 0.0
        return """
  <LookAt>
    <longitude>\(lon)</longitude>
    <latitude>\(lat)</latitude>
    <altitude>\(alt)</altitude>
    <range>350</range>
    <tilt>35</tilt>
  </LookAt>

"""
    }

    private func styleIdForShot(shotNumber: Int, shot: Shot, pattern: KmlIconPattern) -> String {
        switch pattern {
        case .PATTERN_A:
            return "lie_\(shot.surface.rawValue.lowercased())"
        case .PATTERN_B:
            let slopeName = shot.slopes.first?.rawValue.lowercased() ?? "flat"
            return "slope_\(slopeName)"
        case .PATTERN_C:
            return "stroke_\(shotNumber)_\(shot.surface.rawValue.lowercased())"
        }
    }

    private func formatCoordinate(_ shot: Shot) -> String {
        let lon = shot.longitude ?? 0.0
        let lat = shot.latitude ?? 0.0
        let alt = shot.hasAltitude ? (shot.altitudeMeters ?? 0.0) : 0.0
        return "\(lon),\(lat),\(alt)"
    }

    private func escapeXml(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }
}

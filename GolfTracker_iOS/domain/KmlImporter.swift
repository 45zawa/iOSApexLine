import Foundation
import Compression

// MARK: - KmlImportResult & Errors

struct KmlImportResult: Equatable, Hashable, Sendable {
    var updatedRound: Round
    var updatedShotCount: Int
    var totalPlacemarksRead: Int
}

enum KmlImportError: LocalizedError, Equatable, Sendable {
    case noValidCoordinatesFound
    case noKmlFoundInKmz
    case invalidKmzArchive
    case decompressionFailed

    var errorDescription: String? {
        switch self {
        case .noValidCoordinatesFound:
            return "KML内に有効な座標データが見つかりませんでした。"
        case .noKmlFoundInKmz:
            return "KMZアーカイブ内にKMLファイルが見つかりませんでした。"
        case .invalidKmzArchive:
            return "KMZアーカイブの形式が不正です。"
        case .decompressionFailed:
            return "KMZアーカイブ内のKMLデータ解凍に失敗しました。"
        }
    }
}

private struct ParsedPlacemark: Equatable, Hashable, Sendable {
    var name: String
    var longitude: Double
    var latitude: Double
    var altitudeMeters: Double?
}

// MARK: - KmlImporter

final class KmlImporter: Sendable {

    init() {}

    func importFromBytes(bytes: Data, fileName: String, targetRound: Round) throws -> KmlImportResult {
        let kmlText = try extractKmlXmlText(bytes: bytes, fileName: fileName)
        let placemarks = parsePlacemarks(kmlXml: kmlText)
        if placemarks.isEmpty {
            throw KmlImportError.noValidCoordinatesFound
        }

        var updatedCount = 0
        let updatedHoles: [Hole] = targetRound.holes.map { hole in
            let holePlacemarks = placemarks.filter { pm in
                pm.name.hasPrefix("\(hole.displayShortLabel) ") ||
                pm.name.hasPrefix("\(hole.displayHoleLabel) ") ||
                pm.name.hasPrefix("\(hole.holeNumber)H ")
            }
            guard !holePlacemarks.isEmpty else { return hole }

            var updatedHole = hole
            updatedHole.shots = hole.shots.enumerated().map { (idx, shot) in
                let expectedStroke = idx + 1
                if let matched = holePlacemarks.first(where: { pm in
                    pm.name.contains("\(expectedStroke)打目")
                }) {
                    updatedCount += 1
                    return applyPlacemarkToShot(shot: shot, pm: matched)
                } else {
                    return shot
                }
            }
            return updatedHole
        }

        var updatedRound = targetRound
        updatedRound.holes = updatedHoles

        return KmlImportResult(
            updatedRound: updatedRound,
            updatedShotCount: updatedCount,
            totalPlacemarksRead: placemarks.count
        )
    }

    private func applyPlacemarkToShot(shot: Shot, pm: ParsedPlacemark) -> Shot {
        let resolvedAlt: Double?
        if let alt = pm.altitudeMeters, !alt.isNaN, alt != 0.0 {
            resolvedAlt = alt
        } else {
            resolvedAlt = shot.altitudeMeters
        }

        var copy = shot
        copy.latitude = pm.latitude
        copy.longitude = pm.longitude
        copy.altitudeMeters = resolvedAlt
        return copy
    }

    private func extractKmlXmlText(bytes: Data, fileName: String) throws -> String {
        let isKmz = fileName.lowercased().hasSuffix(".kmz") ||
            (bytes.count >= 2 && bytes[0] == 0x50 && bytes[1] == 0x4B)

        if !isKmz {
            return String(decoding: bytes, as: UTF8.self)
        }

        let entries = try extractZipEntries(from: bytes)
        for entry in entries {
            if !entry.isDirectory && entry.fileName.lowercased().hasSuffix(".kml") {
                return String(decoding: entry.data, as: UTF8.self)
            }
        }
        throw KmlImportError.noKmlFoundInKmz
    }

    private func parsePlacemarks(kmlXml: String) -> [ParsedPlacemark] {
        guard let data = kmlXml.data(using: .utf8) else { return [] }
        let delegate = KmlPlacemarkParserDelegate()
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true
        parser.delegate = delegate
        parser.parse()
        return delegate.placemarks
    }
}

// MARK: - XMLParser Delegate

private final class KmlPlacemarkParserDelegate: NSObject, XMLParserDelegate {
    private(set) var placemarks: [ParsedPlacemark] = []

    private var inPlacemark = false
    private var inPoint = false
    private var currentName = ""
    private var currentTag: String?
    private var textBuffer = ""

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        currentTag = elementName
        textBuffer = ""
        if elementName == "Placemark" {
            inPlacemark = true
            inPoint = false
            currentName = ""
        } else if elementName == "Point" {
            if inPlacemark {
                inPoint = true
            }
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inPlacemark {
            textBuffer += string
        }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        if inPlacemark {
            let trimmed = textBuffer.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                if currentTag == "name" && !inPoint {
                    currentName = trimmed
                } else if currentTag == "coordinates" && inPoint {
                    let firstCoord = trimmed
                        .components(separatedBy: .whitespacesAndNewlines)
                        .first(where: { !$0.isEmpty }) ?? ""
                    let parts = firstCoord.components(separatedBy: ",")
                    let lon = parts.count > 0 ? Double(parts[0].trimmingCharacters(in: .whitespaces)) : nil
                    let lat = parts.count > 1 ? Double(parts[1].trimmingCharacters(in: .whitespaces)) : nil
                    let alt = parts.count > 2 ? Double(parts[2].trimmingCharacters(in: .whitespaces)) : nil

                    if let lon, let lat {
                        placemarks.append(
                            ParsedPlacemark(
                                name: currentName,
                                longitude: lon,
                                latitude: lat,
                                altitudeMeters: alt
                            )
                        )
                    }
                }
            }
        }

        if elementName == "Point" {
            inPoint = false
        } else if elementName == "Placemark" {
            inPlacemark = false
            inPoint = false
        }
        currentTag = nil
        textBuffer = ""
    }
}

// MARK: - Lightweight ZIP (KMZ) Reader

private struct ZipEntryData {
    let fileName: String
    let isDirectory: Bool
    let data: Data
}

private func extractZipEntries(from archive: Data) throws -> [ZipEntryData] {
    var entries: [ZipEntryData] = []
    var offset = 0
    let bytes = [UInt8](archive)
    let count = bytes.count

    func readUInt16LE(at idx: Int) -> UInt16? {
        guard idx + 1 < count else { return nil }
        return UInt16(bytes[idx]) | (UInt16(bytes[idx + 1]) << 8)
    }

    func readUInt32LE(at idx: Int) -> UInt32? {
        guard idx + 3 < count else { return nil }
        return UInt32(bytes[idx])
            | (UInt32(bytes[idx + 1]) << 8)
            | (UInt32(bytes[idx + 2]) << 16)
            | (UInt32(bytes[idx + 3]) << 24)
    }

    while offset + 30 <= count {
        guard let sig = readUInt32LE(at: offset) else { break }
        if sig != 0x04034B50 {
            if sig == 0x02014B50 || sig == 0x06054B50 {
                break
            }
            throw KmlImportError.invalidKmzArchive
        }

        guard
            let method = readUInt16LE(at: offset + 8),
            let compressedSize32 = readUInt32LE(at: offset + 18),
            let uncompressedSize32 = readUInt32LE(at: offset + 22),
            let fileNameLen16 = readUInt16LE(at: offset + 26),
            let extraLen16 = readUInt16LE(at: offset + 28)
        else {
            throw KmlImportError.invalidKmzArchive
        }

        let nameStart = offset + 30
        let nameEnd = nameStart + Int(fileNameLen16)
        let dataStart = nameEnd + Int(extraLen16)
        let compressedSize = Int(compressedSize32)
        let dataEnd = dataStart + compressedSize

        guard nameEnd <= count, dataEnd <= count else {
            throw KmlImportError.invalidKmzArchive
        }

        let nameSlice = Data(bytes[nameStart..<nameEnd])
        let entryName = String(data: nameSlice, encoding: .utf8)
            ?? String(data: nameSlice, encoding: .isoLatin1)
            ?? ""
        let isDirectory = entryName.hasSuffix("/") || entryName.hasSuffix("\\")

        let rawSlice = Data(bytes[dataStart..<dataEnd])
        let extractedData: Data

        if isDirectory || compressedSize == 0 {
            extractedData = Data()
        } else if method == 0 {
            extractedData = rawSlice
        } else if method == 8 {
            let expectedSize = Int(uncompressedSize32)
            extractedData = try inflateZlibData(rawSlice, expectedSize: expectedSize)
        } else {
            throw KmlImportError.decompressionFailed
        }

        entries.append(ZipEntryData(fileName: entryName, isDirectory: isDirectory, data: extractedData))
        offset = dataEnd
    }

    return entries
}

private func inflateZlibData(_ compressed: Data, expectedSize: Int) throws -> Data {
    guard !compressed.isEmpty else { return Data() }

    let initialCapacity = expectedSize > 0 ? max(expectedSize, 1024) : max(compressed.count * 4, 4096)
    var currentBuffer = [UInt8](repeating: 0, count: initialCapacity)
    var succeeded = false

    let decodedCount: Int = try compressed.withUnsafeBytes { (srcPtr: UnsafeRawBufferPointer) in
        guard let srcBase = srcPtr.baseAddress?.assumingMemoryBound(to: UInt8.self) else {
            throw KmlImportError.decompressionFailed
        }

        while true {
            let written = compression_decode_buffer(
                &currentBuffer,
                currentBuffer.count,
                srcBase,
                compressed.count,
                nil,
                COMPRESSION_ZLIB
            )
            if written == 0 {
                throw KmlImportError.decompressionFailed
            }
            if written == currentBuffer.count {
                currentBuffer = [UInt8](repeating: 0, count: currentBuffer.count * 2)
                continue
            }
            succeeded = true
            return written
        }
    }

    guard succeeded else {
        throw KmlImportError.decompressionFailed
    }
    return Data(currentBuffer.prefix(decodedCount))
}

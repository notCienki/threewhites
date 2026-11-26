import Foundation

/// Local recordings that never leave the machine; tests using them are skipped elsewhere.
enum Recordings {
    static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("nagrania")

    static let bench6739 = root.appendingPathComponent("wyciskanie/2026-10-01_skos-od-nog_IMG_6739.MOV")

    static var available: Bool { FileManager.default.fileExists(atPath: bench6739.path) }
}

import Foundation

/// Camera options the lifter chose; remembered between sessions.
public struct CaptureSettings: Codable, Equatable, Sendable {
    public enum Resolution: String, Codable, CaseIterable, Sendable { case hd1080, uhd4K }
    public enum Lens: String, Codable, CaseIterable, Sendable { case ultraWide, wide, tele }

    public var resolution: Resolution = .hd1080
    public var fps = 60
    public var lens: Lens = .wide
    public var torch = false
    public var plateDiameterCm = 45.0

    public init() {}

    public var plateDiameterMeters: Double { plateDiameterCm / 100 }
}

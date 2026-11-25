import Foundation

public enum ScaleCalibrator {
    static let tolerance = 0.15

    /// A lifter's range of motion barely changes between sets, so a large deviation means the plate diameter was wrong.
    public static func calibrated(metersPerPixel: Double, measuredRange: Double,
                                  typicalRange: Double?) -> (metersPerPixel: Double, adjusted: Bool) {
        guard let typicalRange, measuredRange > 0, abs(measuredRange / typicalRange - 1) > tolerance else {
            return (metersPerPixel, false)
        }
        return (metersPerPixel * typicalRange / measuredRange, true)
    }
}

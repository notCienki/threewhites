import Foundation
import ThreeWhitesKit
import ThreeWhitesCore
import ThreeWhitesDesign

/// Copy assertions are written against the source (Polish) text, whatever language the machine uses.
func useSourceCopy() {
    KitStrings.bundle = .main
    CoreStrings.bundle = .main
    DesignStrings.bundle = .main
}

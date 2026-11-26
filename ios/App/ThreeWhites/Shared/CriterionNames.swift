import SwiftUI
import ThreeWhitesKit

extension IPFCriterion {
    var title: LocalizedStringKey {
        switch self {
        case .benchMotionlessPause: "Pauza na klatce"
        case .benchNoSinking: "Bez zapadania po zatrzymaniu"
        case .benchNoDownwardPress: "Bez ruchu w dół"
        case .benchElbowsBelowShoulders: "Łokcie do linii barków"
        case .benchLockout: "Wyprost łokci"
        case .squatDepth: "Głębokość"
        case .squatNoDownwardAscent: "Bez ruchu w dół przy wstawaniu"
        case .squatKneesLocked: "Wyprost kolan"
        case .deadliftNoDownwardBeforeLockout: "Bez ruchu w dół"
        case .deadliftKneesLocked: "Wyprost kolan"
        case .deadliftShouldersBack: "Barki za gryfem"
        case .deadliftNoThighSupport: "Bez podpierania na udach"
        }
    }
}

import SwiftUI

public enum TWMotion {
    public static let ignite = Animation.spring(duration: 0.28, bounce: 0.15)
    public static let settle = Animation.spring(duration: 0.5, bounce: 0)
    public static let flash = Animation.spring(duration: 0.5, bounce: 0.35)

    public static func respecting(_ animation: Animation, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : animation
    }
}

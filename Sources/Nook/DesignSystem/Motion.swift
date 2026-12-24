// From Pullo (MIT, (c) 2026 Gabriel Jordan)
import AppKit
import SwiftUI

enum Motion {
    /// Reduce Motion: shapes jump to their place and only opacity animates.
    static var isReduced: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    private static func moving(_ animation: Animation) -> Animation { isReduced ? .linear(duration: 0.001) : animation }

    static var open: Animation { moving(.spring(response: 0.42, dampingFraction: 0.78)) }
    static var close: Animation { moving(.spring(response: 0.36, dampingFraction: 0.92)) }
    static var peek: Animation { moving(.spring(response: 0.5, dampingFraction: 0.7)) }
    static var navigate: Animation { moving(.spring(response: 0.33, dampingFraction: 0.84)) }
    static var reveal: Animation { isReduced ? fade : .spring(response: 0.42, dampingFraction: 0.86) }
    static var pop: Animation { moving(.spring(response: 0.3, dampingFraction: 0.7)) }

    // The drop, measured from the recordings: wider first, then down over the content; no bounce.
    static var dropWidth: Animation { moving(.easeOut(duration: 0.13)) }
    static var drop: Animation { moving(.easeOut(duration: 0.19).delay(0.11)) }
    static var dropClose: Animation { moving(.easeInOut(duration: 0.14).delay(0.06)) }
    static let tab = Animation.easeInOut(duration: 0.25)
    static var bar: Animation { moving(.easeOut(duration: 0.3)) }
    static var strike: Animation { moving(.easeInOut(duration: 0.35)) }
    static let hover = Animation.easeOut(duration: 0.14)
    static let fade = Animation.easeOut(duration: 0.2)
}

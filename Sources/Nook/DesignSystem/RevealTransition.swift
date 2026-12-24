// From Pullo (MIT, (c) 2026 Gabriel Jordan)
import SwiftUI

struct RevealModifier: ViewModifier {
    let progress: CGFloat

    func body(content: Content) -> some View {
        content
            .opacity(progress)
            .blur(radius: Motion.isReduced ? 0 : (1 - progress) * 8)
            .scaleEffect(Motion.isReduced ? 1 : 0.96 + 0.04 * progress, anchor: .top)
            .offset(y: Motion.isReduced ? 0 : (1 - progress) * -6)
    }
}

extension AnyTransition {
    static func reveal(delay: Double) -> AnyTransition {
        .asymmetric(
            insertion: .modifier(active: RevealModifier(progress: 0), identity: RevealModifier(progress: 1))
                .animation(Motion.reveal.delay(delay)),
            removal: .modifier(active: RevealModifier(progress: 0), identity: RevealModifier(progress: 1))
                .animation(Motion.hover)
        )
    }
}

struct BlurFadeModifier: ViewModifier {
    let progress: CGFloat

    func body(content: Content) -> some View {
        content.opacity(progress).blur(radius: Motion.isReduced ? 0 : (1 - progress) * 14)
    }
}

extension AnyTransition {
    /// Tab change: the old and new views cross-fade through a blur.
    static var blurFade: AnyTransition {
        .modifier(active: BlurFadeModifier(progress: 0), identity: BlurFadeModifier(progress: 1))
    }

    /// The drop's content is there from the start and the notch uncovers it; it fades before the notch closes.
    static var uncovered: AnyTransition {
        .asymmetric(
            insertion: Motion.isReduced ? .opacity.animation(Motion.fade) : .identity,
            removal: .opacity.animation(.easeOut(duration: 0.08))
        )
    }
}

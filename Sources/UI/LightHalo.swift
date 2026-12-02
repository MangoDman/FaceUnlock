// The light that flows out of the notch, pill or compact bar in a dark room. The screen is the
// only light a Mac has to give, so the area round the shape is lit, which lights a face in
// front of it. The shape of the light follows the shape it comes from, and the light itself is
// drawn per pixel by `flowingLight` in LightField.metal: it drifts like smoke, sweeps slowly
// round the shape, breathes, and thins away without an edge.

import SwiftUI

/// Fills the view with the light. `box` is the shape in this view's coordinates.
struct LightField: View {
    /// The whole display, which sets how far the light reaches.
    var screen: CGSize
    var box: CGRect
    var radius: CGFloat
    /// How strong the light is: the Comfort, Balanced or Reliable choice.
    var strength: Double = 0.85
    /// When the light was stepped up, if it was; it eases up over a second.
    var boostedAt: Date?
    /// How much brighter than white the display can go, for the stepped-up light.
    var headroom: CGFloat = 1
    /// Seconds since it appeared, and how far stepped up, for a still frame.
    var frozenAt: Double?
    var frozenBoost: Double = 0
    @State private var began = Date.now
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How far the light reaches from the shape, as a share of the screen's height.
    static let spread: CGFloat = 0.24

    var body: some View {
        if let frozen = frozenAt {
            light(at: frozen, boost: frozenBoost, moving: true)
        } else if reduceMotion {
            light(at: 5, boost: boostedAt == nil ? 0 : 1, moving: false)
        } else {
            TimelineView(.animation) { timeline in
                let since = boostedAt.map { timeline.date.timeIntervalSince($0) } ?? 0
                let x = min(max(since, 0), 1)
                light(at: timeline.date.timeIntervalSince(began), boost: boostedAt == nil ? 0 : x * x * (3 - 2 * x), moving: true)
            }
        }
    }

    private func light(at t: Double, boost: Double, moving: Bool) -> some View {
        let x = min(t, 1.2) / 1.2
        // Quick at first, easing to rest, as light spreading.
        let grow = 1 - pow(1 - x, 3)
        // Stepped up: stronger, a little wider and, where the display can, brighter than white.
        let level = strength * (0.8 + 0.2 * boost)
        let reach = screen.height * Self.spread * (1 + 0.2 * boost)
        let gain = 1 + (headroom - 1) * boost
        return Rectangle()
            .fill(.white)
            .colorEffect(ShaderLibrary.flowingLight(
                .float2(box.midX, box.midY), .float2(box.width / 2, box.height / 2), .float(radius),
                .float(reach), .float(moving ? t : 5), .float(grow), .float(level), .float(gain)))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// What the light window shows: the light while it is on, fading in and out.
struct LightLayer: View {
    var state: NotchState
    var screen: CGSize
    var headroom: CGFloat = 1

    /// The shape on screen now, as the window sees it: as wide as the screen, from its top edge.
    private var shape: (box: CGRect, radius: CGFloat) {
        let middle = screen.width / 2
        if state.style == .drop {
            let drop = state.drop
            return (CGRect(x: middle - drop.width / 2, y: state.topGap + drop.top, width: drop.width, height: drop.height),
                    min(drop.radius, drop.height / 2))
        }
        let size = state.size, flare = state.flare
        var box = CGRect(x: middle - size.width / 2 - flare, y: state.topGap, width: size.width + flare * 2, height: size.height)
        // Square at the screen's edge: carry it up past the edge so its top corners aren't lit.
        if !state.floating { box = CGRect(x: box.minX, y: box.minY - 80, width: box.width, height: box.height + 80) }
        return (box, state.radius)
    }

    var body: some View {
        ZStack(alignment: .top) {
            // With the shape: the light is only there while there is something for it to come from.
            if state.lit, !state.isShut {
                let shape = shape
                LightField(screen: screen, box: shape.box, radius: shape.radius, strength: state.lightScale,
                           boostedAt: state.boostedAt, headroom: headroom)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(.easeInOut(duration: 0.6), value: state.lit && !state.isShut)
    }
}

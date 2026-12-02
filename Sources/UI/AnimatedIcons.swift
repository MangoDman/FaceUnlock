// The moving pictures on the message cards: the face showing what to do, and an animated icon
// for each message. Each holds still on a telling moment with Reduce Motion or in a still render.

import SwiftUI

/// What the face acts out.
enum FaceCue: Equatable {
    case left, right, blinkOrTurn, lookBack

    init?(_ message: String) {
        switch message {
        case "Turn Your Head Left": self = .left
        case "Turn Your Head Right": self = .right
        case "Blink or Turn Your Head": self = .blinkOrTurn
        case "Look at the Screen": self = .lookBack
        default: return nil
        }
    }

    /// The line under the instruction while it is being asked for.
    var followUp: String { self == .blinkOrTurn ? "Keep your face in view" : "Then look back at the camera" }

    /// The moment shown when nothing may move.
    static let still = 0.6

    /// The face `t` seconds after being asked. Positive yaw faces screen left, which is the
    /// viewer's own left, as in a mirror.
    func pose(at t: Double) -> FaceGlyph.Pose {
        // A quick turn, a held pose, and back, at the pace of the setup lesson.
        func there(_ t: Double) -> CGFloat { ramp(t, 0.05, 0.35) - ramp(t, 1.35, 1.65) }
        var pose = FaceGlyph.Pose()
        switch self {
        case .left: pose.yaw = there(t.truncatingRemainder(dividingBy: 2.2))
        case .right: pose.yaw = -there(t.truncatingRemainder(dividingBy: 2.2))
        case .blinkOrTurn:
            // Two blinks, then a look to each side.
            let x = t.truncatingRemainder(dividingBy: 3.8)
            pose.blink = (x > 0.45 && x < 0.65) || (x > 0.9 && x < 1.1) ? 1 : 0
            pose.yaw = (ramp(x, 1.5, 1.8) - ramp(x, 2.3, 2.6)) - (ramp(x, 2.6, 2.9) - ramp(x, 3.4, 3.7))
        case .lookBack:
            let x = t.truncatingRemainder(dividingBy: 2.4)
            pose.yaw = 1 - ramp(x, 0.9, 1.2) + ramp(x, 2.05, 2.35)
        }
        return pose
    }
}

func ramp(_ t: Double, _ from: Double, _ to: Double) -> CGFloat {
    let x = min(max((t - from) / (to - from), 0), 1)
    return CGFloat(x * x * (3 - 2 * x))
}

/// Seconds since it appeared, or a fixed moment when nothing may move.
private struct Clock<Content: View>: View {
    var frozenAt: Double?
    var still: Double
    @ViewBuilder var content: (Double) -> Content
    @State private var start = Date.now
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if frozenAt != nil || reduceMotion {
            content(still)
        } else {
            TimelineView(.animation) { content($0.date.timeIntervalSince(start)) }
        }
    }
}

/// The white face on a refusal, acting out what went wrong.
struct RefusedFace: View {
    var message: String
    var frozenAt: Double?

    var body: some View {
        if let cue = FaceCue(message) {
            Clock(frozenAt: frozenAt, still: FaceCue.still) { FaceGlyph(pose: cue.pose(at: $0), color: .white) }
        } else {
            FaceGlyph(color: .white)
        }
    }
}

/// An open padlock inside a ring that fills over the five seconds before the Mac locks. The
/// padlock stays as it is; only the ring moves.
struct CountdownLockIcon: View {
    var frozenAt: Double?
    /// A given moment to draw, for the moving pictures made from it.
    var time: Double?
    /// How long the countdown takes.
    static let seconds = 5.0

    var body: some View {
        Group {
            if let time { drawing(at: time) } else { Clock(frozenAt: frozenAt, still: 2.4) { drawing(at: $0) } }
        }
        .accessibilityLabel("Locking")
    }

    private func drawing(at t: Double) -> some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let width = s * 0.062
            let radius = s / 2 - width * 0.9
            let progress = min(max(t / Self.seconds, 0), 1)

            // The ring: a dim track, and the part that has gone filled in blue. No glow.
            context.stroke(Path(ellipseIn: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2)),
                           with: .color(Color(red: 0.21, green: 0.24, blue: 0.3)), lineWidth: width)
            if progress > 0 {
                var done = Path()
                done.addArc(center: c, radius: radius, startAngle: .degrees(-90),
                            endAngle: .degrees(-90 + 360 * progress), clockwise: false)
                context.stroke(done, with: .color(Theme.glow), style: StrokeStyle(lineWidth: width, lineCap: .round))
            }

            // The open padlock, drawn as an outline: a body with a keyhole, and a shackle whose
            // right end hangs free above it.
            // Full colour, the same blue as the Touch ID mark.
            context.drawLayer { lock in
                let line = s * 0.036
                let style = StrokeStyle(lineWidth: line, lineCap: .round, lineJoin: .round)
                let w = s * 0.36, h = s * 0.265
                let body = CGRect(x: c.x - w / 2, y: c.y - h / 2 + s * 0.09, width: w, height: h)
                lock.stroke(Path(roundedRect: body, cornerRadius: s * 0.05, style: .continuous), with: .color(Theme.glow), style: style)
                var shackle = Path()
                let leg = c.x - w * 0.27, topY = body.minY
                shackle.move(to: CGPoint(x: leg, y: topY))
                shackle.addLine(to: CGPoint(x: leg, y: topY - s * 0.075))
                shackle.addArc(center: CGPoint(x: c.x, y: topY - s * 0.075), radius: w * 0.27,
                               startAngle: .degrees(180), endAngle: .degrees(-8), clockwise: false)
                lock.stroke(shackle, with: .color(Theme.glow), style: style)
                // The keyhole.
                let hole = CGPoint(x: c.x, y: body.midY - s * 0.005)
                lock.fill(Path(ellipseIn: CGRect(x: hole.x - s * 0.026, y: hole.y - s * 0.03, width: s * 0.052, height: s * 0.052)),
                             with: .color(Theme.glow))
                lock.fill(Path(roundedRect: CGRect(x: hole.x - s * 0.013, y: hole.y + s * 0.005, width: s * 0.026, height: s * 0.05),
                                  cornerRadius: s * 0.012), with: .color(Theme.glow))
            }
        }
    }

}

/// The title of the countdown card, counting down with the ring.
struct CountdownTitle: View {
    var frozenAt: Double?
    @State private var start = Date.now

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { timeline in
            let t = frozenAt ?? timeline.date.timeIntervalSince(start)
            let left = max(1, Int(ceil(CountdownLockIcon.seconds - t)))
            Text("Locking in \(left) \(left == 1 ? "Second" : "Seconds")")
                .font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                .lineLimit(1).contentTransition(.numericText())
        }
    }
}

/// Four password dots in a ring, filling one after another as if being typed.
struct PasswordIcon: View {
    var frozenAt: Double?

    var body: some View {
        Clock(frozenAt: frozenAt, still: 1.6) { t in
            let pulse = 0.5 - 0.5 * cos(t / 1.035 * 2 * .pi)
            GeometryReader { space in
                let s = min(space.size.width, space.size.height)
                let width = s * 0.071
                ZStack {
                    Circle().inset(by: width / 2).stroke(Theme.deep.mix(with: Theme.glow, by: pulse), lineWidth: width)
                    HStack(spacing: s * 0.075) {
                        ForEach(0..<4, id: \.self) { dot in
                            // Each dot fills a beat after the one before; they all empty and start again.
                            let phase = (t / 2.4 - Double(dot) * 0.11).truncatingRemainder(dividingBy: 1)
                            let filled = phase < 0 ? 0 : ramp(phase, 0, 0.1) * (1 - ramp(phase, 0.75, 0.9))
                            Circle().fill(Theme.glow.opacity(0.3 + 0.7 * Double(filled)))
                                .frame(width: s * 0.085, height: s * 0.085)
                        }
                    }
                }
                .frame(width: s, height: s)
                .frame(width: space.size.width, height: space.size.height)
            }
        }
        .accessibilityLabel("Password")
    }
}

/// The Touch ID mark in a ring, breathing: what to use when there is no camera to look with.
struct TouchIDIcon: View {
    var frozenAt: Double?

    var body: some View {
        Clock(frozenAt: frozenAt, still: 0.3) { t in
            let pulse = 0.5 - 0.5 * cos(t / 1.035 * 2 * .pi)
            GeometryReader { space in
                let s = min(space.size.width, space.size.height)
                let width = s * 0.071
                ZStack {
                    Circle().inset(by: width / 2).stroke(Theme.deep.mix(with: Theme.glow, by: pulse), lineWidth: width)
                    Image(systemName: "touchid")
                        .font(.system(size: s * 0.42, weight: .regular))
                        .foregroundStyle(Theme.deep.mix(with: Theme.glow, by: 0.4 + 0.6 * pulse))
                        .scaleEffect(1 + 0.04 * pulse)
                }
                .frame(width: s, height: s)
                .frame(width: space.size.width, height: space.size.height)
            }
        }
        .accessibilityLabel("Touch ID")
    }
}

/// A padlock whose shackle lifts and snaps shut.
struct LockIcon: View {
    var colour: Color
    var frozenAt: Double?

    var body: some View {
        Clock(frozenAt: frozenAt, still: 0.4) { t in
            let x = t.truncatingRemainder(dividingBy: 2.4)
            let lift = ramp(x, 1.0, 1.3) - ramp(x, 1.75, 1.9)
            let snap = x > 1.9 && x < 2.2 ? sin((x - 1.9) * 2 * .pi * 10) * (2.2 - x) * 12 : 0
            Canvas { context, size in
                let s = min(size.width, size.height)
                let left = (size.width - s) / 2, top = (size.height - s) / 2
                let rise = lift * s * 0.08
                var shackle = Path()
                shackle.move(to: CGPoint(x: left + s * 0.33, y: top + s * 0.52 - rise))
                shackle.addLine(to: CGPoint(x: left + s * 0.33, y: top + s * 0.31 - rise))
                shackle.addArc(center: CGPoint(x: left + s * 0.5, y: top + s * 0.31 - rise), radius: s * 0.17,
                               startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                shackle.addLine(to: CGPoint(x: left + s * 0.67, y: top + s * 0.52 - rise * 0.2))
                context.stroke(shackle, with: .color(colour), style: StrokeStyle(lineWidth: s * 0.09, lineCap: .round))
                context.fill(Path(roundedRect: CGRect(x: left + s * 0.2, y: top + s * 0.50, width: s * 0.6, height: s * 0.44),
                                  cornerRadius: s * 0.1, style: .continuous), with: .color(colour))
            }
            .offset(x: snap)
        }
        .accessibilityLabel("Locked")
    }
}

/// A key giving a turn, as in a lock.
struct KeyIcon: View {
    var frozenAt: Double?

    var body: some View {
        Clock(frozenAt: frozenAt, still: 0) { t in
            let x = t.truncatingRemainder(dividingBy: 2.2)
            let turn = ramp(x, 0.4, 0.8) - ramp(x, 1.35, 1.75)
            Image(systemName: "key.fill")
                .resizable().scaledToFit().padding(.vertical, 4)
                .foregroundStyle(Theme.glow)
                .rotation3DEffect(.degrees(Double(turn) * 70), axis: (x: 0, y: 1, z: 0))
                .rotationEffect(.degrees(Double(turn) * -35))
        }
        .accessibilityLabel("Key")
    }
}

/// Someone who wasn't recognised, with a warning that pops.
struct AttemptsIcon: View {
    var frozenAt: Double?

    var body: some View {
        Clock(frozenAt: frozenAt, still: 1.2) { t in
            let x = t.truncatingRemainder(dividingBy: 2.2)
            let shake = x < 0.5 ? sin(x * 2 * .pi * 6) * (0.5 - x) * 10 : 0
            let pop = 1 + 0.3 * max(0, sin((x - 0.5) / 0.4 * .pi)) * (x > 0.5 && x < 0.9 ? 1 : 0)
            GeometryReader { space in
                let s = min(space.size.width, space.size.height)
                ZStack(alignment: .bottomLeading) {
                    Image(systemName: "person.crop.circle.fill").resizable().foregroundStyle(Theme.glow)
                        .frame(width: s * 0.86, height: s * 0.86).offset(x: s * 0.14, y: -s * 0.1)
                    Image(systemName: "exclamationmark.circle.fill").resizable()
                        .symbolRenderingMode(.palette).foregroundStyle(.black, .white)
                        .frame(width: s * 0.42, height: s * 0.42)
                        .background(Circle().fill(.black).padding(-3))
                        .scaleEffect(pop)
                }
                .frame(width: s, height: s)
                .offset(x: shake)
                .frame(width: space.size.width, height: space.size.height)
            }
        }
        .accessibilityLabel("Unrecognized attempt")
    }
}

/// The icon for a notice, by the symbol the app asks for.
struct NoticeIcon: View {
    var symbol: String
    var frozenAt: Double?

    var body: some View {
        Group {
            switch symbol {
            case "lock.countdown": CountdownLockIcon(frozenAt: frozenAt)
            case "touchid": TouchIDIcon(frozenAt: frozenAt)
            case "password.dots": PasswordIcon(frozenAt: frozenAt)
            case "person.crop.circle.badge.exclamationmark": AttemptsIcon(frozenAt: frozenAt)
            case "key.fill": KeyIcon(frozenAt: frozenAt)
            case "lock.fill": LockIcon(colour: Theme.glow, frozenAt: frozenAt)
            default: Image(systemName: symbol).resizable().scaledToFit().foregroundStyle(Theme.glow)
            }
        }
        // As much of the room as the face fills, so each card has the same space around it.
        .padding(1)
        .scaleEffect(0.87)
    }
}

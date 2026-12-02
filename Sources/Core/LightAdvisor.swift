import CoreGraphics
import Foundation

/// Decides whether the screen should light the user's face, and how much. The question is "can the
/// camera see the face properly?", not "is the room dark?": a Mac gives no reading of the room's
/// light, and the camera's auto-exposure turns a dark room's picture up until its average looks
/// fine. So it watches the picture itself: whether a face is found, how good a picture of it Vision
/// says it is, and how flat the picture is.
///
/// Nothing is judged until the exposure has settled. A face seen well never lights it, and a bright
/// empty room doesn't either. A light that doesn't help is stepped up once, then left alone.
struct LightAdvisor {
    enum Level: Int, Comparable {
        case none, gentle, strong
        static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
    }

    enum Reason: String { case weakFace = "the face picture is poor", dim = "the picture is dim", nothing = "no face can be seen" }

    /// Also light the screen when no face can be found at all (like Pixel's "complete darkness").
    var alsoWhenNothingSeen = false

    /// Frames this soon after the first one are ignored, whatever the exposure says.
    var warmUp: TimeInterval = 0.9
    /// The exposure must have been settled this long. After `giveUp` seconds it is judged anyway.
    var settleFor: TimeInterval = 0.3
    var giveUp: TimeInterval = 2.5
    /// A face picture scoring above this is seen well; below `weakBelow` it is poor. From real
    /// scans: a face that was recognised in a dark room scored 0.16 to 0.69, mostly 0.27 to 0.35,
    /// and frames where nothing could be made out scored 0.00 to 0.07.
    var goodAbove: CGFloat = 0.30
    var weakBelow: CGFloat = 0.15
    /// Brightness and flatness of a picture that is too dim to read well.
    var dimBelow: CGFloat = 0.22
    var flatBelow: CGFloat = 0.08
    var flatDimBelow: CGFloat = 0.35
    /// A picture this dark is dark whatever the exposure is doing, so it doesn't wait for it to settle.
    var veryDimBelow: CGFloat = 0.10
    var veryDimAfter: TimeInterval = 0.5
    var veryDimFor: TimeInterval = 0.3
    /// Trouble must last this long to count...
    var troubleFor: TimeInterval = 0.8
    /// ...no face at all this long, in a room that isn't bright...
    var nothingFor: TimeInterval = 1.5
    var nothingBelow: CGFloat = 0.4
    /// ...and a light that hasn't helped by now is stepped up.
    var escalateAfter: TimeInterval = 1.8

    /// 0 to 1: how hard to push the light in Automatic mode. It rises while the face still can't be read
    /// properly (full in about 3.5 seconds), and holds once it can.
    private(set) var intensity: CGFloat = 0
    var rampPerSecond: CGFloat = 0.28

    /// Carry on from how bright the light had already got, on a retry in the same dark room.
    mutating func start(intensity value: CGFloat) { intensity = min(max(value, 0), 1) }

    private(set) var level = Level.none
    private(set) var reason: Reason?
    private var start: TimeInterval?
    private var settledSince: TimeInterval?
    private var troubleSince: TimeInterval?
    private var veryDimSince: TimeInterval?
    private var nothingSince: TimeInterval?
    private var litAt: TimeInterval?
    private var lastTime: TimeInterval?

    /// The level wanted now. It never goes down within a scan, so the light can't flicker.
    /// `identified` is true once the scan has matched the owner's face: however it looks, it is seen.
    mutating func observe(_ sample: FaceSample, exposureSettled: Bool, identified: Bool = false, at time: TimeInterval) -> Level {
        if start == nil { start = time }
        let began = start ?? time
        let elapsed = max(time - (lastTime ?? time), 0)
        lastTime = time
        var ramped = false
        if exposureSettled { settledSince = settledSince ?? time } else { settledSince = nil }
        let settled = settledSince.map { time - $0 >= settleFor } ?? false

        // Pitch dark: no need to wait for the camera to finish setting its exposure.
        if time - began >= veryDimAfter, sample.brightness < veryDimBelow { veryDimSince = veryDimSince ?? time } else { veryDimSince = nil }
        if let veryDimSince, time - veryDimSince >= veryDimFor, level == .none {
            level = .gentle
            reason = .dim
            litAt = time
        }
        // Pitch dark and lit: keep raising it without waiting for the checks below.
        if level >= .gentle, !identified, sample.brightness < veryDimBelow {
            intensity = min(1, intensity + CGFloat(elapsed) * rampPerSecond)
            ramped = true
        }
        guard time - began >= warmUp, settled || time - began >= giveUp else { return level }

        let seen = sample.faceCount >= 1
        // Without a measured quality, fall back to brightness.
        let wellSeen = identified || (seen && (sample.quality.map { $0 >= goodAbove } ?? (sample.brightness >= dimBelow)))
        let weak = seen && (sample.quality.map { $0 < weakBelow } ?? false)
        let dim = sample.brightness < dimBelow || (sample.contrast < flatBelow && sample.brightness < flatDimBelow)
        let hint = !seen && sample.faceHint
        let nothing = !seen && !hint && sample.brightness < nothingBelow

        let trouble: Reason? = weak ? .weakFace : (hint ? .weakFace : (dim && !wellSeen ? .dim : nil))
        if let trouble { troubleSince = troubleSince ?? time } else { troubleSince = nil }
        if nothing { nothingSince = nothingSince ?? time } else { nothingSince = nil }

        var wanted = Level.none
        var why = reason
        if let trouble, let troubleSince, time - troubleSince >= troubleFor { wanted = .gentle; why = trouble }
        if alsoWhenNothingSeen, let nothingSince, time - nothingSince >= nothingFor { wanted = max(wanted, .gentle); why = why ?? .nothing }
        if wanted > level {
            level = wanted
            reason = why
            litAt = litAt ?? time
        }
        // Lit, and the face is still hard to read: keep raising the light until it can be read.
        if level >= .gentle, !wellSeen, trouble != nil || nothing, !ramped {
            intensity = min(1, intensity + CGFloat(elapsed) * rampPerSecond)
        }
        // Lit, and the face still isn't seen well a moment later: one step brighter, once.
        if level == .gentle, let litAt, time - litAt >= escalateAfter, !wellSeen, trouble != nil || nothing {
            level = .strong
        }
        return level
    }
}

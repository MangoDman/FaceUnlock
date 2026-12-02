#if DEBUG
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// The moving pictures in the README and on the website, drawn frame by frame with the app's own
/// glyph and measurements. Written by `--snapshots <folder>`; `--backdrop <picture>` sets what
/// is behind the screen.
@MainActor
enum Media {
    private static let fps = 25.0

    static func render(to folder: URL) {
        let arguments = CommandLine.arguments
        let backdrop = arguments.firstIndex(of: "--backdrop")
            .flatMap { $0 + 1 < arguments.count ? NSImage(contentsOfFile: arguments[$0 + 1]) : nil }

        for pill in [false, true] {
            // Locked, looking, recognised, held, gone.
            let times = stride(from: 0.0, to: 5.4, by: 1 / fps)
            gif(times.map { image(unlock(at: $0, pill: pill, backdrop: backdrop)) },
                to: folder.appending(path: pill ? "unlock-pill.gif" : "unlock-compact.gif"))
        }
        // The halo that lights a dark room: it fades in a second after the look begins.
        for (name, height) in [("compact", 330.0), ("pill", 330.0), ("notch", 330.0)] {
            let times = stride(from: 0.0, to: 6.0, by: 1 / fps)
            gif(times.map { image(darkRoom(at: $0, style: name, height: height, backdrop: backdrop)) },
                to: folder.appending(path: "halo-\(name).gif"))
            png(image(darkRoom(at: 0.4, style: name, height: height, backdrop: backdrop)), to: folder.appending(path: "halo-\(name)-before.png"))
            png(image(darkRoom(at: 3.0, style: name, height: height, backdrop: backdrop)), to: folder.appending(path: "halo-\(name)-after.png"))
        }
        // Touch ID's tick, and the countdown before the Mac locks itself.
        func card(_ content: some View) -> some View {
            content.frame(width: 300, height: 170).background(Color.black.clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous)))
                .padding(20).background(Color(white: 0.12))
        }
        gif(stride(from: 0.0, to: 2.4, by: 1 / fps).map { t in
            image(card(TouchIDGlyph(frozenAt: t).frame(width: 110, height: 110)))
        }, to: folder.appending(path: "touchid-tick.gif"))
        gif(stride(from: 0.0, to: 2.4, by: 1 / fps).map { t in
            image(card(TouchIDGlyph(frozenAt: t, mark: .password).frame(width: 110, height: 110)))
        }, to: folder.appending(path: "password-tick.gif"))
        gif(stride(from: 0.0, to: 5.6, by: 1 / fps).map { t in
            image(card(VStack(spacing: 8) {
                CountdownLockIcon(time: t).frame(width: 84, height: 84)
                CountdownTitle(frozenAt: t)
            }))
        }, to: folder.appending(path: "locking-countdown.gif"))
        // The light's sizes, for choosing between them: small, medium, large and Automatic at full.
        for (name, scale, level) in [("small", 0.7, nil), ("medium", 1.0, nil), ("large", 1.6, nil), ("automatic-full", 1.0, 1.0)] as [(String, Double, Double?)] {
            png(image(darkRoom(at: 3.0, style: "compact", height: 330, backdrop: backdrop, sizeScale: scale, sizeLevel: level)),
                to: folder.appending(path: "halo-size-\(name).png"))
        }
        for (name, time) in [("anim-1", 1.9), ("anim-2", 3.38), ("anim-3", 4.3), ("anim-4", 4.76)] {
            png(image(unlock(at: time, pill: false, backdrop: backdrop)), to: folder.appending(path: "\(name).png"))
        }
        gif(stride(from: 0.0, to: 8.4, by: 1 / 20).map { time in
            image(InstructionGlyph(frozenAt: time)
                .environment(\.colorScheme, .dark)
                .foregroundStyle(.white)
                .frame(width: 150, height: 150)
                .frame(width: 220, height: 200)
                .background(Color(white: 0.07)))
        }, delay: 1.0 / 20, to: folder.appending(path: "setup.gif"))
    }

    /// The top of a locked screen at one moment of an unlock.
    private static func unlock(at time: Double, pill: Bool, backdrop: NSImage?) -> some View {
        let look = 1.0, recognised = 3.0, leave = recognised + 1.6
        let success = time >= recognised
        let since = success ? time - recognised : nil
        func smooth(_ from: Double, _ length: Double) -> Double {
            let x = min(max((time - from) / length, 0), 1)
            return x * x * (3 - 2 * x)
        }
        let arrived = smooth(look, 0.35), gone = smooth(leave, 0.35)
        let glyph = Canvas { context, size in
            UnlockGlyph.draw(&context, size: size, looking: (success ? recognised : time) - look, since: since)
        }

        return ZStack(alignment: .top) {
            if let backdrop {
                Image(nsImage: backdrop).resizable().scaledToFill().frame(width: 420, height: 150).clipped()
                    .brightness(0.12)
            } else {
                LinearGradient(colors: [Color(red: 0.2, green: 0.22, blue: 0.4), Color(red: 0.06, green: 0.07, blue: 0.14)],
                               startPoint: .top, endPoint: .bottom)
            }
            if pill {
                let shown = arrived * (1 - gone)
                Circle().fill(.black)
                    .frame(width: 120, height: 120)
                    .overlay { glyph.frame(width: FaceLayout.pill, height: FaceLayout.pill) }
                    .shadow(color: .black.opacity(0.35), radius: 12, y: 6)
                    .offset(y: -125 + 137 * shown)
            } else {
                // Beside the camera: the padlock one side, the face the other.
                let open = since.map { $0 >= UnlockGlyph.Beat.joined } ?? false
                let width = 185 + 112 * (1 - gone), height = 32 + 4 * (1 - gone)
                // The corners sweep out into the screen edge while it is open.
                let flare = 8 * (1 - gone)
                IslandShape(radius: 18 - 7 * gone, flare: flare, floating: false)
                    .fill(.black)
                    .frame(width: width + 2 * flare, height: height)
                    .overlay {
                        HStack(spacing: 0) {
                            Image(systemName: open ? "lock.open.fill" : "lock.fill")
                                .font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                                .frame(width: 56)
                            Spacer(minLength: 185)
                            glyph.frame(width: FaceLayout.wing, height: FaceLayout.wing).opacity(arrived).frame(width: 56)
                        }
                        .frame(width: 297)
                        .opacity(1 - gone)
                    }
                    .clipped()
            }
        }
        .frame(width: 420, height: 150, alignment: .top)
        .clipped()
    }

    /// The top of a screen in a dark room, with the halo coming up round the shape.
    private static func darkRoom(at time: Double, style: String, height: CGFloat, backdrop: NSImage?,
                                 sizeScale: Double = 1, sizeLevel: Double? = nil) -> some View {
        let lit = { () -> Double in
            let x = min(max((time - 1.0) / 0.7, 0), 1)
            return x * x * (3 - 2 * x)
        }()
        let glyph = Canvas { context, size in
            UnlockGlyph.draw(&context, size: size, looking: time - 0.3, since: nil)
        }
        let compact = IslandShape(radius: 18, flare: 8, floating: false)
        let notch = IslandShape(radius: 38, flare: 16, floating: false)
        return ZStack(alignment: .top) {
            if let backdrop {
                Image(nsImage: backdrop).resizable().scaledToFill().frame(width: 640, height: height).clipped()
                    .overlay(Color.black.opacity(0.78))
            } else {
                Color(red: 0.02, green: 0.02, blue: 0.04)
            }
            // The light spreading across a pretend 640 x 400 screen, a fifth of its height down.
            if time >= 1.0 {
                LightField(screen: CGSize(width: 640, height: 400),
                           box: style == "pill" ? CGRect(x: 260, y: 14, width: 120, height: 120)
                               : style == "notch" ? CGRect(x: 186, y: -80, width: 268, height: 270)
                               : CGRect(x: 163.5, y: -80, width: 313, height: 116),
                           radius: style == "pill" ? 60 : style == "notch" ? 38 : 18,
                           sizeScale: sizeScale, sizeLevel: sizeLevel, frozenAt: time - 1.0)
                    .frame(width: 640, height: height, alignment: .top)
            }
            switch style {
            case "pill":
                Circle().fill(.black).frame(width: 120, height: 120)
                    .overlay { glyph.frame(width: FaceLayout.pill, height: FaceLayout.pill) }
                    .offset(y: 14)
            case "notch":
                notch.fill(.black).frame(width: 268, height: 190)
                    .overlay(alignment: .top) { glyph.frame(width: FaceLayout.notch, height: FaceLayout.notch).padding(.top, 50) }
            default:
                compact.fill(.black).frame(width: 313, height: 36)
                    .overlay {
                        HStack(spacing: 0) {
                            Image(systemName: "lock.fill").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                                .frame(width: 56)
                            Spacer(minLength: 185)
                            glyph.frame(width: FaceLayout.wing, height: FaceLayout.wing).frame(width: 56)
                        }
                        .frame(width: 297)
                    }
            }
        }
        .frame(width: 640, height: height, alignment: .top)
        .clipped()
    }

    private static func image(_ view: some View) -> CGImage {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        return renderer.cgImage!
    }

    private static func gif(_ frames: [CGImage], delay: Double = 1 / fps, to url: URL) {
        guard let file = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString,
                                                         frames.count, nil) else { return }
        CGImageDestinationSetProperties(file, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        for frame in frames {
            CGImageDestinationAddImage(file, frame, [kCGImagePropertyGIFDictionary:
                [kCGImagePropertyGIFDelayTime: delay, kCGImagePropertyGIFUnclampedDelayTime: delay]] as CFDictionary)
        }
        CGImageDestinationFinalize(file)
    }

    private static func png(_ frame: CGImage, to url: URL) {
        try? NSBitmapImageRep(cgImage: frame).representation(using: .png, properties: [:])?.write(to: url)
    }
}
#endif

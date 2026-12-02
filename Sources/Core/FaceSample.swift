import CoreGraphics
import Foundation

/// What one camera frame says about the face in front of the Mac. Pure data, so the
/// state machines below can be tested without a camera.
struct FaceSample: Equatable {
    var faceCount = 1
    /// Face centre relative to frame centre, in units of frame height.
    var offset = CGSize.zero
    /// Face height / frame height.
    var size: CGFloat = 0.4
    /// Nose offset from the eye midpoint / eye distance. Positive = head turned to the user's left.
    var yaw: CGFloat = 0
    /// Nose height between eyes (0) and mouth (1). Smaller = looking up.
    var pitch: CGFloat = 0.55
    /// Eye height / width, averaged over both eyes.
    var eyeOpenness: CGFloat = 0.3
    /// Mean luminance, 0...1.
    var brightness: CGFloat = 0.5
    /// How far apart the dark and bright parts of the picture are (5th to 95th percentile of
    /// luminance). A dim picture that the camera has turned up is flat.
    var contrast: CGFloat = 0.5
    /// Vision's score for how usable the face picture is (light, blur, covering), 0...1. Nil when
    /// no face was found or it wasn't measured.
    var quality: CGFloat?
    /// A face was found but its features couldn't be read: something is there that the camera
    /// can't make out.
    var faceHint = false
    /// Vision's own head angles in radians. Only their size is used; the direction comes from
    /// `yaw` and `pitch`, whose signs follow directly from where the nose moves.
    var headYaw: CGFloat?
    var headPitch: CGFloat?

    static let none = FaceSample(faceCount: 0)

    /// Too dark to use. A dim face that Vision can still read well enough (its quality score) is
    /// usable: the match, liveness and attention checks still have to pass on it. Where quality
    /// wasn't measured (setup), brightness alone decides.
    var isTooDark: Bool {
        guard let quality else { return brightness < 0.16 }
        return brightness < 0.16 && quality < 0.15
    }
    var isCentred: Bool { abs(offset.width) < 0.22 && abs(offset.height) < 0.2 }
    /// Looking at the Mac with eyes open, closely enough to unlock it. Wider than
    /// `isFacingScreen`, which setup uses to take its straight-on picture.
    var isAttending: Bool { abs(yaw) < 0.3 && pitch > 0.25 && pitch < 0.85 && eyeOpenness > 0.12 }
    /// Roughly facing the screen.
    var isFacingScreen: Bool { abs(yaw) < 0.22 && pitch > 0.3 && pitch < 0.8 }
}

import CoreImage
import AVFoundation
import XCTest
@testable import FaceUnlock

final class PolicyTests: XCTestCase {
    let start = Date(timeIntervalSince1970: 1_000_000)

    func testPasswordRequiredBeforeFirstAuthentication() {
        XCTAssertEqual(UnlockPolicy().passwordRequired(at: start), .afterLaunch)
    }

    func testInactivityWindowCountsFromLock() {
        var policy = UnlockPolicy()
        policy.authenticated(at: start)
        policy.locked(at: start + 3600)
        XCTAssertNil(policy.passwordRequired(at: start + 3600 + 44 * 60))
        XCTAssertEqual(policy.passwordRequired(at: start + 3600 + 45 * 60), .timedOut)
    }

    func testStrictWindowIgnoresFaceUnlocks() {
        var policy = UnlockPolicy()
        policy.window = .strict
        policy.authenticated(at: start)
        policy.locked(at: start + 40 * 60)
        policy.faceUnlocked()
        XCTAssertEqual(policy.passwordRequired(at: start + 46 * 60), .timedOut)
    }

    func testFiveFailuresAndTypingFailureNeedPassword() {
        var policy = UnlockPolicy()
        policy.authenticated(at: start)
        for _ in 0..<5 { policy.faceRejected() }
        XCTAssertEqual(policy.passwordRequired(at: start), .tooManyAttempts)
        policy.authenticated(at: start)
        XCTAssertNil(policy.passwordRequired(at: start))
        policy.typingDidFail()
        XCTAssertEqual(policy.passwordRequired(at: start), .typingFailed)
    }
}

final class LivenessTests: XCTestCase {
    private func verdict(proof: Bool, _ frames: [LivenessFrame]) -> LivenessVerdict {
        var monitor = LivenessMonitor(requiresProof: proof)
        var verdict = LivenessVerdict.undecided
        for (index, frame) in frames.enumerated() { verdict = monitor.observe(frame, at: Double(index) * 0.05) }
        return verdict
    }

    private func still(_ count: Int) -> [LivenessFrame] {
        Array(repeating: LivenessFrame(eyeOpenness: 0.3, noseDepth: 0), count: count)
    }

    func testBlinkProvesLife() {
        let eyes: [CGFloat] = [0.30, 0.31, 0.30, 0.17, 0.12, 0.28, 0.31]
        XCTAssertEqual(verdict(proof: true, eyes.map { LivenessFrame(eyeOpenness: $0) }), .live(.blink))
    }

    func testEyesThatStayShutAreNotABlink() {
        let eyes: [CGFloat] = [0.3, 0.3, 0.3] + Array(repeating: 0.1, count: 20) + [0.3, 0.3]
        XCTAssertEqual(verdict(proof: true, eyes.map { LivenessFrame(eyeOpenness: $0) }), .undecided)
    }

    func testStillFaceNeedsProofOnlyWhenAsked() {
        XCTAssertEqual(verdict(proof: true, still(60)), .undecided)
        XCTAssertEqual(verdict(proof: false, still(2)), .undecided)
        XCTAssertEqual(verdict(proof: false, still(3)), .live(nil))
    }

    func testSpoofSignsOutweighEverything() {
        var framed = still(3)
        for index in framed.indices { framed[index].isFramed = true }
        XCTAssertEqual(verdict(proof: false, framed), .spoof(.frame))
        XCTAssertEqual(verdict(proof: false, framed + still(40)), .spoof(.frame), "it can't be waited out")
        var shiny = still(3)
        for index in shiny.indices { shiny[index].hasGlare = true }
        XCTAssertEqual(verdict(proof: true, shiny), .spoof(.glare))
    }

    /// Eyes, nose tip and mouth in centimetres, +z toward the camera, seen from `distance` away.
    private func nose(yaw degrees: Double, depth: Double, distance: Double = 45) -> CGFloat {
        let angle = degrees * .pi / 180
        func project(_ x: Double, _ y: Double, _ z: Double) -> CGPoint {
            let turnedX = x * cos(angle) + z * sin(angle), turnedZ = z * cos(angle) - x * sin(angle)
            let scale = distance / (distance - turnedZ)
            return CGPoint(x: turnedX * scale, y: y * scale)
        }
        return NoseDepth.measure(leftEye: project(-3.15, 0, 0), rightEye: project(3.15, 0, 0),
                                 nose: project(0, -3.5, 2.8 * depth),
                                 leftMouth: project(-2.5, -7, 0.3 * depth), rightMouth: project(2.5, -7, 0.3 * depth))!
    }

    private func turning(depth: Double, to degrees: Double) -> [LivenessFrame] {
        (0..<40).map { LivenessFrame(eyeOpenness: 0.3, noseDepth: nose(yaw: degrees * sin(Double($0) / 6), depth: depth)) }
    }

    func testTurningHeadShowsDepthButAPictureDoesNot() {
        XCTAssertEqual(verdict(proof: true, turning(depth: 1, to: 9)), .live(.headTurn))
        XCTAssertEqual(verdict(proof: true, turning(depth: 0, to: 30)), .undecided)
    }

    func testAFlatPictureHeldCloseAndTiltedShowsNoDepth() {
        let measures = [-35.0, -15, 0, 15, 35].map { nose(yaw: $0, depth: 0, distance: 22) }
        XCTAssertEqual(measures.max()!, measures.min()!, accuracy: 0.001, "perspective must not look like depth")
    }

    func testTippingAPhotographIsNotABlink() {
        // Eyes and the rest of the face squash together.
        let squash: [CGFloat] = [1, 1, 1, 1, 0.5, 0.45, 1, 1, 1]
        let frames = squash.map { LivenessFrame(eyeOpenness: 0.3 * $0, faceHeight: $0) }
        XCTAssertEqual(verdict(proof: true, frames), .undecided)
    }

    func testTheOddReflectionIsNotASpoof() {
        var frames = still(40)
        for index in [8, 9, 20, 21, 30] { frames[index].hasGlare = true }
        XCTAssertEqual(verdict(proof: false, frames), .live(nil))
    }

    func testOneJumpyFrameIsNotAHeadTurn() {
        var frames = still(30)
        frames[10].noseDepth = 0.3
        frames[20].noseDepth = -0.3
        XCTAssertEqual(verdict(proof: true, frames), .undecided)
    }

    func testOnlyADeviceSizedFrameAroundTheFaceCounts() {
        let face = CGRect(x: 0.4, y: 0.35, width: 0.2, height: 0.3)
        func box(_ r: CGRect) -> [CGPoint] {
            [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY),
             CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)]
        }
        XCTAssertTrue(SpoofSigns.surrounds(box(face.insetBy(dx: -0.05, dy: -0.08)), face: face), "a phone")
        XCTAssertFalse(SpoofSigns.surrounds(box(CGRect(x: 0, y: 0, width: 1, height: 1)), face: face), "a wall")
        XCTAssertFalse(SpoofSigns.surrounds(box(face.offsetBy(dx: 0.12, dy: 0)), face: face), "a shelf cutting across")
    }

    func testGlareNeedsOneLargePatch() {
        let context = CIContext(options: [.workingColorSpace: NSNull()])
        let whole = CGRect(x: 0, y: 0, width: 400, height: 400)
        let skin = CIImage(color: CIColor(red: 0.7, green: 0.5, blue: 0.4)).cropped(to: whole)
        let face = CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5)
        func shine(_ side: CGFloat) -> CIImage {
            CIImage(color: .white).cropped(to: CGRect(x: 180, y: 140, width: side, height: side)).composited(over: skin)
        }
        XCTAssertFalse(SpoofSigns.hasGlare(skin, face: face, context: context))
        XCTAssertFalse(SpoofSigns.hasGlare(shine(10), face: face, context: context), "a small speck")
        XCTAssertTrue(SpoofSigns.hasGlare(shine(60), face: face, context: context))
        XCTAssertEqual(SpoofSigns.largestPatch([true, false, true, true], width: 2), 3)
    }
}

final class EnrollmentTests: XCTestCase {
    private var machine = EnrollmentMachine()
    private var time = 0.0

    @discardableResult
    private func feed(_ sample: FaceSample, seconds: Double = 1.2) -> Int {
        var captures = 0
        for _ in 0..<Int(seconds * 10) {
            if machine.process(sample, at: time) { captures += 1 }
            time += 0.1
        }
        return captures
    }

    func testFullScanCapturesSixTemplates() {
        var captures = feed(FaceSample())
        XCTAssertEqual(machine.phase, .turning)
        for sample in [FaceSample(yaw: 0.35), FaceSample(yaw: -0.35), FaceSample(pitch: 0.43), FaceSample(pitch: 0.68)] {
            captures += feed(sample, seconds: 0.6)
        }
        XCTAssertEqual(machine.phase, .lookStraight)
        captures += feed(FaceSample())
        XCTAssertEqual(machine.phase, .complete)
        XCTAssertEqual(captures, 6)
    }

    func testTurningTooFarWarnsAndCapturesNothing() {
        feed(FaceSample())
        XCTAssertEqual(feed(FaceSample(yaw: 1.1)), 0)
        XCTAssertEqual(machine.guidance, .turnedTooFar)
    }

    /// From a real scan that never finished: the nose measurement swung ±0.25 while the head
    /// angles showed the person facing the camera.
    func testJumpingNoseWithSteadyHeadAnglesStillFinishes() {
        func at(_ nose: CGFloat, _ yaw: CGFloat, _ pitch: CGFloat) -> FaceSample {
            FaceSample(yaw: nose, headYaw: yaw, headPitch: pitch)
        }
        // Straight ahead, with the nose reading well to one side.
        feed(at(-0.26, -0.07, 0.23), seconds: 0.8)
        XCTAssertEqual(machine.phase, .turning)
        // A jumping nose alone is not a turn.
        for _ in 0..<5 {
            feed(at(0.24, 0.01, 0.2), seconds: 0.3)
            feed(at(-0.26, -0.03, 0.22), seconds: 0.3)
        }
        XCTAssertTrue(machine.captured.isEmpty)
        feed(at(0.5, 0.36, 0.2), seconds: 0.5)
        feed(at(-0.63, -0.83, 0.13), seconds: 0.5)
        feed(at(-0.3, -0.05, -0.39), seconds: 0.5)
        feed(at(-0.07, -0.03, 0.55), seconds: 0.5)
        XCTAssertEqual(machine.phase, .lookStraight)
        // Back to facing the camera, not to the same nose reading.
        feed(at(0.23, 0.02, 0.18), seconds: 0.8)
        XCTAssertEqual(machine.phase, .complete)
    }

    func testTheLastStepNeverStaysStuck() {
        feed(FaceSample())
        for sample in [FaceSample(yaw: 0.35), FaceSample(yaw: -0.35), FaceSample(pitch: 0.43), FaceSample(pitch: 0.68)] {
            feed(sample, seconds: 0.6)
        }
        XCTAssertEqual(machine.phase, .lookStraight)
        feed(FaceSample(yaw: 0.5), seconds: EnrollmentMachine.longestFinish + 0.5)
        XCTAssertEqual(machine.phase, .complete)
    }

    func testOneStrayFrameDoesNotRestartTheStart() {
        let ahead = FaceSample(headYaw: 0, headPitch: 0.2), away = FaceSample(headYaw: 0.6, headPitch: 0.2)
        feed(ahead, seconds: 0.3)
        feed(away, seconds: 0.1)
        feed(ahead, seconds: 0.3)
        XCTAssertEqual(machine.phase, .turning)
    }

    func testLosingTheFaceSaysWhichKindOfLoss() {
        feed(FaceSample.none)
        XCTAssertEqual(machine.guidance, .noFace)
        feed(FaceSample())
        XCTAssertEqual(machine.phase, .turning)
        XCTAssertEqual(feed(FaceSample.none), 0)
        XCTAssertEqual(machine.guidance, .outOfView)
        XCTAssertEqual(machine.guidance.title, "Face Out of View")
    }

    /// A person who barely moves their nose but clearly turns (Vision's angle) must still progress.
    func testSmallNoseShiftWithClearHeadAngleCounts() {
        feed(FaceSample(headYaw: 0, headPitch: 0))
        feed(FaceSample(yaw: 0.07, headYaw: 0.4, headPitch: 0), seconds: 0.6)
        XCTAssertEqual(machine.captured, [.left])
        feed(FaceSample(yaw: -0.07, headYaw: -0.4, headPitch: 0), seconds: 0.6)
        feed(FaceSample(pitch: 0.525, headYaw: 0, headPitch: 0.25), seconds: 0.6)
        feed(FaceSample(pitch: 0.575, headYaw: 0, headPitch: -0.25), seconds: 0.6)
        XCTAssertEqual(machine.phase, .lookStraight)
    }

    func testModestTurnsCount() {
        feed(FaceSample())
        feed(FaceSample(yaw: 0.15), seconds: 0.6)
        feed(FaceSample(pitch: 0.48), seconds: 0.6)
        XCTAssertEqual(machine.captured, [.left, .up])
    }

    func testHoldingStillCapturesNothing() {
        feed(FaceSample(headYaw: 0, headPitch: 0))
        XCTAssertEqual(feed(FaceSample(yaw: 0.02, pitch: 0.56, headYaw: 0.05, headPitch: 0.03), seconds: 3), 0)
    }

    func testWithoutHeadTurns() {
        machine = EnrollmentMachine(requiresHeadTurns: false)
        feed(FaceSample())
        feed(FaceSample())
        XCTAssertEqual(machine.phase, .complete)
    }

    func testDarkRoomDoesNotAdvance() {
        XCTAssertEqual(feed(FaceSample(brightness: 0.05)), 0)
        XCTAssertEqual(machine.guidance, .tooDark)
    }
}

final class ScannerTests: XCTestCase {
    private typealias Frame = (similarity: Float?, liveness: UnlockScanner.Liveness)
    private let box = CGRect(x: 0.4, y: 0.4, width: 0.25, height: 0.4)

    private func run(_ frames: [Frame], sample: FaceSample = FaceSample()) -> UnlockScanner.Outcome {
        var scanner = UnlockScanner()
        var outcome = UnlockScanner.Outcome.scanning
        for (index, frame) in frames.enumerated() {
            outcome = scanner.process(frame.similarity == nil ? .none : sample, box: box,
                                      similarity: frame.similarity, liveness: frame.liveness, at: Double(index) * 0.1)
            if outcome != .scanning { break }
        }
        return outcome
    }

    func testMatchWithoutAttentionIsNotCountedAsAStranger() {
        let away = FaceSample(yaw: 0.5)
        XCTAssertEqual(run(Array(repeating: (0.8, .confirmed), count: 100), sample: away), .notAttentive)
    }

    func testNobodyThereEndsTheLookEarly() {
        // 60 frames is 6 s: well before the 8 s limit, but past the 3 s grace.
        XCTAssertEqual(run(Array(repeating: (nil, .pending), count: 60)), .noFace)
        XCTAssertEqual(run(Array(repeating: (nil, .pending), count: 20)), .scanning)
    }

    func testOwnerWithProofOfLifeUnlocks() {
        XCTAssertEqual(run([(0.8, .confirmed), (0.8, .confirmed)]), .recognized)
    }

    func testBlinkThatBreaksTheMatchStillUnlocks() {
        // Eyes closing drops similarity for a couple of frames; this used to reset everything.
        XCTAssertEqual(run([(0.8, .pending), (0.8, .pending), (0.4, .pending), (0.35, .confirmed),
                            (0.8, .confirmed), (0.8, .confirmed)]), .recognized)
    }

    func testOwnerWithoutProofOfLifeIsNotPenalised() {
        XCTAssertEqual(run(Array(repeating: (0.8, .pending), count: 100)), .noLiveness)
    }

    func testStrangerIsRejectedEvenIfLive() {
        XCTAssertEqual(run(Array(repeating: (0.3, .confirmed), count: 100)), .notRecognized)
    }

    func testSpoofOverridesAMatch() {
        XCTAssertEqual(run([(0.9, .confirmed), (0.9, .denied)]), .spoof)
    }

    func testEmptyRoom() {
        XCTAssertEqual(run(Array(repeating: (nil, .pending), count: 100)), .noFace)
    }

    func testLookingAwayDoesNotCountWithAttention() {
        XCTAssertNotEqual(run(Array(repeating: (0.9, .confirmed), count: 100), sample: FaceSample(yaw: 0.5)), .recognized)
    }

    private func scan(_ rules: UnlockScanner.Rules, yaws: [CGFloat], model: Float? = nil, faces: Int = 1) -> UnlockScanner.Outcome {
        var scanner = UnlockScanner(rules: rules)
        var outcome = UnlockScanner.Outcome.scanning
        for (index, yaw) in yaws.enumerated() {
            outcome = scanner.process(FaceSample(faceCount: faces, yaw: yaw), box: box, similarity: 0.8,
                                      liveness: .confirmed, modelScore: model, at: Double(index) * 0.1)
            if outcome != .scanning { break }
        }
        return outcome
    }

    func testChallengeNeedsTheRequestedTurn() {
        let rules = UnlockScanner.Rules(challenge: .left)
        XCTAssertEqual(scan(rules, yaws: [0, 0, 0, 0.3, 0, 0, 0]), .recognized)
        // A recording turning the other way, or not at all, never passes.
        XCTAssertEqual(scan(rules, yaws: [0, 0, -0.3] + Array(repeating: 0, count: 80)), .noLiveness)
    }

    /// Feeds Vision's head angle, positive toward the user's left.
    private func scan(_ rules: UnlockScanner.Rules, heads: [CGFloat]) -> UnlockScanner.Outcome {
        var scanner = UnlockScanner(rules: rules)
        var outcome = UnlockScanner.Outcome.scanning
        for (index, head) in heads.enumerated() {
            var sample = FaceSample()
            sample.headYaw = head
            outcome = scanner.process(sample, box: box, similarity: 0.8, liveness: .confirmed, at: Double(index) * 0.1)
            if outcome != .scanning { break }
        }
        return outcome
    }

    func testAskedLeftOnlyTheUsersLeftPasses() {
        let rules = UnlockScanner.Rules(challenge: .left)
        // Measured on a real camera: turning to your own left reads +0.7, your own right -0.85.
        XCTAssertEqual(scan(rules, heads: [0, 0, 0, 0.3, 0.7, 0.7]), .recognized)
        XCTAssertEqual(scan(rules, heads: [0, 0, 0, -0.3, -0.85, -0.85] + Array(repeating: -0.85, count: 80)), .noLiveness)
    }

    func testAskedRightOnlyTheUsersRightPasses() {
        let rules = UnlockScanner.Rules(challenge: .right)
        XCTAssertEqual(scan(rules, heads: [0, 0, 0, -0.3, -0.85, -0.85]), .recognized)
        XCTAssertEqual(scan(rules, heads: [0, 0, 0, 0.3, 0.7, 0.7] + Array(repeating: 0.7, count: 80)), .noLiveness)
    }

    func testComingBackFromTheOtherSideIsNotATurn() {
        // Turned to the right when asked for the left, then back to the middle: not the left.
        let rules = UnlockScanner.Rules(challenge: .left)
        let backToMiddle: [CGFloat] = [-0.7, -0.7, -0.7, -0.4, -0.1, 0, 0, 0] + Array(repeating: 0, count: 80)
        XCTAssertEqual(scan(rules, heads: [0, 0] + backToMiddle), .noLiveness)
    }

    func testStillTurnedWhenAskedHasToComeBackThenGo() {
        // Already turned left when asked: staying there isn't enough, going back and then left again is.
        let rules = UnlockScanner.Rules(challenge: .left)
        XCTAssertEqual(scan(rules, heads: [0, 0, 0.6, 0.6, 0.6, 0.6, 0.6, 0.6]), .scanning)
        XCTAssertEqual(scan(rules, heads: [0, 0, 0.6, 0.6, 0.3, 0.05, 0, 0.5, 0.5, 0.5, 0.5]), .recognized)
    }

    func testSpoofModelBlocksAndPasses() {
        let rules = UnlockScanner.Rules(usesSpoofModel: true)
        XCTAssertEqual(scan(rules, yaws: Array(repeating: 0, count: 20), model: -4), .spoof)
        XCTAssertEqual(scan(rules, yaws: Array(repeating: 0, count: 20), model: 3), .recognized)
        XCTAssertEqual(scan(rules, yaws: Array(repeating: 0, count: 100), model: -0.5), .noLiveness)
    }

    func testRequiresBeingAlone() {
        XCTAssertEqual(scan(.init(requiresSolitude: true), yaws: Array(repeating: 0, count: 10), faces: 2), .notAlone)
    }

    func testSwappedFaceRestartsLiveness() {
        var scanner = UnlockScanner()
        _ = scanner.process(FaceSample(), box: box, similarity: 0.8, liveness: .confirmed, at: 0)
        _ = scanner.process(FaceSample(), box: box.offsetBy(dx: 0.35, dy: 0), similarity: 0.8, liveness: .confirmed, at: 0.1)
        XCTAssertTrue(scanner.faceChanged)
        XCTAssertEqual(scanner.matches, 1)
    }
}

final class PipelineTests: XCTestCase {
    /// Upright, unmirrored, right colours, and centred on the face: top red, bottom blue, left green.
    func testSpoofModelInputOrientation() throws {
        try XCTSkipIf(!AppModel.hasSpoofModel, "This build has no anti-spoofing model")
        let detector = try SpoofDetector()
        func block(_ colour: CIColor, _ rect: CGRect) -> CIImage { CIImage(color: colour).cropped(to: rect) }
        // Core Image's origin is bottom-left, as Vision's is.
        let picture = block(.red, CGRect(x: 0, y: 240, width: 640, height: 240))
            .composited(over: block(.blue, CGRect(x: 0, y: 0, width: 640, height: 240)))
        let marked = block(.green, CGRect(x: 200, y: 180, width: 40, height: 120)).composited(over: picture)
        let buffer = try XCTUnwrap(detector.input(marked, face: CGRect(x: 0.35, y: 0.3, width: 0.3, height: 0.4)))
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let base = try XCTUnwrap(CVPixelBufferGetBaseAddress(buffer)).assumingMemoryBound(to: UInt8.self)
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        func rgb(_ x: Int, _ y: Int) -> [Int] {
            let p = y * stride + x * 4
            return [Int(base[p + 2]), Int(base[p + 1]), Int(base[p])]
        }
        XCTAssertGreaterThan(rgb(64, 10)[0], 200, "red should be at the top")
        XCTAssertGreaterThan(rgb(64, 118)[2], 200, "blue should be at the bottom")
        // The face square spans x 176...464, so the green mark (200...240) sits on the left.
        XCTAssertGreaterThan(rgb(18, 64)[1], 100, "green should be on the left")
    }

    func testBundledSpoofModelRuns() throws {
        try XCTSkipIf(!AppModel.hasSpoofModel, "This build has no anti-spoofing model")
        let detector = try SpoofDetector()
        let image = CIImage(color: CIColor(red: 0.6, green: 0.4, blue: 0.3)).cropped(to: CGRect(x: 0, y: 0, width: 640, height: 480))
        XCTAssertNotNil(detector.score(image, face: CGRect(x: 0.35, y: 0.25, width: 0.3, height: 0.5)))
    }

    func testSimilarityTransformRecoversTemplate() throws {
        let move = CGAffineTransform(translationX: 300, y: 120).rotated(by: 0.3).scaledBy(x: 4, y: 4)
        let source = FaceMath.template.map { $0.applying(move) }
        let back = try XCTUnwrap(FaceMath.similarityTransform(from: source, to: FaceMath.template))
        for (point, expected) in zip(source, FaceMath.template) {
            XCTAssertEqual(point.applying(back).x, expected.x, accuracy: 0.001)
            XCTAssertEqual(point.applying(back).y, expected.y, accuracy: 0.001)
        }
    }

    func testBundledModelProducesStableUnitVectors() throws {
        let embedder = try FaceEmbedder()
        let image = CIImage(color: CIColor(red: 0.6, green: 0.4, blue: 0.3)).cropped(to: CGRect(x: 0, y: 0, width: 112, height: 112))
        let a = try XCTUnwrap(embedder.embedding(forAligned: image))
        let b = try XCTUnwrap(embedder.embedding(forAligned: image))
        XCTAssertEqual(a.count, 128)
        XCTAssertEqual(FaceMath.similarity(a, b), 1, accuracy: 0.001)
    }

    /// A unit vector whose similarity to `axis(0)` is `similarity`; `other` picks the direction it leans.
    private func near(_ similarity: Float, other: Int = 1) -> [Float] {
        var v = [Float](repeating: 0, count: 16)
        v[0] = similarity
        v[other] = (1 - similarity * similarity).squareRoot()
        return v
    }

    private var enrolled: TemplateStore.Enrollment { .init(primary: [near(1)]) }
    private let day: TimeInterval = 24 * 60 * 60

    func testPasswordVouchesForANearMissButNotAStranger() {
        var face = enrolled
        XCTAssertFalse(face.learn(near(0.3), proof: .password, at: .now))
        XCTAssertFalse(face.learn(near(0.5), proof: .password, at: .now), "a lookalike's score")
        XCTAssertTrue(face.learn(near(0.53), proof: .password, at: .now))
        XCTAssertEqual(face.updates.count, 1)
        XCTAssertEqual(face.primary, [near(1)], "the setup scan is never altered")
    }

    func testFaceUnlockOnlyLearnsWhatTheSetupScanAccepts() {
        var face = enrolled
        XCTAssertFalse(face.learn(near(0.5), proof: .faceMatch(threshold: 0.55), at: .now))
        XCTAssertTrue(face.learn(near(0.7), proof: .faceMatch(threshold: 0.55), at: .now))
        XCTAssertFalse(face.learn(near(0.7), proof: .faceMatch(threshold: 0.55), at: .now), "nothing new")
    }

    func testUpdatesCannotDriftFromTheSetupScan() {
        var face = enrolled
        XCTAssertTrue(face.learn(near(0.55), proof: .password, at: .now))
        // Close to the update, too far from the setup scan.
        var drifted = near(0.45)
        drifted = FaceMath.normalized(drifted)
        XCTAssertGreaterThan(FaceMath.similarity(drifted, face.updates[0].vector), 0.9)
        XCTAssertFalse(face.learn(drifted, proof: .password, at: .now))
    }

    func testStalestUpdateMakesRoom() {
        var face = enrolled
        let start = Date(timeIntervalSince1970: 0)
        for index in 1...9 {
            XCTAssertTrue(face.learn(near(0.6, other: index), proof: .password,
                                     at: start.addingTimeInterval(Double(index))))
        }
        XCTAssertEqual(face.updates.count, FaceAdaptation.capacity)
        XCTAssertFalse(face.updates.contains { $0.vector == near(0.6, other: 1) })
    }

    func testUnusedAndWornOutUpdatesExpire() {
        var face = enrolled
        let start = Date(timeIntervalSince1970: 0)
        XCTAssertTrue(face.learn(near(0.6), proof: .password, at: start))
        face.recordMatch(near(0.6), at: start.addingTimeInterval(20 * day))
        XCTAssertEqual(face.updates.first?.uses, 1)
        face.expireUpdates(at: start.addingTimeInterval(40 * day))
        XCTAssertEqual(face.updates.count, 1, "matching kept it alive")
        face.expireUpdates(at: start.addingTimeInterval(51 * day))
        XCTAssertTrue(face.updates.isEmpty)

        XCTAssertTrue(face.learn(near(0.6), proof: .password, at: start))
        for _ in 0..<FaceAdaptation.maximumUses { face.recordMatch(near(0.6), at: start) }
        face.expireUpdates(at: start)
        XCTAssertTrue(face.updates.isEmpty)
    }

    func testFaceDataSavedBeforeUpdatesStillOpens() throws {
        let old = Data(#"{"primary":[[1,0]],"alternate":[]}"#.utf8)
        let face = try JSONDecoder().decode(TemplateStore.Enrollment.self, from: old)
        XCTAssertEqual(face.primary, [[1, 0]])
        XCTAssertTrue(face.updates.isEmpty)
    }

    func testTimeLimitAndAttemptLimitCanBeChanged() {
        let start = Date(timeIntervalSince1970: 1000)
        var policy = UnlockPolicy()
        XCTAssertEqual(UnlockPolicy.timeLimits[UnlockPolicy.timeLimits.count / 2], UnlockPolicy.defaultTimeLimit)
        policy.timeout = 5 * 60
        policy.maximumFailures = 3
        policy.authenticated(at: start)
        policy.locked(at: start)
        XCTAssertNil(policy.passwordRequired(at: start + 299))
        XCTAssertEqual(policy.passwordRequired(at: start + 300), .timedOut)
        for _ in 0..<3 { policy.faceRejected() }
        XCTAssertEqual(policy.passwordRequired(at: start), .tooManyAttempts)
    }

    func testAppearancesAreStoredSeparatelyAndAllMatched() throws {
        var face = TemplateStore.Enrollment(primary: [[1, 0]])
        face[.glasses] = [[0, 1]]
        face[.hat] = [[1, 1]]
        XCTAssertEqual(face.all.count, 3)
        let reopened = try JSONDecoder().decode(TemplateStore.Enrollment.self, from: JSONEncoder().encode(face))
        XCTAssertEqual(reopened, face)
        face[.glasses] = []
        face[.hat] = []
        XCTAssertNil(face.extras)
        XCTAssertEqual(face.all, [[1, 0]])
    }

    @MainActor func testNothingStaysOnScreenAfterLeavingTheLockScreen() async throws {
        let notch = NotchPresenter()
        notch.arm {}
        let began = Date.now
        await notch.showSuccess()
        XCTAssertGreaterThanOrEqual(Date.now.timeIntervalSince(began), 0.9, "the tick must be seen before unlocking")
        XCTAssertEqual(notch.state.phase, .success(nil))
        notch.collapse()
        notch.leaveLockScreen()
        // Long enough for any delayed callback to bring it back.
        try await Task.sleep(for: .seconds(1.2))
        XCTAssertEqual(notch.state.phase, .closed)
        XCTAssertFalse(notch.isOnScreen)
    }

    func testEverySoundEffectIsBundled() throws {
        // The sounds are reserved and not in the repository, so builds from it have none.
        try XCTSkipIf(SoundEffect.allCases.allSatisfy { $0.url == nil }, "This build has no sound effects")
        for effect in SoundEffect.allCases {
            let url = try XCTUnwrap(effect.url, "\(effect.rawValue).wav is missing")
            let player = try AVAudioPlayer(contentsOf: url)
            XCTAssertLessThan(player.duration, 4, "\(effect.rawValue) is too long for an effect")
            XCTAssertEqual(player.numberOfChannels, 2)
        }
    }

    @MainActor func testTheNotchChoosesTheSoundForWhatItShows() {
        XCTAssertEqual(NotchPresenter.sound(for: .scanning, after: .closed), .open)
        XCTAssertEqual(NotchPresenter.sound(for: .success(nil), after: .scanning), .unlock)
        XCTAssertEqual(NotchPresenter.sound(for: .failure("No"), after: .scanning), .failure)
        XCTAssertNil(NotchPresenter.sound(for: .scanning, after: .scanning))
        XCTAssertNil(NotchPresenter.sound(for: .closed, after: .success(nil)))
    }

    @MainActor func testTheNotchRestsAsAPadlockBesideTheCamera() {
        let state = NotchState()
        state.screen = .notch
        state.notch = CGSize(width: 185, height: 32)
        XCTAssertEqual(state.style, .compact, "as iPhone Duo shows it")
        state.phase = .locked
        XCTAssertFalse(state.isShut)
        XCTAssertEqual(state.size, CGSize(width: 185 + 2 * NotchState.wing, height: 36))
        state.preference = .expanded
        XCTAssertTrue(state.isShut, "the other styles stay out of sight until there is something to show")
        state.screen = .plain
        state.preference = .automatic
        XCTAssertEqual(state.style, .drop)
        XCTAssertNil(NotchPresenter.sound(for: .locked, after: .success(nil)))
    }

    @MainActor func testMessagesKeepRoomBelowAndSuccessReplacesNothing() {
        let state = NotchState()
        state.screen = .notch
        state.notch = CGSize(width: 185, height: 32)
        state.preference = .compact
        state.phase = .failure("Face Not Recognized")
        // The words' block starts 6 points under the camera and is 92 tall.
        XCTAssertGreaterThanOrEqual(state.size.height - (state.notch.height + 6 + 92), 16)
        state.phase = .scanning
        let looking = state.contentID
        state.phase = .hint("Turn Your Head Left")
        XCTAssertEqual(state.contentID, looking, "being asked to turn keeps the same face")
        state.phase = .success(nil)
        XCTAssertEqual(state.contentID, looking, "the face turns into the tick in place")
    }

    func testOnlyARealLockAndUnlockCount() {
        var screen = LockTracker()
        XCTAssertFalse(screen.unlockNotice(screenIsLocked: false), "a made-up unlock while in use")
        XCTAssertFalse(screen.lockNotice(screenIsLocked: false), "a made-up lock")
        XCTAssertFalse(screen.unlockNotice(screenIsLocked: false), "the pair, made up")
        XCTAssertTrue(screen.lockNotice(screenIsLocked: true))
        XCTAssertFalse(screen.unlockNotice(screenIsLocked: true), "a made-up unlock while locked")
        XCTAssertTrue(screen.unlockNotice(screenIsLocked: false))
        XCTAssertFalse(screen.unlockNotice(screenIsLocked: false), "twice")
    }

    func testLoweringAnyProtectionIsNoticed() {
        let normal = SecuritySettings()
        let changes: [(inout SecuritySettings) -> Void] = [
            { $0.protection = .standard }, { $0.requiresAttention = false }, { $0.timeLimit = 180 },
        ]
        for change in changes {
            var weaker = normal
            change(&weaker)
            XCTAssertTrue(weaker.isWeaker(than: normal))
            XCTAssertFalse(normal.isWeaker(than: weaker))
            XCTAssertEqual(normal.tightened(with: weaker), normal, "a tampered file can't lower anything")
        }
        var strict = normal
        strict.protection = .maximum
        strict.failureLimit = 3
        XCTAssertFalse(strict.isWeaker(than: normal))
        XCTAssertEqual(normal.tightened(with: strict), strict)
    }

    func testRecognitionIsRememberedEvenIfTheFaceThenLeaves() {
        var scanner = UnlockScanner(rules: .init(challenge: .left))
        for index in 0..<4 {
            _ = scanner.process(FaceSample(), box: nil, similarity: 0.8, liveness: .confirmed, at: Double(index) * 0.1)
        }
        for index in 4..<20 {
            _ = scanner.process(.none, box: nil, similarity: nil, liveness: .pending, at: Double(index) * 0.1)
        }
        XCTAssertTrue(scanner.reachedIdentity, "taking the recording away doesn't undo the attempt")
    }

    func testTestsNeverTouchTheRealKeychain() {
        XCTAssertEqual(Keychain.lookup("login-password"), .refused)
        XCTAssertFalse(Keychain.write(Data(), account: "login-password"))
        XCTAssertNil(PasswordVault.load())
    }

    func testGuideShowsTheFirstThingStillMissing() {
        func step(keychain: Bool = false, camera: Bool = true, face: Bool = true, password: Bool = true,
                  accessibility: Bool = true, enabled: Bool = true, confirm: Bool = false) -> GuideStep {
            .current(keychainNeeded: keychain, camera: camera, face: face, password: password,
                     accessibility: accessibility, enabled: enabled, confirmationNeeded: confirm)
        }
        XCTAssertEqual(step(camera: false, face: false, password: false, accessibility: false, enabled: false), .camera)
        XCTAssertEqual(step(face: false, password: false), .face)
        XCTAssertEqual(step(password: false, accessibility: false), .password)
        XCTAssertEqual(step(accessibility: false, enabled: false), .accessibility)
        XCTAssertEqual(step(enabled: false), .turnOn)
        XCTAssertEqual(step(confirm: true), .confirm)
        XCTAssertEqual(step(), .done)
        XCTAssertEqual(step(keychain: true, camera: false), .keychain)
    }

    func testGuidePagesRunFromWelcomeToTryingIt() {
        XCTAssertEqual(GuidePage.welcome.next, .setup)
        XCTAssertNil(GuidePage.welcome.previous)
        XCTAssertEqual(GuidePage.setup.next, .duration)
        XCTAssertEqual(GuidePage.settings.next, .howItWorks)
        XCTAssertEqual(GuidePage.howItWorks.next, .tryIt)
        XCTAssertEqual(GuidePage.tryIt.next, .allSet)
        XCTAssertNil(GuidePage.allSet.next)
    }

    func testGuidePartsRunInOrderAndCoverEveryScreen() {
        let order = GuidePage.allCases.compactMap { $0.chapter?.number }
        XCTAssertEqual(order, order.sorted(), "a part is never left and returned to")
        XCTAssertEqual(order.count, GuidePage.allCases.count - 1, "only the welcome has no part")
        XCTAssertEqual(GuidePage.Chapter.allCases.map(\.rawValue), ["Set Up", "Your Choices", "Get to Know It", "Try It"])
    }
}

final class WakeGateTests: XCTestCase {
    func testOneWakeCountsOnce() {
        var gate = WakeGate()
        XCTAssertEqual(gate.check(displayIsOn: true, lidIsClosed: false, at: 100), .accepted)
        XCTAssertEqual(gate.check(displayIsOn: true, lidIsClosed: false, at: 100.4), .repeatOfLastWake)
        XCTAssertEqual(gate.check(displayIsOn: true, lidIsClosed: false, at: 101.9), .repeatOfLastWake)
        XCTAssertEqual(gate.check(displayIsOn: true, lidIsClosed: false, at: 103), .accepted)
    }

    func testDarkWakesAndShutLidsNeverCount() {
        var gate = WakeGate()
        XCTAssertEqual(gate.check(displayIsOn: false, lidIsClosed: false, at: 10), .displayOff)
        XCTAssertEqual(gate.check(displayIsOn: true, lidIsClosed: true, at: 11), .lidClosed)
        // Ignored notices don't use up the real one that follows.
        XCTAssertEqual(gate.check(displayIsOn: true, lidIsClosed: false, at: 11.2), .accepted)
    }
}

final class PasswordAgeTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 2_000_000)

    func testPasswordIsNeededAfterTheCapEvenWithDailyFaceUnlocks() {
        var policy = UnlockPolicy()
        policy.maximumAge = 3 * 86_400
        policy.authenticated(at: start)
        policy.faceUnlocked()
        XCTAssertNil(policy.passwordRequired(at: start.addingTimeInterval(2 * 86_400)))
        XCTAssertEqual(policy.passwordRequired(at: start.addingTimeInterval(3 * 86_400 + 1)), .tooLong)
        policy.authenticated(at: start.addingTimeInterval(3 * 86_400 + 5))
        XCTAssertNil(policy.passwordRequired(at: start.addingTimeInterval(3 * 86_400 + 60)))
    }

    func testNoCapByDefault() {
        var policy = UnlockPolicy()
        policy.authenticated(at: start)
        XCTAssertNil(policy.passwordRequired(at: start.addingTimeInterval(400 * 86_400)))
    }

    func testNeverIsTheWeakestChoice() {
        var never = SecuritySettings(), week = SecuritySettings()
        week.passwordDays = 7
        XCTAssertTrue(never.isWeaker(than: week))
        XCTAssertFalse(week.isWeaker(than: never))
        never.passwordDays = 0
        XCTAssertEqual(never.tightened(with: week).passwordDays, 7)
        XCTAssertEqual(SecuritySettings().tightened(with: SecuritySettings()).passwordDays, 0)
    }

    func testSettingsSavedBeforeTheCapStillLoad() throws {
        let old = #"{"timeLimit":30,"failureLimit":4}"#.data(using: .utf8)!
        let loaded = try JSONDecoder().decode(SecuritySettings.self, from: old)
        XCTAssertEqual(loaded.timeLimit, 30)
        XCTAssertEqual(loaded.passwordDays, 0)
    }
}

final class DarkFaceTests: XCTestCase {
    func testADimFaceVisionCanStillReadIsUsable() {
        var sample = FaceSample(faceCount: 1, brightness: 0.05)
        sample.quality = 0.27
        XCTAssertFalse(sample.isTooDark)
    }

    func testABlackFrameIsTooDark() {
        var sample = FaceSample(faceCount: 1, brightness: 0.02)
        sample.quality = 0.04
        XCTAssertTrue(sample.isTooDark)
    }

    func testWithoutAQualityScoreBrightnessDecides() {
        XCTAssertTrue(FaceSample(faceCount: 1, brightness: 0.1).isTooDark)
        XCTAssertFalse(FaceSample(faceCount: 1, brightness: 0.3).isTooDark)
    }
}

final class UnlockMethodTests: XCTestCase {
    func testSeveralKeysJustBeforeIsAPassword() {
        XCTAssertEqual(UnlockMethod.guess(byFace: false, keyboardIdle: 0.4, keysTyped: 9), .password)
    }

    func testNoTypingIsTouchID() {
        XCTAssertEqual(UnlockMethod.guess(byFace: false, keyboardIdle: 6, keysTyped: 0), .touchID)
    }

    func testOnePressToWakeTheScreenBeforeTouchIDIsStillTouchID() {
        XCTAssertEqual(UnlockMethod.guess(byFace: false, keyboardIdle: 0.8, keysTyped: 1), .touchID)
    }

    func testAPasswordTypedLongAgoIsNotTheWayItOpened() {
        XCTAssertEqual(UnlockMethod.guess(byFace: false, keyboardIdle: 20, keysTyped: 9), .touchID)
    }

    func testFaceWinsWhatEverElse() {
        XCTAssertEqual(UnlockMethod.guess(byFace: true, keyboardIdle: 30, keysTyped: 9), .face)
    }
}

final class LightAdvisorTests: XCTestCase {
    private struct Run {
        var advisor = LightAdvisor()
        var level = LightAdvisor.Level.none
        /// Feeds `sample` every tenth of a second.
        mutating func feed(_ sample: FaceSample, settled: Bool = true, from start: Double = 0, seconds: Double) {
            var time = start
            while time <= start + seconds {
                level = advisor.observe(sample, exposureSettled: settled, at: time)
                time += 0.1
            }
        }
    }

    private func face(quality: CGFloat?, brightness: CGFloat = 0.4, contrast: CGFloat = 0.3) -> FaceSample {
        var sample = FaceSample(faceCount: 1, brightness: brightness)
        sample.quality = quality
        sample.contrast = contrast
        return sample
    }

    func testNothingIsJudgedWhileTheExposureSettles() {
        var run = Run()
        run.feed(FaceSample(faceCount: 0, brightness: 0.15, contrast: 0.05), settled: false, seconds: 2)
        XCTAssertEqual(run.level, .none)
    }

    func testPitchDarkLightsItWithoutWaitingForTheExposure() {
        var run = Run()
        run.feed(FaceSample(faceCount: 0, brightness: 0.03, contrast: 0.05), settled: false, seconds: 1.3)
        XCTAssertEqual(run.level, .gentle)
    }

    func testAFaceSeenWellNeverLightsIt() {
        var run = Run()
        run.feed(face(quality: 0.7), seconds: 8)
        XCTAssertEqual(run.level, .none)
    }

    func testAFaceSeenWellInADimishPictureNeverLightsIt() {
        var run = Run()
        run.feed(face(quality: 0.6, brightness: 0.2, contrast: 0.25), seconds: 8)
        XCTAssertEqual(run.level, .none)
    }

    func testAnEmptyBrightRoomNeverLightsIt() {
        var run = Run()
        run.advisor.alsoWhenNothingSeen = true
        run.feed(FaceSample(faceCount: 0, brightness: 0.6, contrast: 0.4), seconds: 8)
        XCTAssertEqual(run.level, .none)
    }

    func testAPoorFacePictureLightsItGently() {
        var run = Run()
        run.feed(face(quality: 0.05), seconds: 2.5)
        XCTAssertEqual(run.level, .gentle)
        XCTAssertEqual(run.advisor.reason, .weakFace)
    }

    func testADimFlatPictureLightsItGently() {
        var run = Run()
        run.feed(FaceSample(faceCount: 0, brightness: 0.12, contrast: 0.05), seconds: 2.5)
        XCTAssertEqual(run.level, .gentle)
        XCTAssertEqual(run.advisor.reason, .dim)
    }

    func testNoFaceInADimishRoomOnlyLightsItWhenAsked() {
        var off = Run()
        off.feed(FaceSample(faceCount: 0, brightness: 0.3, contrast: 0.25), seconds: 6)
        XCTAssertEqual(off.level, .none)
        var on = Run()
        on.advisor.alsoWhenNothingSeen = true
        on.feed(FaceSample(faceCount: 0, brightness: 0.3, contrast: 0.25), seconds: 3.5)
        XCTAssertEqual(on.level, .gentle)
    }

    func testALightThatHasNotHelpedIsSteppedUpOnce() {
        var run = Run()
        run.feed(face(quality: 0.05), seconds: 2.5)
        XCTAssertEqual(run.level, .gentle)
        run.feed(face(quality: 0.05), from: 2.6, seconds: 3)
        XCTAssertEqual(run.level, .strong)
    }

    func testAFaceThatMatchedIsSeenWhateverItLooksLike() {
        var run = Run()
        run.feed(face(quality: 0.05), seconds: 2.5)
        XCTAssertEqual(run.level, .gentle)
        // Matched: the light that is on stays gentle, however dim the picture still is.
        var time = 2.6
        while time <= 7 {
            run.level = run.advisor.observe(face(quality: 0.05, brightness: 0.05, contrast: 0.1), exposureSettled: true, identified: true, at: time)
            time += 0.1
        }
        XCTAssertEqual(run.level, .gentle)
    }

    func testAFaceScoringOkayIsLeftAlone() {
        var run = Run()
        run.feed(face(quality: 0.27, brightness: 0.4), seconds: 6)
        XCTAssertEqual(run.level, .none)
    }

    func testTheLightGetsBrighterWhileTheFaceIsHardToRead() {
        var run = Run()
        run.feed(face(quality: 0.05), seconds: 2.5)
        let early = run.advisor.intensity
        run.feed(face(quality: 0.05), from: 2.6, seconds: 3)
        XCTAssertGreaterThan(run.advisor.intensity, early)
        XCTAssertEqual(run.advisor.intensity, 1, accuracy: 0.001)
    }

    func testTheLightStopsGettingBrighterOnceTheFaceMatches() {
        var run = Run()
        run.feed(face(quality: 0.05), seconds: 2.5)
        var time = 2.6
        while time <= 4 { run.level = run.advisor.observe(face(quality: 0.05), exposureSettled: true, identified: true, at: time); time += 0.1 }
        let held = run.advisor.intensity
        while time <= 8 { run.level = run.advisor.observe(face(quality: 0.05), exposureSettled: true, identified: true, at: time); time += 0.1 }
        XCTAssertEqual(run.advisor.intensity, held, accuracy: 0.001)
    }

    func testARetryStartsWhereTheLastTryGotTo() {
        var advisor = LightAdvisor()
        advisor.start(intensity: 0.8)
        XCTAssertEqual(advisor.intensity, 0.8, accuracy: 0.001)
        advisor.start(intensity: 3)
        XCTAssertEqual(advisor.intensity, 1, accuracy: 0.001)
    }

    func testAFaceSeenWellInAnOrdinaryRoomNeverRaisesIt() {
        var run = Run()
        run.feed(face(quality: 0.6), seconds: 8)
        XCTAssertEqual(run.advisor.intensity, 0)
    }

    func testALightThatHelpedIsLeftAlone() {
        var run = Run()
        run.feed(face(quality: 0.05), seconds: 2.5)
        run.feed(face(quality: 0.7), from: 2.6, seconds: 4)
        XCTAssertEqual(run.level, .gentle)
    }

    func testTroubleThatPassesQuicklyIsIgnored() {
        var run = Run()
        run.feed(face(quality: 0.7), seconds: 1.5)
        run.feed(face(quality: 0.05), from: 1.6, seconds: 0.5)
        run.feed(face(quality: 0.7), from: 2.2, seconds: 3)
        XCTAssertEqual(run.level, .none)
    }
}

final class DisplaySleepPlanTests: XCTestCase {
    func testHoldsForWhatIsLeftOfTheMacsOwnTimer() {
        XCTAssertEqual(DisplaySleepPlan.hold(settingMinutes: 5, idle: 100), 200)
    }

    func testNothingIsHeldIfTheTimerWouldAlreadyHaveRunOut() {
        XCTAssertNil(DisplaySleepPlan.hold(settingMinutes: 2, idle: 120))
        XCTAssertNil(DisplaySleepPlan.hold(settingMinutes: 2, idle: 118))
    }

    func testNeverIsHeldForALimitedTime() {
        XCTAssertEqual(DisplaySleepPlan.hold(settingMinutes: 0, idle: 500), DisplaySleepPlan.neverLimit)
    }

    func testAnUnknownSettingHoldsNothing() {
        XCTAssertNil(DisplaySleepPlan.hold(settingMinutes: nil, idle: 10))
    }
}

final class PowerSettingsTests: XCTestCase {
    private let laptop = """
    Battery Power:
     Sleep On Power Button 1
     displaysleep         0
     sleep                1
    AC Power:
     Sleep On Power Button 1
     displaysleep         10
     sleep                1
    """

    func testReadsBothPowerSources() {
        let settings = PowerSettings.parse(laptop)
        XCTAssertEqual(settings.batteryDisplayOff, 0)
        XCTAssertEqual(settings.adapterDisplayOff, 10)
    }

    func testADesktopHasOnlyAnAdapter() {
        let settings = PowerSettings.parse("AC Power:\n displaysleep 15\n sleep 0\n")
        XCTAssertNil(settings.batteryDisplayOff)
        XCTAssertEqual(settings.adapterDisplayOff, 15)
    }

    func testNothingReadableGivesNothing() {
        XCTAssertEqual(PowerSettings.parse(""), PowerSettings())
    }

    func testTitles() {
        XCTAssertEqual(PowerSettings.title(0), "Never")
        XCTAssertEqual(PowerSettings.title(1), "1 minute")
        XCTAssertEqual(PowerSettings.title(15), "15 minutes")
        XCTAssertEqual(PowerSettings.title(60), "1 hour")
        XCTAssertEqual(PowerSettings.title(180), "3 hours")
    }

    func testAValueSetElsewhereIsStillShown() {
        XCTAssertTrue(PowerSettings.choices(including: 7).contains(7))
        XCTAssertEqual(PowerSettings.choices(including: 10), PowerSettings.displayOffChoices)
    }

    func testLockDelayWording() {
        XCTAssertEqual(LockDelay.describe("2026 sysadminctl[1:2] screenLock delay is immediate"), "Immediately")
        XCTAssertEqual(LockDelay.describe("screenLock delay is off"), "Never")
        XCTAssertEqual(LockDelay.describe("screenLock delay is 300 seconds"), "After 5 minutes")
        XCTAssertNil(LockDelay.describe("nothing useful"))
    }
}

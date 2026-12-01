import AVFoundation
import Vision
import Combine

/// Decides whether a set of hand joints is an open palm ✋ (all five fingers extended).
enum HandGestureClassifier {
    typealias Joint = VNHumanHandPoseObservation.JointName

    /// Hands smaller than this (wrist → middle-finger knuckle, in normalized image
    /// units) are treated as people in the background and ignored.
    static let minimumHandSize: CGFloat = 0.06

    static func isOpenPalm(_ p: [Joint: CGPoint]) -> Bool {
        guard let wrist = p[.wrist], let middleMCP = p[.middleMCP] else { return false }
        guard distance(wrist, middleMCP) >= minimumHandSize else { return false }

        let fingers: [(tip: Joint, pip: Joint, mcp: Joint)] = [
            (.indexTip, .indexPIP, .indexMCP),
            (.middleTip, .middlePIP, .middleMCP),
            (.ringTip, .ringPIP, .ringMCP),
            (.littleTip, .littlePIP, .littleMCP),
        ]
        for f in fingers {
            guard let tip = p[f.tip], let pip = p[f.pip], let mcp = p[f.mcp] else { return false }
            let tipDist = distance(tip, wrist)
            // Extended finger: tip clearly further from the wrist than its middle and base joints.
            guard tipDist > distance(pip, wrist) * 1.1, tipDist > distance(mcp, wrist) * 1.35 else { return false }
        }

        guard let thumbTip = p[.thumbTip], let thumbIP = p[.thumbIP], let indexMCP = p[.indexMCP] else { return false }
        // Thumb out: tip sits further from the index knuckle than the thumb's own joint does.
        guard distance(thumbTip, indexMCP) > distance(thumbIP, indexMCP) * 1.05 else { return false }
        return true
    }

    static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot(a.x - b.x, a.y - b.y)
    }
}

/// Runs the camera only while a reminder card is on screen and reports when the
/// user holds up an open palm for a moment.
final class HandGestureDetector: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    enum State: Equatable { case idle, requestingAccess, running, denied, unavailable, timedOut }

    @Published private(set) var state: State = .idle
    @Published private(set) var handVisible = false
    @Published private(set) var holdProgress: Double = 0

    /// How long the palm must be held, so a passing hand doesn't dismiss the card.
    static let holdDuration: TimeInterval = 0.7
    /// Stop the camera if nobody responds, to save battery and privacy. The card stays.
    static let cameraTimeout: TimeInterval = 10 * 60

    var onOpenPalm: (() -> Void)?

    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "com.sipbuddy.camera")
    private let handRequest: VNDetectHumanHandPoseRequest = {
        let r = VNDetectHumanHandPoseRequest()
        r.maximumHandCount = 2
        return r
    }()
    private var configured = false
    private var palmSince: Date?
    private var lastFrame = Date.distantPast
    private var fired = false
    private var timeoutWork: DispatchWorkItem?

    var isCameraAvailable: Bool { AVCaptureDevice.default(for: .video) != nil }

    func start() {
        fired = false
        palmSince = nil
        holdProgress = 0
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            run()
        case .notDetermined:
            state = .requestingAccess
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    if granted { self.run() } else { self.state = .denied }
                }
            }
        default:
            state = .denied
        }
    }

    func stop() {
        timeoutWork?.cancel()
        queue.async {
            if self.session.isRunning { self.session.stopRunning() }
        }
        DispatchQueue.main.async {
            if self.state == .running { self.state = .idle }
            self.handVisible = false
            self.holdProgress = 0
        }
    }

    private func run() {
        queue.async {
            if !self.configured {
                guard self.configure() else {
                    DispatchQueue.main.async { self.state = .unavailable }
                    return
                }
            }
            if !self.session.isRunning { self.session.startRunning() }
            DispatchQueue.main.async {
                self.state = .running
                self.armTimeout()
            }
        }
    }

    private func armTimeout() {
        timeoutWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.state == .running else { return }
            self.stop()
            self.state = .timedOut
        }
        timeoutWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.cameraTimeout, execute: work)
    }

    private func configure() -> Bool {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera],
            mediaType: .video, position: .unspecified)
        guard let device = discovery.devices.first ?? AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device) else { return false }

        session.beginConfiguration()
        if session.canSetSessionPreset(.vga640x480) {
            session.sessionPreset = .vga640x480
        } else if session.canSetSessionPreset(.medium) {
            session.sessionPreset = .medium
        }
        guard session.canAddInput(input) else { session.commitConfiguration(); return false }
        session.addInput(input)

        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddOutput(output) else { session.commitConfiguration(); return false }
        session.addOutput(output)
        session.commitConfiguration()
        configured = true
        return true
    }

    // MARK: - Frames

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        let now = Date()
        guard now.timeIntervalSince(lastFrame) >= 0.08, !fired else { return }  // ~12 fps is plenty
        lastFrame = now

        let handler = VNImageRequestHandler(cmSampleBuffer: sampleBuffer, orientation: .up, options: [:])
        var anyHand = false
        var palm = false
        do {
            try handler.perform([handRequest])
            for observation in handRequest.results ?? [] {
                anyHand = true
                if let points = try? Self.points(from: observation), HandGestureClassifier.isOpenPalm(points) {
                    palm = true
                    break
                }
            }
        } catch {
            return
        }

        var progress = 0.0
        if palm {
            if palmSince == nil { palmSince = now }
            progress = min(1, now.timeIntervalSince(palmSince!) / Self.holdDuration)
        } else {
            palmSince = nil
        }
        let shouldFire = progress >= 1 && !fired
        if shouldFire { fired = true }

        DispatchQueue.main.async {
            self.handVisible = anyHand
            self.holdProgress = progress
            if shouldFire { self.onOpenPalm?() }
        }
    }

    private static func points(from observation: VNHumanHandPoseObservation) throws -> [HandGestureClassifier.Joint: CGPoint] {
        let all = try observation.recognizedPoints(.all)
        var result: [HandGestureClassifier.Joint: CGPoint] = [:]
        for (joint, point) in all where point.confidence > 0.3 {
            result[joint] = point.location
        }
        return result
    }
}

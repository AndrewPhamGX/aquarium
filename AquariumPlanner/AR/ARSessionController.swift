import ARKit
import AVFoundation
import Combine
import Foundation
import RealityKit
import SpeciesData
import UIKit

@MainActor
final class ARKitSessionDriver: ARSessionDriving {
    let session: ARSession
    private let trackingSession = SpatialTrackingSession()

    init(session: ARSession) {
        self.session = session
    }

    func run() async -> ARSessionRunOutcome {
        let cameraStatus = AVCaptureDevice.authorizationStatus(for: .video)
        if cameraStatus == .denied || cameraStatus == .restricted {
            return .cameraDenied
        }

        let arConfiguration = ARWorldTrackingConfiguration()
        arConfiguration.planeDetection = [.horizontal]
        arConfiguration.environmentTexturing = .automatic
        session.run(arConfiguration, options: [.resetTracking, .removeExistingAnchors])

        let configuration = SpatialTrackingSession.Configuration(
            tracking: [.camera, .plane, .world],
            sceneUnderstanding: [],
            camera: .back
        )
        #if targetEnvironment(simulator)
        let unavailable = await trackingSession.run(configuration)
        #else
        let unavailable = await trackingSession.run(
            configuration,
            session: session,
            arConfiguration: arConfiguration
        )
        #endif
        if let unavailable, unavailable.missingCameraAuthorization == true {
            return .cameraDenied
        }

        let updatedStatus = AVCaptureDevice.authorizationStatus(for: .video)
        if updatedStatus == .denied || updatedStatus == .restricted {
            return .cameraDenied
        }
        return .running
    }

    func pauseNow() {
        session.pause()
    }

    func finishPause() async {
        await trackingSession.stop()
    }
}

@MainActor
final class ARSessionController: NSObject, ObservableObject, ARSessionDelegate {
    @Published private(set) var machine = ARPlacementMachine()
    private(set) var footprintTransform: simd_float4x4?
    private(set) var placementTransform: simd_float4x4?
    @Published var yawRadians: Float = 0
    @Published private(set) var waitingForTrackingFrame = false
    var pendingTap: CGPoint?
    var viewSize: CGSize = .zero
    private var lastTrackingFrameAt: Date?
    private var lastFrameTimestamp: TimeInterval?
    private var sessionStartedAt: Date?

    let session = ARSession()
    private let coordinator: ARSessionCoordinator
    private var trackingMonitor = ARTrackingMonitor()

    override init() {
        let driver = ARKitSessionDriver(session: session)
        coordinator = ARSessionCoordinator(driver: driver)
        super.init()
        session.delegate = self
        #if targetEnvironment(simulator)
        coordinator.isARSupported = false
        #else
        coordinator.isARSupported = ARWorldTrackingConfiguration.isSupported
        #endif
        coordinator.onChange = { [weak self] in
            self?.publishMachine()
        }
    }

    func requestStart() {
        let generation = coordinator.generation
        coordinator.requestStart()
        if coordinator.generation != generation {
            trackingMonitor = ARTrackingMonitor()
            sessionStartedAt = Date()
            lastTrackingFrameAt = nil
            lastFrameTimestamp = nil
            waitingForTrackingFrame = false
        }
        publishMachine()
    }

    func requestStop() {
        coordinator.requestStop()
        clearPlacementState()
        waitingForTrackingFrame = false
        publishMachine()
    }

    func recheckCameraPermission() {
        let cameraStatus = AVCaptureDevice.authorizationStatus(for: .video)
        switch cameraStatus {
        case .authorized:
            if machine.state == .cameraDenied || coordinator.desired == .stopped {
                requestStart()
            }
        case .denied, .restricted:
            coordinator.requestCameraDenied()
            clearPlacementState()
            publishMachine()
        case .notDetermined:
            break
        @unknown default:
            break
        }
    }

    func handleTap(at point: CGPoint) {
        guard machine.canPlace else { return }
        guard let hit = raycast(from: point) else { return }
        placementTransform = hit
        coordinator.applyPlacementEvent(.tapPlace)
        footprintTransform = nil
    }

    func reposition() {
        guard machine.canAdjustPlacement else { return }
        coordinator.applyPlacementEvent(.reposition)
        clearPlacementState()
    }

    func reset() {
        guard machine.canAdjustPlacement else { return }
        coordinator.applyPlacementEvent(.reset)
        clearPlacementState()
    }

    func rotate(by radians: Float) {
        guard machine.showsTank else { return }
        yawRadians += radians
    }

    func updateFootprint(viewSize: CGSize) {
        guard machine.showsFootprint else {
            footprintTransform = nil
            return
        }
        let center = CGPoint(x: viewSize.width / 2, y: viewSize.height / 2)
        footprintTransform = raycast(from: center)
        if footprintTransform != nil {
            coordinator.applyPlacementEvent(.planeDetected)
        }
    }

    nonisolated func session(_ session: ARSession, didAdd anchors: [ARAnchor]) {
        Task { @MainActor in
            self.noteHorizontalPlanes(in: anchors)
        }
    }

    nonisolated func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) {
        Task { @MainActor in
            self.noteHorizontalPlanes(in: anchors)
        }
    }

    nonisolated func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera) {
        Task { @MainActor in
            self.handleTrackingState(camera.trackingState)
        }
    }

    private func noteHorizontalPlanes(in anchors: [ARAnchor]) {
        let found = anchors.contains { anchor in
            guard let plane = anchor as? ARPlaneAnchor else { return false }
            return plane.alignment == .horizontal
        }
        if found {
            coordinator.applyPlacementEvent(.planeDetected)
        }
    }

    private func handleTrackingState(_ trackingState: ARCamera.TrackingState) {
        let sample: ARCameraTrackingSample
        switch trackingState {
        case .normal:
            sample = .normal
        case .notAvailable:
            sample = .notAvailable
        case .limited(let reason):
            switch reason {
            case .initializing:
                sample = .initializing
            case .relocalizing:
                sample = .relocalizing
            case .excessiveMotion:
                sample = .excessiveMotion
            case .insufficientFeatures:
                sample = .insufficientFeatures
            @unknown default:
                sample = .limitedUnknown
            }
        @unknown default:
            sample = .limitedUnknown
        }

        if let event = trackingMonitor.event(for: sample) {
            coordinator.applyPlacementEvent(event)
        }
    }

    private func raycast(from point: CGPoint) -> simd_float4x4? {
        guard viewSize.width > 0, viewSize.height > 0 else { return nil }
        guard let frame = session.currentFrame else { return nil }
        guard let queryPoint = ARRaycastQueryPoint.queryPoint(
            viewPoint: point,
            viewSize: viewSize,
            mode: ARRaycastQueryPoint.shippedMode,
            imageToView: imageToViewTransform(for: frame)
        ) else { return nil }
        let query = frame.raycastQuery(
            from: queryPoint,
            allowing: .existingPlaneGeometry,
            alignment: .horizontal
        )
        return session.raycast(query).first?.worldTransform
    }

    private func imageToViewTransform(for frame: ARFrame) -> ARAffineTransform? {
        guard viewSize.width > 0, viewSize.height > 0 else { return nil }
        let transform = cameraDisplayTransform(for: frame)
        return ARAffineTransform(
            a: Double(transform.a),
            b: Double(transform.b),
            c: Double(transform.c),
            d: Double(transform.d),
            tx: Double(transform.tx),
            ty: Double(transform.ty)
        )
    }

    private func cameraDisplayTransform(for frame: ARFrame) -> CGAffineTransform {
        // TODO: delete the compiler check once GitHub macOS runners ship Xcode 27
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) {
            let angle = session.viewRotationAngle ?? 90
            return frame.displayTransform(viewRotationAngle: angle, viewportSize: viewSize)
        }
        #endif
        return frame.displayTransform(for: .portrait, viewportSize: viewSize)
    }

    func noteTrackingFrame() {
        if let frame = session.currentFrame, frame.timestamp != lastFrameTimestamp {
            lastFrameTimestamp = frame.timestamp
            lastTrackingFrameAt = Date()
            if waitingForTrackingFrame {
                waitingForTrackingFrame = false
            }
            return
        }
        let started = lastTrackingFrameAt ?? sessionStartedAt
        let missing = started.map { Date().timeIntervalSince($0) >= 2 } ?? false
        if waitingForTrackingFrame != missing {
            waitingForTrackingFrame = missing
        }
    }

    private func clearPlacementState() {
        footprintTransform = nil
        placementTransform = nil
        yawRadians = 0
        pendingTap = nil
    }

    private func publishMachine() {
        let next = coordinator.machine
        if next != machine {
            machine = next
        }
        if coordinator.actual == .stopped || coordinator.actual == .cameraDenied {
            clearPlacementState()
        }
    }
}

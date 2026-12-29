import ARKit
import AVFoundation
import Combine
import Foundation
import RealityKit
import SpeciesData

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
        if let unavailable = await trackingSession.run(
            configuration,
            session: session,
            arConfiguration: arConfiguration
        ) {
            if unavailable.missingCameraAuthorization == true {
                return .cameraDenied
            }
        }

        let updatedStatus = AVCaptureDevice.authorizationStatus(for: .video)
        if updatedStatus == .denied || updatedStatus == .restricted {
            return .cameraDenied
        }
        return .running
    }

    func pause() async {
        session.pause()
        await trackingSession.stop()
    }
}

@MainActor
final class ARSessionController: NSObject, ObservableObject, ARSessionDelegate {
    @Published private(set) var machine = ARPlacementMachine()
    private(set) var footprintTransform: simd_float4x4?
    private(set) var placementTransform: simd_float4x4?
    @Published var yawRadians: Float = 0
    var pendingTap: CGPoint?
    var viewSize: CGSize = .zero

    let session = ARSession()
    private let coordinator: ARSessionCoordinator
    private var trackingMonitor = ARTrackingMonitor()

    override init() {
        let driver = ARKitSessionDriver(session: session)
        coordinator = ARSessionCoordinator(driver: driver)
        super.init()
        session.delegate = self
        coordinator.isARSupported = ARWorldTrackingConfiguration.isSupported
    }

    func requestStart() {
        coordinator.requestStart()
        publishMachine()
    }

    func syncPublishedState() {
        syncFromCoordinator()
    }

    func requestStop() {
        coordinator.requestStop()
        clearPlacementState()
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

    func handleTap(at point: CGPoint, in content: RealityViewCameraContent) {
        syncFromCoordinator()
        guard machine.canPlace else { return }
        guard let hit = raycast(from: point, in: content) else { return }
        placementTransform = hit
        coordinator.notePlacement()
        coordinator.applyPlacementEvent(.tapPlace)
        footprintTransform = nil
        publishMachine()
    }

    func reposition() {
        syncFromCoordinator()
        guard machine.canAdjustPlacement else { return }
        coordinator.applyPlacementEvent(.reposition)
        clearPlacementState()
        publishMachine()
    }

    func reset() {
        syncFromCoordinator()
        guard machine.canAdjustPlacement else { return }
        coordinator.applyPlacementEvent(.reset)
        clearPlacementState()
        publishMachine()
    }

    func rotate(by radians: Float) {
        syncFromCoordinator()
        guard machine.showsTank else { return }
        yawRadians += radians
    }

    func updateFootprint(in content: RealityViewCameraContent, viewSize: CGSize) {
        syncFromCoordinator()
        guard machine.showsFootprint else {
            footprintTransform = nil
            return
        }
        let center = CGPoint(x: viewSize.width / 2, y: viewSize.height / 2)
        footprintTransform = raycast(from: center, in: content)
        if footprintTransform != nil {
            coordinator.applyPlacementEvent(.planeDetected)
            publishMachine()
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
            publishMachine()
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
            publishMachine()
        }
    }

    private func raycast(from point: CGPoint, in content: RealityViewCameraContent) -> simd_float4x4? {
        guard let ray = content.ray(through: point, in: .local, to: .scene) else { return nil }
        let query = ARRaycastQuery(
            origin: ray.origin,
            direction: ray.direction,
            allowing: .existingPlaneGeometry,
            alignment: .horizontal
        )
        return session.raycast(query).first?.worldTransform
    }

    private func clearPlacementState() {
        footprintTransform = nil
        placementTransform = nil
        yawRadians = 0
        pendingTap = nil
        coordinator.clearPlacement()
        trackingMonitor = ARTrackingMonitor()
    }

    private func syncFromCoordinator() {
        if !coordinator.hasPlacement {
            placementTransform = nil
        }
        publishMachine()
    }

    private func publishMachine() {
        let next = coordinator.machine
        if next != machine {
            machine = next
        }
    }
}

import ARKit
import AVFoundation
import Combine
import Foundation
import RealityKit
import SpeciesData

@MainActor
final class ARSessionController: NSObject, ObservableObject, ARSessionDelegate {
    @Published private(set) var machine = ARPlacementMachine()
    private(set) var footprintTransform: simd_float4x4?
    private(set) var placementTransform: simd_float4x4?
    @Published var yawRadians: Float = 0
    var pendingTap: CGPoint?
    var viewSize: CGSize = .zero

    let session = ARSession()
    private let trackingSession = SpatialTrackingSession()
    private var trackingMonitor = ARTrackingMonitor()
    private var lifecycle = ARSessionLifecycle()
    private var stopTask: Task<Void, Never>?

    override init() {
        super.init()
        session.delegate = self
    }

    func start() async {
        if let stopTask {
            await stopTask.value
        }
        guard lifecycle.beginStart() != nil else { return }

        apply(.start(arSupported: ARWorldTrackingConfiguration.isSupported))
        guard machine.state != .unsupported else {
            lifecycle.failStart()
            return
        }

        let cameraStatus = AVCaptureDevice.authorizationStatus(for: .video)
        if cameraStatus == .denied || cameraStatus == .restricted {
            apply(.cameraAuthorization(granted: false))
            lifecycle.failStart()
            return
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
                apply(.cameraAuthorization(granted: false))
                lifecycle.failStart()
                return
            }
        }

        guard lifecycle.phase == .starting else { return }
        lifecycle.finishStart()
        trackingMonitor = ARTrackingMonitor()
        apply(.cameraAuthorization(granted: true))
    }

    func recheckCameraPermission() async {
        let cameraStatus = AVCaptureDevice.authorizationStatus(for: .video)
        switch cameraStatus {
        case .authorized:
            if machine.state == .cameraDenied || !lifecycle.isActive {
                await start()
            }
        case .denied, .restricted:
            if lifecycle.isActive {
                await stop()
            }
            apply(.cameraAuthorization(granted: false))
            placementTransform = nil
        case .notDetermined:
            break
        @unknown default:
            break
        }
    }

    func stop() async {
        let task = Task { await self.performStop() }
        stopTask = task
        await task.value
    }

    func handleTap(at point: CGPoint, in content: RealityViewCameraContent) {
        guard machine.canPlace else { return }
        guard let hit = raycast(from: point, in: content) else { return }
        placementTransform = hit
        apply(.tapPlace)
        footprintTransform = nil
    }

    func reposition() {
        guard machine.canAdjustPlacement else { return }
        apply(.reposition)
        placementTransform = nil
        yawRadians = 0
    }

    func reset() {
        guard machine.canAdjustPlacement else { return }
        apply(.reset)
        placementTransform = nil
        yawRadians = 0
    }

    func rotate(by radians: Float) {
        guard machine.showsTank else { return }
        yawRadians += radians
    }

    func updateFootprint(in content: RealityViewCameraContent, viewSize: CGSize) {
        guard machine.showsFootprint else {
            footprintTransform = nil
            return
        }
        let center = CGPoint(x: viewSize.width / 2, y: viewSize.height / 2)
        footprintTransform = raycast(from: center, in: content)
        if footprintTransform != nil {
            apply(.planeDetected)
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

    private func performStop() async {
        let stopGeneration = lifecycle.beginStop()
        session.pause()
        footprintTransform = nil
        placementTransform = nil
        yawRadians = 0
        pendingTap = nil
        trackingMonitor = ARTrackingMonitor()
        applyResetMachine()
        await trackingSession.stop()
        _ = lifecycle.finishStop(stopGeneration)
    }

    private func apply(_ event: ARPlacementEvent) {
        var next = machine
        next.send(event)
        if next != machine {
            machine = next
        }
    }

    private func applyResetMachine() {
        let next = ARPlacementMachine()
        if next != machine {
            machine = next
        }
    }

    private func noteHorizontalPlanes(in anchors: [ARAnchor]) {
        let found = anchors.contains { anchor in
            guard let plane = anchor as? ARPlaneAnchor else { return false }
            return plane.alignment == .horizontal
        }
        if found {
            apply(.planeDetected)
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
            apply(event)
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
}

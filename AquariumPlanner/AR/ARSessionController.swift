import ARKit
import AVFoundation
import Combine
import Foundation
import RealityKit
import SpeciesData

@MainActor
final class ARSessionController: NSObject, ObservableObject, ARSessionDelegate {
    @Published private(set) var machine = ARPlacementMachine()
    @Published private(set) var footprintTransform: simd_float4x4?
    @Published private(set) var placementTransform: simd_float4x4?
    @Published var yawRadians: Float = 0
    var pendingTap: CGPoint?
    var viewSize: CGSize = .zero

    let session = ARSession()
    private let trackingSession = SpatialTrackingSession()
    private var trackingMonitor = ARTrackingMonitor()
    private var isRunning = false

    override init() {
        super.init()
        session.delegate = self
    }

    func start() async {
        machine.send(.start(arSupported: ARWorldTrackingConfiguration.isSupported))
        guard machine.state != .unsupported else { return }

        let cameraStatus = AVCaptureDevice.authorizationStatus(for: .video)
        if cameraStatus == .denied || cameraStatus == .restricted {
            machine.send(.cameraAuthorization(granted: false))
            return
        }

        if isRunning {
            machine.send(.cameraAuthorization(granted: true))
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
                machine.send(.cameraAuthorization(granted: false))
                return
            }
        }
        isRunning = true
        trackingMonitor = ARTrackingMonitor()
        machine.send(.cameraAuthorization(granted: true))
    }

    func recheckCameraPermission() async {
        let cameraStatus = AVCaptureDevice.authorizationStatus(for: .video)
        switch cameraStatus {
        case .authorized:
            if machine.state == .cameraDenied || !isRunning {
                await start()
            }
        case .denied, .restricted:
            machine.send(.cameraAuthorization(granted: false))
        case .notDetermined:
            break
        @unknown default:
            break
        }
    }

    func stop() async {
        session.pause()
        await trackingSession.stop()
        footprintTransform = nil
        placementTransform = nil
        yawRadians = 0
        pendingTap = nil
        isRunning = false
        trackingMonitor = ARTrackingMonitor()
        machine = ARPlacementMachine()
    }

    func handleTap(at point: CGPoint, in content: RealityViewCameraContent) {
        guard machine.canPlace else { return }
        guard let hit = raycast(from: point, in: content) else { return }
        placementTransform = hit
        machine.send(.tapPlace)
        footprintTransform = nil
    }

    func reposition() {
        guard machine.canAdjustPlacement else { return }
        machine.send(.reposition)
        placementTransform = nil
        yawRadians = 0
    }

    func reset() {
        guard machine.canAdjustPlacement else { return }
        machine.send(.reset)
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
            machine.send(.planeDetected)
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
            machine.send(.planeDetected)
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
            machine.send(event)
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

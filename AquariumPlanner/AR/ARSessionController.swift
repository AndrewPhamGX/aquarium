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

    let session = ARSession()
    private let trackingSession = SpatialTrackingSession()
    private var hasHorizontalPlane = false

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
        machine.send(.cameraAuthorization(granted: true))
    }

    func stop() {
        session.pause()
        trackingSession.stop()
        footprintTransform = nil
        placementTransform = nil
        yawRadians = 0
        hasHorizontalPlane = false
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
        machine.send(.reposition)
        placementTransform = nil
        yawRadians = 0
    }

    func reset() {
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
            hasHorizontalPlane = true
            machine.send(.planeDetected)
        }
    }

    private func handleTrackingState(_ trackingState: ARCamera.TrackingState) {
        switch trackingState {
        case .normal:
            machine.send(.trackingRecovered)
        case .limited, .notAvailable:
            machine.send(.trackingInterrupted)
        @unknown default:
            machine.send(.trackingInterrupted)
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

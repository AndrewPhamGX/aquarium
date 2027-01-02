import RealityKit
import Scene3D
import SpeciesData
import SwiftUI

struct VirtualTankView: View {
    let tank: Tank
    let creatures: [Creature]

    @State private var updateSubscription: EventSubscription?
    @State private var cameraEntity: PerspectiveCamera?
    @State private var orbit: OrbitCamera
    @State private var lastDrag = CGSize.zero
    @State private var pinchStartDistance: Double?

    init(tank: Tank, creatures: [Creature]) {
        self.tank = tank
        self.creatures = creatures
        _orbit = State(initialValue: .start(for: tank))
    }

    var body: some View {
        RealityView { content in
            content.camera = .virtual
            content.environment = .default

            let root = Scene3D.makeRoot(from: TankSceneBuilder.make(tank: tank, creatures: creatures))
            content.add(root)
            content.cameraTarget = root

            let camera = PerspectiveCamera()
            apply(orbit, to: camera)
            content.add(camera)
            cameraEntity = camera

            updateSubscription = content.subscribe(to: SceneEvents.Update.self) { event in
                Scene3D.updateCrawling(in: root, deltaTime: event.deltaTime)
            }
        } update: { _ in
            if let cameraEntity {
                apply(orbit, to: cameraEntity)
            }
        }
        .realityViewCameraControls(.none)
        .gesture(orbitGesture)
        .simultaneousGesture(zoomGesture)
        .background(Color(white: 0.08))
    }

    private var orbitGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                let dx = value.translation.width - lastDrag.width
                let dy = value.translation.height - lastDrag.height
                lastDrag = value.translation
                orbit.orbit(deltaYaw: Double(-dx) * 0.01, deltaPitch: Double(dy) * 0.01, tank: tank)
            }
            .onEnded { _ in
                lastDrag = .zero
            }
    }

    private var zoomGesture: some Gesture {
        MagnificationGesture()
            .onChanged { scale in
                if pinchStartDistance == nil {
                    pinchStartDistance = orbit.distance
                }
                if let pinchStartDistance {
                    orbit.distance = pinchStartDistance
                    orbit.zoom(scale: Double(scale), tank: tank)
                }
            }
            .onEnded { _ in
                pinchStartDistance = nil
            }
    }

    private func apply(_ orbit: OrbitCamera, to camera: PerspectiveCamera) {
        let position = orbit.position
        camera.look(
            at: [
                Float(orbit.target.x),
                Float(orbit.target.y),
                Float(orbit.target.z),
            ],
            from: [
                Float(position.x),
                Float(position.y),
                Float(position.z),
            ],
            relativeTo: nil
        )
    }
}

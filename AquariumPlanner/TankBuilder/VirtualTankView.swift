import RealityKit
import Scene3D
import SpeciesData
import SwiftUI

struct VirtualTankView: View {
    let tank: Tank
    let creatures: [Creature]

    @State private var updateSubscription: EventSubscription?
    @State private var cameraEntity = PerspectiveCamera()
    @State private var orbit: OrbitCamera
    @State private var lastDrag = CGSize.zero
    @State private var axisLock = DragAxisLock()
    @State private var pinchStartDistance: Double?
    @GestureState private var dragTranslation = CGSize.zero
    @GestureState private var isZooming = false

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

            cameraEntity.camera.fieldOfViewInDegrees = Float(OrbitCamera.verticalFOVDegrees)
            cameraEntity.camera.fieldOfViewOrientation = .vertical
            apply(orbit, to: cameraEntity)
            content.add(cameraEntity)

            updateSubscription = content.subscribe(to: SceneEvents.Update.self) { event in
                Scene3D.updateCrawling(in: root, deltaTime: event.deltaTime)
            }
        }
        .realityViewCameraControls(.none)
        .gesture(ExclusiveGesture(zoomGesture, orbitGesture))
        .background(Color(white: 0.08))
        .onChange(of: dragTranslation) { _, translation in
            if translation == .zero {
                lastDrag = .zero
                axisLock.reset()
            }
        }
        .onChange(of: isZooming) { _, zooming in
            if !zooming {
                pinchStartDistance = nil
                lastDrag = dragTranslation
                axisLock.reset()
            }
        }
    }

    private var orbitGesture: some Gesture {
        DragGesture()
            .updating($dragTranslation) { value, state, _ in
                state = value.translation
            }
            .onChanged { value in
                let dx = value.translation.width - lastDrag.width
                let dy = value.translation.height - lastDrag.height
                lastDrag = value.translation
                guard !isZooming else { return }
                let pitch = axisLock.pitchDelta(dx: Double(dx), dy: Double(dy))
                orbit.orbit(deltaYaw: Double(-dx) * 0.01, deltaPitch: pitch * 0.01, tank: tank)
                apply(orbit, to: cameraEntity)
            }
    }

    private var zoomGesture: some Gesture {
        MagnifyGesture()
            .updating($isZooming) { _, state, _ in
                state = true
            }
            .onChanged { value in
                if pinchStartDistance == nil {
                    pinchStartDistance = orbit.distance
                }
                if let pinchStartDistance {
                    orbit.distance = pinchStartDistance
                    orbit.zoom(scale: Double(value.magnification), tank: tank)
                    apply(orbit, to: cameraEntity)
                }
            }
    }

    private func apply(_ orbit: OrbitCamera, to camera: PerspectiveCamera) {
        let position = orbit.position(for: tank)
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

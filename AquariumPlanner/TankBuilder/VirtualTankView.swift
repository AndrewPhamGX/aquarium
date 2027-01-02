import RealityKit
import Scene3D
import SpeciesData
import SwiftUI

struct VirtualTankView: View {
    private static let orbitRadiansPerPoint = 0.008

    let tank: Tank
    let creatures: [Creature]

    @State private var updateSubscription: EventSubscription?
    @State private var orbitCamera: OrbitCamera
    @State private var cameraEntity = PerspectiveCamera()
    @State private var lastTranslation = CGSize.zero
    @State private var lastMagnification = 1.0
    @GestureState private var isDragging = false
    @GestureState private var isMagnifying = false

    init(tank: Tank, creatures: [Creature]) {
        self.tank = tank
        self.creatures = creatures
        _orbitCamera = State(initialValue: OrbitCamera(tank: tank))
    }

    var body: some View {
        RealityView { content in
            content.camera = .virtual
            content.environment = .default

            let root = Scene3D.makeRoot(from: TankSceneBuilder.make(tank: tank, creatures: creatures))
            content.add(root)

            cameraEntity.camera.fieldOfViewInDegrees = Float(OrbitCamera.verticalFieldOfViewDegrees)
            placeCamera(orbitCamera)
            content.add(cameraEntity)

            updateSubscription = content.subscribe(to: SceneEvents.Update.self) { event in
                Scene3D.updateCrawling(in: root, deltaTime: event.deltaTime)
            }
        }
        .background(Color(white: 0.08))
        .gesture(orbitGesture)
        .simultaneousGesture(zoomGesture)
        .onChange(of: orbitCamera.position) {
            placeCamera(orbitCamera)
        }
        // Gesture state also resets when the system cancels a gesture, which never calls onEnded.
        .onChange(of: isDragging) { _, active in
            if !active { lastTranslation = .zero }
        }
        .onChange(of: isMagnifying) { _, active in
            if !active { lastMagnification = 1 }
        }
    }

    private var orbitGesture: some Gesture {
        DragGesture()
            .updating($isDragging) { _, active, _ in active = true }
            .onChanged { value in
                let dx = value.translation.width - lastTranslation.width
                let dy = value.translation.height - lastTranslation.height
                lastTranslation = value.translation
                orbitCamera.orbit(
                    yawBy: -Double(dx) * Self.orbitRadiansPerPoint,
                    pitchBy: Double(dy) * Self.orbitRadiansPerPoint
                )
            }
    }

    private var zoomGesture: some Gesture {
        MagnifyGesture()
            .updating($isMagnifying) { _, active, _ in active = true }
            .onChanged { value in
                let magnification = Double(value.magnification)
                guard magnification > 0 else { return }
                orbitCamera.zoom(by: magnification / lastMagnification)
                lastMagnification = magnification
            }
    }

    private func placeCamera(_ camera: OrbitCamera) {
        cameraEntity.look(
            at: sceneMeters(camera.target),
            from: sceneMeters(camera.position),
            relativeTo: nil
        )
    }

    private func sceneMeters(_ inches: SurfaceVec3) -> SIMD3<Float> {
        [
            Float(TankLayout.meters(fromInches: inches.x)),
            Float(TankLayout.meters(fromInches: inches.y)),
            Float(TankLayout.meters(fromInches: inches.z)),
        ]
    }
}

import RealityKit
import Scene3D
import SpeciesData
import SwiftUI

struct VirtualTankView: View {
    let tank: Tank
    let species: [Species]

    @State private var updateSubscription: EventSubscription?

    var body: some View {
        RealityView { content in
            content.camera = .virtual
            content.environment = .default

            let root = Scene3D.makeScene(tank: tank, species: species)
            content.add(root)
            content.cameraTarget = root

            let camera = PerspectiveCamera()
            let heightM = Float(TankLayout.meters(fromInches: tank.heightIn))
            camera.look(
                at: [0, heightM * 0.45, 0],
                from: [0.85, 0.55, 1.05],
                relativeTo: nil
            )
            content.add(camera)

            updateSubscription = content.subscribe(to: SceneEvents.Update.self) { event in
                Scene3D.updateSwimming(in: root, deltaTime: event.deltaTime)
            }
        }
        .realityViewCameraControls(.orbit)
        .background(Color(white: 0.08))
    }
}

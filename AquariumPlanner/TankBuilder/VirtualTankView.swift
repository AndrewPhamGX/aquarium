import RealityKit
import Scene3D
import SpeciesData
import SwiftUI

struct VirtualTankView: View {
    let tank: Tank
    let creatures: [Creature]

    @State private var updateSubscription: EventSubscription?
    @State private var scene = PreviewSceneBox()

    var body: some View {
        RealityView { content in
            content.camera = .virtual
            content.environment = .default
            installScene(in: content)

            let camera = PerspectiveCamera()
            let heightM = Float(TankLayout.meters(fromInches: tank.heightIn))
            camera.look(
                at: [0, heightM * 0.45, 0],
                from: [0.85, 0.55, 1.05],
                relativeTo: nil
            )
            content.add(camera)

            updateSubscription = content.subscribe(to: SceneEvents.Update.self) { event in
                if let root = scene.root {
                    Scene3D.updateCrawling(in: root, deltaTime: event.deltaTime)
                }
            }
        } update: { content in
            if scene.key != sceneKey {
                installScene(in: content)
            }
        }
        .realityViewCameraControls(.orbit)
        .background(Color(white: 0.08))
    }

    private var sceneKey: String {
        let stock = tank.stock.map { "\($0.speciesId):\($0.count)" }.joined(separator: ",")
        let looks = creatures.map(\.id).joined(separator: ",")
        return "\(stock)|\(looks)"
    }

    private func installScene(in content: RealityViewCameraContent) {
        if let root = scene.root {
            content.remove(root)
        }
        let root = Scene3D.makeScene(tank: tank, creatures: creatures)
        content.add(root)
        content.cameraTarget = root
        scene.root = root
        scene.key = sceneKey
    }
}

private final class PreviewSceneBox {
    var root: Entity?
    var key = ""
}

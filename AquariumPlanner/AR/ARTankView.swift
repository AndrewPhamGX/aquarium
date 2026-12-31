import RealityKit
import Scene3D
import SpeciesData
import SwiftUI
import UIKit

struct ARTankView: View {
    let tank: Tank
    let creatures: [Creature]
    @ObservedObject var controller: ARSessionController
    var onBackToVirtual: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @State private var updateSubscription: EventSubscription?
    @State private var worldRoot = Entity()
    @State private var footprint: Entity?
    @State private var placedAnchor: AnchorEntity?
    @State private var sceneRoot: Entity?

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                switch controller.machine.state {
                case .unsupported, .cameraDenied:
                    unavailableMessage
                default:
                    arContent
                }
            }
            .onAppear {
                controller.viewSize = proxy.size
            }
            .onChange(of: proxy.size) { _, newSize in
                controller.viewSize = newSize
            }
        }
        .task {
            controller.requestStart()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                controller.recheckCameraPermission()
            }
        }
        .onDisappear {
            controller.requestStop()
        }
    }

    private var arContent: some View {
        RealityView { content in
            content.camera = .spatialTracking
            worldRoot.name = "ar-world-root"
            if !content.entities.contains(worldRoot) {
                content.add(worldRoot)
            }

            if footprint == nil {
                let footprintEntity = makeFootprint(for: tank)
                footprintEntity.isEnabled = false
                worldRoot.addChild(footprintEntity)
                footprint = footprintEntity
            }

            updateSubscription = content.subscribe(to: SceneEvents.Update.self) { event in
                if let sceneRoot {
                    Scene3D.updateCrawling(in: sceneRoot, deltaTime: event.deltaTime)
                }
                controller.noteTrackingFrame()
                controller.updateFootprint(viewSize: controller.viewSize)
                if let tap = controller.pendingTap {
                    controller.handleTap(at: tap)
                    controller.pendingTap = nil
                }
                syncEntities()
            }
        }
        .realityViewCameraControls(.none)
        .gesture(
            SpatialTapGesture()
                .onEnded { value in
                    controller.pendingTap = value.location
                }
        )
        .overlay(alignment: .top) {
            statusBanner
        }
        .overlay(alignment: .bottom) {
            arControls
        }
    }

    private var unavailableMessage: some View {
        VStack(spacing: 16) {
            Text(unavailableText)
                .multilineTextAlignment(.center)
                .padding()
            Button("Back to virtual view", action: onBackToVirtual)
                .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemBackground))
    }

    private var unavailableText: String {
        switch controller.machine.state {
        case .unsupported:
            #if targetEnvironment(simulator)
            return "AR needs a real iPhone. Use the virtual view to inspect the tank."
            #else
            return "This device does not support AR world tracking. Use the virtual view to inspect the tank."
            #endif
        case .cameraDenied:
            return "Camera access is required to place the tank in AR. You can keep using the virtual view."
        default:
            return ""
        }
    }

    private var statusBanner: some View {
        Text(statusText)
            .font(.subheadline)
            .padding(10)
            .frame(maxWidth: .infinity)
            .background(.ultraThinMaterial)
    }

    private var statusText: String {
        switch controller.machine.state {
        case .searchingForSurface:
            if controller.waitingForTrackingFrame {
                return "Waiting for AR tracking. Move the phone slowly over a table."
            }
            return "Find a horizontal surface. Move the phone slowly over a table."
        case .surfaceFound:
            if controller.waitingForTrackingFrame {
                return "Waiting for AR tracking. Move the phone slowly over a table."
            }
            return "Surface found. Tap to place the 24 in tank at real size."
        case .placed:
            if controller.waitingForTrackingFrame {
                return "Waiting for AR tracking. Move the phone slowly over a table."
            }
            return "Tank placed at 1:1 scale. Walk around it. Pinch scaling is off."
        case .trackingInterrupted:
            if controller.waitingForTrackingFrame {
                return "Waiting for AR tracking. Move the phone slowly over a table."
            }
            return "Tracking interrupted. Hold still until tracking recovers."
        case .unsupported, .cameraDenied:
            return ""
        }
    }

    private var arControls: some View {
        HStack {
            Button("Back") { onBackToVirtual() }
            Spacer()
            if controller.machine.canAdjustPlacement {
                Button("Rotate") { controller.rotate(by: .pi / 12) }
                Button("Reposition") {
                    controller.reposition()
                    clearPlacedTank()
                }
                Button("Reset") {
                    controller.reset()
                    clearPlacedTank()
                }
            }
        }
        .padding()
        .background(.ultraThinMaterial)
    }

    private func makeFootprint(for tank: Tank) -> Entity {
        let bounds = TankLayout.outerBoundsMeters(for: tank)
        var material = UnlitMaterial(color: .systemTeal)
        material.blending = .transparent(opacity: .init(floatLiteral: 0.45))
        let entity = ModelEntity(
            mesh: .generateBox(
                width: Float(bounds.length),
                height: 0.002,
                depth: Float(bounds.width)
            ),
            materials: [material]
        )
        entity.name = "placement-footprint"
        return entity
    }

    private func syncEntities() {
        if let footprint {
            if controller.machine.showsFootprint, let transform = controller.footprintTransform {
                footprint.isEnabled = true
                footprint.transform = Transform(matrix: transform)
            } else {
                footprint.isEnabled = false
            }
        }

        if controller.machine.showsTank, placedAnchor == nil, let transform = controller.placementTransform {
            let anchor = AnchorEntity(.world(transform: transform))
            let root = Scene3D.makeRoot(from: TankSceneBuilder.make(tank: tank, creatures: creatures))
            root.orientation = simd_quatf(angle: controller.yawRadians, axis: [0, 1, 0])
            anchor.addChild(root)
            worldRoot.addChild(anchor)
            placedAnchor = anchor
            sceneRoot = root
        }

        if !controller.machine.showsTank, placedAnchor != nil {
            clearPlacedTank()
        }

        if let sceneRoot {
            sceneRoot.orientation = simd_quatf(angle: controller.yawRadians, axis: [0, 1, 0])
            sceneRoot.scale = .one
        }
    }

    private func clearPlacedTank() {
        placedAnchor?.removeFromParent()
        placedAnchor = nil
        sceneRoot = nil
    }
}

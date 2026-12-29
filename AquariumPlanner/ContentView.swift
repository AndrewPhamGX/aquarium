import SpeciesData
import SwiftUI

enum PlannerMode: Equatable {
    case virtual
    case ar
}

struct ContentView: View {
    @State private var mode: PlannerMode = .virtual
    @State private var tank: Tank
    @State private var creatures: [Creature]
    @State private var loadError: String?
    @State private var debugLookID = ShrimpLookCatalog.cherryID
    @State private var debugColonyCount = ShrimpLookCatalog.defaultColonyCount
    @StateObject private var arController = ARSessionController()

    init() {
        do {
            let catalog = try SpeciesCatalog.loadBundled()
            let loadedTank = try Tank.twentyGallonHigh()
            _tank = State(initialValue: loadedTank)
            _creatures = State(initialValue: catalog.creatures)
            _loadError = State(initialValue: nil)
        } catch {
            let fallback = (try? Tank.twentyGallonHigh(stock: [])) ?? {
                preconditionFailure("The 20 gal preset must have valid dimensions.")
            }()
            _tank = State(initialValue: fallback)
            _creatures = State(initialValue: [])
            _loadError = State(initialValue: "Could not load the bundled tank data.")
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                switch mode {
                case .virtual:
                    VirtualTankView(tank: tank, creatures: renderedCreatures)
                        .id(sceneIdentity)
                case .ar:
                    ARTankView(tank: tank, creatures: renderedCreatures, controller: arController) {
                        mode = .virtual
                    }
                }
            }
            .navigationTitle("Aquarium Planner")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink("Credits") {
                        CreditsView()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if mode == .virtual {
                        Button("View in AR") {
                            mode = .ar
                        }
                    } else {
                        Button("Virtual view") {
                            mode = .virtual
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                statusBar
            }
        }
    }

    private var renderedCreatures: [Creature] {
        #if DEBUG
        if let look = ShrimpLookCatalog.creature(id: debugLookID) {
            return [look]
        }
        #endif
        return creatures
    }

    private var sceneIdentity: String {
        "\(debugLookID)-\(debugColonyCount)-\(tank.stock.map(\.count).reduce(0, +))"
    }

    private var statusBar: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(tank.name) high  \(Int(tank.lengthIn)) x \(Int(tank.widthIn)) x \(Int(tank.heightIn)) in")
            Text(String(format: "Calculated volume %.2f gal", tank.gallons))
            if let shrimp = renderedCreatures.first {
                Text("\(shrimp.commonName), \(shrimp.adultSizeLabel)")
                if shrimp.valuesArePlaceholders {
                    Text("Placeholder look values. Not sourced measurements.")
                }
            }
            #if DEBUG
            Picker("Look", selection: $debugLookID) {
                ForEach(ShrimpLookCatalog.all) { creature in
                    Text(creature.commonName).tag(creature.id)
                }
            }
            .pickerStyle(.menu)
            .onChange(of: debugLookID) { _, newID in
                applyDebugColony(lookID: newID, count: debugColonyCount)
            }
            Toggle("30 shrimp perf colony", isOn: Binding(
                get: { debugColonyCount == ShrimpLookCatalog.performanceColonyCount },
                set: { enabled in
                    debugColonyCount = enabled ? ShrimpLookCatalog.performanceColonyCount : ShrimpLookCatalog.defaultColonyCount
                    applyDebugColony(lookID: debugLookID, count: debugColonyCount)
                }
            ))
            #endif
            if let loadError {
                Text(loadError)
            }
        }
        .font(.footnote)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.ultraThinMaterial)
    }

    private func applyDebugColony(lookID: String, count: Int) {
        tank.stock = [StockItem(speciesId: lookID, count: count)]
    }
}

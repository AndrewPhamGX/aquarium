import SpeciesData
import SwiftUI

enum PlannerMode: Equatable {
    case virtual
    case ar
}

struct ContentView: View {
    @State private var mode: PlannerMode = .virtual
    @State private var tank: Tank
    @State private var species: [Species]
    @State private var loadError: String?
    @StateObject private var arController = ARSessionController()

    init() {
        do {
            let catalog = try SpeciesCatalog.loadBundled()
            let loadedTank = try Tank.twentyGallonHigh()
            _tank = State(initialValue: loadedTank)
            _species = State(initialValue: catalog.speciesList)
            _loadError = State(initialValue: nil)
        } catch {
            let fallback = (try? Tank.twentyGallonHigh(stock: [])) ?? {
                preconditionFailure("The 20 gal preset must have valid dimensions.")
            }()
            _tank = State(initialValue: fallback)
            _species = State(initialValue: [])
            _loadError = State(initialValue: "Could not load the bundled tank data.")
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                switch mode {
                case .virtual:
                    VirtualTankView(tank: tank, species: species)
                case .ar:
                    ARTankView(tank: tank, species: species, controller: arController) {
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

    private var statusBar: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(tank.name) high  \(Int(tank.lengthIn)) x \(Int(tank.widthIn)) x \(Int(tank.heightIn)) in")
            Text(String(format: "Calculated volume %.2f gal", tank.gallons))
            if let fish = species.first(where: { $0.id == SpeciesCatalog.placeholderFishID }) {
                Text("\(fish.commonName), \(fish.adultLengthLabel)")
            }
            if let loadError {
                Text(loadError)
            }
        }
        .font(.footnote)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.ultraThinMaterial)
    }
}

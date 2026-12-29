import SwiftUI

struct CreditsView: View {
    var body: some View {
        List {
            Text("Milestone 2 uses a procedural cherry shrimp colony. No third-party models, photos, or species data are bundled.")
            Text("See CREDITS.md in the repository for the attribution table.")
        }
        .navigationTitle("Credits")
    }
}

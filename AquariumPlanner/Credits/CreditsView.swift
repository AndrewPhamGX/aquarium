import SwiftUI

struct CreditsView: View {
    var body: some View {
        List {
            Text("Milestone 0 uses a procedural placeholder fish. No third-party models, photos, or species data are bundled yet.")
            Text("See CREDITS.md in the repository for the attribution table.")
        }
        .navigationTitle("Credits")
    }
}

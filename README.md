# Aquarium Planner

Aquarium Planner is a portfolio iPhone app for planning a shrimp tank. You build a 20 gal high tank (24 x 12 x 16 in) in 3D and view it in AR at real size. The app is fully offline. It has no backend, no accounts, and no API keys.

Milestone 2 replaces the placeholder fish with a code-generated cherry shrimp colony. The default colony is 10 cherry shrimp. A debug build can switch among five placeholder looks and a 30-shrimp colony for the frame-rate check.

## Requirements

- A Mac with Xcode that includes the iOS 27 SDK
- An iPhone running iOS 18 or later. The test device is an iPhone 16 Pro Max
- A free Apple ID personal team
- Developer Mode enabled on the iPhone

AR world tracking does not run in the Simulator. Use a physical iPhone.

## Open and run

1. Clone this repository.
2. Open `AquariumPlanner.xcodeproj` in Xcode.
3. Select the **AquariumPlanner** target.
4. Open **Signing & Capabilities**.
5. Set **Team** to your personal team. Leave the bundle identifier as `com.andrewphamgx.AquariumPlanner` unless Xcode reports a conflict.
6. Connect the iPhone and select it as the run destination.
7. If Xcode asks, enable Developer Mode on the iPhone: **Settings > Privacy & Security > Developer Mode**. Restart the phone if iOS asks.
8. Press Run.
9. On first AR launch, allow camera access.

The project is generated from `project.yml` with XcodeGen. You do not need XcodeGen to open or build. If you change `project.yml` or add files under `AquariumPlanner`, run `xcodegen generate` and commit the updated `.xcodeproj`. Generation runs `scripts/fix-local-package-backlinks.py` so `SpeciesData` and `Scene3D` keep their local package references.

## Free provisioning

A free Apple ID personal team can install the app on your device. The provisioning profile expires after 7 days. When the app stops launching, open the project in Xcode and run it again.

## Tests you can run on a Mac or on Linux

`SpeciesData` is Foundation-only. From the repository root:

```bash
cd Packages/AquariumKit
swift test
```

These tests cover tank volume, inch-to-meter bounds, shrimp look decoding, the crawl colony, the AR placement state machine, and raycast point mapping. They do not run RealityKit or the iOS app.

To confirm the Xcode project still points both package products at `AquariumKit`:

```bash
python3 scripts/check-package-product-refs.py
```

## License

Andrew Pham's source code is MIT licensed. See `LICENSE`.

Species data, photos, and 3D models are not covered by the MIT license. Their licenses are listed in `CREDITS.md`. Milestone 2 ships a procedural shrimp and no third-party assets.

# Agent lessons

Hard-won rules for this repo. Cursor and other coding agents read this automatically. Each lesson is a one-line symptom, its cause, and the fix.

## Lessons

1. **iOS code called verified after `swift test`**
   - Symptom: RealityKit, ARKit, or app code is reported as compiling after a Linux test run.
   - Cause: Linux CI and cloud runners cannot compile RealityKit, ARKit, or iOS code.
   - Fix: Never call iOS code verified from `swift test` alone. The macOS `xcodebuild` CI job, or Andrew's Xcode, is the only compile check. The macOS CI job compiles only the iOS 26 fallback path. The iOS 27 path is checked only by Andrew's Xcode 27.3 build. A green CI check is not full iOS coverage.

2. **`Scene3D.material` / `ShrimpMeshes` compile error**
   - Symptom: A helper in the same file is invisible to another type.
   - Cause: Swift `private` is scoped to the type plus its same-file extensions. A separate struct in the same file cannot reach it.
   - Fix: Use `fileprivate` for helpers shared across types in one file.

3. **iOS 27-only APIs fail to compile on CI**
   - Symptom: `ARSession.viewRotationAngle` or `ARFrame.displayTransform(viewRotationAngle:viewportSize:)` breaks the macOS build. If the `#available(iOS 27.0, *)` guard is dropped, Xcode 27 on Andrew's Mac refuses to build it because the app targets iOS 18, while CI stays green.
   - Cause: The deployment target is iOS 18, and GitHub runners ship Xcode 26.6.
   - Fix: Guard with both `#if compiler(>=6.4)` and a runtime `if #available(iOS 27.0, *)`, then one fallback after.

4. **A test goes green after the limit moves**
   - Symptom: A failing assertion is loosened, dropped, or weakened when a test moves into the matrix.
   - Cause: The suite was changed to match the current result.
   - Fix: Never loosen a test tolerance or drop an assertion to get green. Moving a test into the matrix must not weaken it. If a limit cannot be met, report the measured number.

5. **Shrimp freeze in `idlePicking`**
   - Symptom: A reverted pose leaves the shrimp stuck.
   - Cause: The revert skipped the behavior and phase timers.
   - Fix: A reverted pose must still advance the behavior and phase timers.

6. **A round trip is counted as stuck**
   - Symptom: A shrimp that leaves and returns is flagged still.
   - Cause: Stillness used start-to-end distance.
   - Fix: Measure the max distance from the window start, so a round trip does not count as stuck.

7. **Behavior changes with frame rate**
   - Symptom: The same colony looks different at 15 fps and 60 fps.
   - Cause: A per-frame step ignored `dt`.
   - Fix: Scale every per-frame step with `dt`.

8. **A PR is merged with red checks**
   - Symptom: `main` would take a failing required check.
   - Cause: Merge happened before CI finished green.
   - Fix: Never merge a red PR. Turn on required checks for main: require the iOS build check now, and add `test` once main is green. Until Andrew confirms the rule is on, don't assume GitHub will block a red merge.

9. **Default `swift test -c release` is slow**
   - Symptom: Every PR runs the full shrimp matrix.
   - Cause: Long tests kept every seed in the default suite.
   - Fix: Keep two fixed seeds per long test. The full matrix (`SHRIMP_FULL_MATRIX=1`) runs nightly and on `workflow_dispatch`, not per PR.

10. **A recovered known issue stays silent**
    - Symptom: A case that starts passing is never reported.
    - Cause: `withKnownIssue` sat behind an `if`.
    - Fix: Wrap the assertion with `withKnownIssue` unconditionally, so a recovered case gets reported.

11. **Unrelated fixes share one PR**
    - Symptom: Review mixes two jobs.
    - Cause: Fixes were bundled.
    - Fix: One PR, one job.

12. **Reported test counts do not match the pushed commit**
    - Symptom: A count comes from a dirty tree or an earlier run.
    - Cause: The suite was not rerun on the commit that was pushed.
    - Fix: Only report test counts from a clean run of the pushed commit.

13. **Visual shrimp behavior is tuned by tightening numeric limits**
    - Symptom: Test bounds get stricter to chase a look on the phone.
    - Cause: Numeric limits were used as a stand-in for what Sanji sees.
    - Fix: Tune visual behavior from a short phone screen recording with Sanji. Do not tighten numeric test limits for that. Sanji gives visual and motion targets once, before the build starts.

14. **Rendered shrimp clips gravel or glass while tests show zero penetration**
    - Symptom: Tests show zero penetration, but the rendered shrimp clips the gravel or glass.
    - Cause: Rendering and collision used separate shape definitions.
    - Fix: Build both from `ShrimpBody` only, and test the parts that actually render.

15. **A half-open water range displays as an exact value**
    - Symptom: `{min: 6.5, max: nil}` formats as `6.5`, and `{min: nil, max: 8}` formats as `8`.
    - Cause: The formatter treated a missing bound as if the known bound were the whole range.
    - Fix: Format a lone min as `≥ min` and a lone max as `≤ max`. Equal min and max stay a single value. Both missing stay `Unknown`.

16. **A test locks in a known data gap**
    - Symptom: The catalog test asserted `interbreedGroup == nil` for every species.
    - Cause: The assertion copied the placeholder JSON instead of the intended grouping.
    - Fix: Do not lock in a known data gap with an assertion. Assert the intended data: the three Neocaridina davidi share one group, and both Caridina have none.

17. **A test does not exercise what its name claims**
    - Symptom: A test named for RealityKit entities or the 30-shrimp toggle only checks a Foundation count, or an unused helper is added as coverage.
    - Cause: Scene3D does not compile in the Linux suite, so the test asserted a stand-in and the name overclaimed.
    - Fix: Name the test for the code it actually runs. If the check needs built entities, run it where Scene3D compiles. Do not add an unused entity-count API as coverage.

18. **The portrait start view crops the tank**
    - Symptom: The fit test passed while a tall tank's top corners sat outside the view.
    - Cause: Start distance used only projected width, and the visibility check ignored y.
    - Fix: Start distance is the farther of the width fit and the height fit. Each fit keeps that axis at most 84% of the view and keeps every corner inside the view on that axis.

19. **Zooming back in does not restore the pitch**
    - Symptom: After zooming out near the floor, zooming back in leaves the camera at the raised pitch.
    - Cause: Clamp wrote the floor pitch over the pitch the user chose.
    - Fix: Keep the chosen pitch during zoom, and apply the floor clamp to the drawn camera. Orbit also clamps the chosen pitch to the floor.

20. **Dragging up from below the floor does nothing**
    - Symptom: After dragging the camera below the floor, dragging back up leaves the view still for a long stretch.
    - Cause: Orbit stored a pitch below the floor clamp, so the drawn camera stayed at the floor until the stored pitch rose back above it.
    - Fix: Orbit clamps the chosen pitch to the floor minimum. Zoom leaves the chosen pitch alone so zooming back in restores it.

21. **A sideways drag forgets the chosen pitch**
    - Symptom: After zooming out near the floor, a mostly sideways drag with a little finger wobble makes zooming back in keep the raised pitch.
    - Cause: Each frame treated any nonzero vertical wobble as a pitch change and clamped the chosen pitch to the floor.
    - Fix: Decide the drag axis once after the finger has moved 10 pt. If `|dy| < 0.5 * |dx|`, lock that drag to yaw until the finger lifts.

## Security

1. **API keys or tokens in the repo**
   - Symptom: A secret lands in source, CI, or docs.
   - Cause: A cloud or server key was added even though the app is offline.
   - Fix: No API keys or tokens in the repo. All AI runs on the phone.

2. **A workflow can leak secrets or run untrusted code with write access**
   - Symptom: A workflow has write permissions, `pull_request_target`, or a floating action tag.
   - Cause: Default GitHub Actions settings are broader than this repo needs.
   - Fix: Every workflow sets `permissions: contents: read`, triggers on `pull_request` (never `pull_request_target`), and pins third-party actions to a full commit SHA.

3. **Training photos or third-party 3D models in git**
   - Symptom: Assets appear in the repository without a redistribution license.
   - Cause: The files were committed before the license was checked.
   - Fix: No training photos or third-party 3D models in git unless their license allows redistribution.

## How to add a lesson

When a bug costs a review round, add one entry in the PR that fixes it. Keep the same shape: one-line symptom, cause, and fix.

pstack's `correct` playbook can periodically mine chat history for repeated mistakes to add here.

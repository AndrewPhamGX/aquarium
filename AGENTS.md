# Agent lessons

Hard-won rules for this repo. Cursor and other coding agents read this automatically. Each lesson is a one-line symptom, its cause, and the fix.

## Lessons

1. **iOS code called verified after `swift test`**
   - Symptom: RealityKit, ARKit, or app code is reported as compiling after a Linux test run.
   - Cause: Linux CI and cloud runners cannot compile RealityKit, ARKit, or iOS code.
   - Fix: Never call iOS code verified from `swift test` alone. The macOS `xcodebuild` CI job, or Andrew's Xcode, is the only compile check.

2. **`Scene3D.material` / `ShrimpMeshes` compile error**
   - Symptom: A helper in the same file is invisible to another type.
   - Cause: Swift `private` is scoped to the type plus its same-file extensions. A separate struct in the same file cannot reach it.
   - Fix: Use `fileprivate` for helpers shared across types in one file.

3. **iOS 27-only APIs fail to compile on CI**
   - Symptom: `ARSession.viewRotationAngle` or `ARFrame.displayTransform(viewRotationAngle:viewportSize:)` breaks the macOS build.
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
   - Fix: Never merge a PR with red checks. `main` is protected by required checks.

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

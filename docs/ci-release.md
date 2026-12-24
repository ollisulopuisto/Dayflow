# CI and hotfix builds

## Routine CI

**Build macOS app** runs the full `DayflowTests` suite on every pull request, on pushes to `main` and `koti-batching`, and once a week. Running the tests takes well under a minute; almost all of the job is compiling, so there is no reduced selection. Pushes that only change documentation do not start it. If a newer commit arrives while a run is queued or in progress, GitHub cancels the older run.

**Release guard tests** runs every Python test in the repository on every pull request and push to `main`. `scripts/ci/run_python_tests.py` finds the `test_*.py` files itself and fails if one of them runs no tests. Run the same command locally before pushing.

**Launch check** builds the Release app with an update feed and starts it, on pull requests that change Sparkle, app startup or the release scripts. `scripts/ci/launch_check.sh` needs the app to stay up, show a window and start Sparkle. The release workflow runs the same script before it publishes anything. Unit tests cannot replace it: they run a Debug build, where updates are off.

CI skips the UI test target, whose runner is not configured for this headless workflow.

GitHub sometimes has no Mac for a job and cancels it, which shows as a failed run. **Re-run jobs that got no runner** starts those again, up to five times. It leaves every other failure alone. The release workflow is not included, because only the owner may start it.

## Urgent build without waiting for unit tests

From **Actions → Build macOS app → Run workflow**, choose the branch containing the hotfix. Leave the box unchecked to run tests and build/package a Release artifact, or enable **Skip unit tests for an urgent hotfix artifact build** to build/package without tests. The artifact is available on the workflow run.

## Hotfix DMG release

For a distributable DMG, update the version and push a `v*` version tag. The **Release macOS DMG** workflow builds the DMG directly from that tag and does not wait for the branch unit-test workflow. This is the fastest release path. Manual release dispatches must also target a `v*` tag; dispatching from a branch is rejected before the build starts.

## CodeQL security analysis

GitHub currently runs its separately managed default CodeQL setup for Swift, Python, and Actions. Its Swift job took about 7.5–12.5 minutes on recent runs. The local workflow's documentation filter and concurrency cancellation do not affect those CodeQL runs. Changing their triggers or adding concurrency requires switching CodeQL from default setup to an advanced workflow in the repository's **Settings → Security → Code scanning**; the default setup is not configured by files in this repository.

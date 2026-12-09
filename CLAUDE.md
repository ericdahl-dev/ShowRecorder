# ShowRecorder: notes for agents

## TestFlight is live (since 2026-10-07)

- App Store Connect app record `ShowRecorder`, bundle ID `dev.ericdahl.ShowRecorder`, team `5HR8E5CWR7` (a paid team, although Xcode labels it "Personal Team").
- Pushing a `vX.Y.Z` tag runs `.github/workflows/release.yml`: it archives the iOS app, signs it with a fixed Apple Distribution certificate (secrets `DIST_CERT_P12_BASE64` and `DIST_CERT_PASSWORD`; see docs/DEVELOPING.md), runs `scripts/preflight.sh` on the archive and uploads to TestFlight. Builds so far: `v0.1.0`, `v0.1.1`, `v0.1.2`. The section "Releasing to TestFlight" in docs/DEVELOPING.md has the details and a table for reading a failed upload.
- A tag uploads two builds: iOS, and macOS once the Mac Installer Distribution secrets (`MAC_INSTALLER_CERT_P12_BASE64`, `MAC_INSTALLER_CERT_PASSWORD`) exist; without them the Mac job warns and skips (#374). The macOS platform was added to the app record on 2026-10-12. Run `PLATFORM=macos scripts/preflight.sh` to check the Mac app.
- The build number is `run_number.run_attempt`; the marketing version comes from the tag. Never edit `CURRENT_PROJECT_VERSION` in `project.yml` for a release.
- Secrets (`ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8`, `DEVELOPMENT_TEAM`) are GitHub repo secrets, sourced from Infisical project `showrecorder` (`prod`). The key must be an **Admin** App Store Connect key (it fetches the App Store profile). Never print or commit them.
- Run `scripts/preflight.sh` before anything that touches the icon, Info.plist, the privacy manifest or entitlements.
- The Demo signal is compiled into Release but offered only in Debug and TestFlight builds, never the App Store build (`DemoSignalAvailability`).

## Shared code lives in ShowKit (since 2026-12-02)

AudioIO, CoreAudioIO, BroadcastWave, OSC, MixerLink, AutoGain, Telemetry, Destinations, TakeFile and Shows moved to
[ericdahl-dev/ShowKit](https://github.com/ericdahl-dev/ShowKit) with their history (ShowKit#3), shared with SoundcheckPlayer.
ShowRecorderKit keeps Recording, ShowReport, ProjectExport, TakeActivity, WatchRemote and TelemetrySinks, and depends
on ShowKit at an exact version (`Packages/ShowRecorderKit/Package.swift` and `project.yml`, kept the same). A change to
shared code is a ShowKit PR and release, then a version bump here. The mixer simulator's scenes are copied in ShowKit's
`Tests/MixerLinkTests/Scenes/`: change both. Release branches cut before the move (`release/1.1`, `release/1.2`) keep their
own copy; port a fix to them by hand.

## Rules

- Do not push a release tag unless Eric asks for it in this conversation; a tag uploads a build to his testers.
- CI must be green on `main` before a tag. Tag a commit that is on `main`.
- Tag gate (Eric, 2026-10-13): changes to the real-time audio path (ADR 0002), or checked only in the Simulator or by tests (e.g. the watch remote, TakeSequencer), need a real-device Take from a TestFlight build before that build goes to External testers. Tag such a release internal-only (the annotated tag message contains `[internal]`), let Eric record his Take from the internal TestFlight build, then promote it with `scripts/testflight_promote.py vX.Y.Z` (docs/DEVELOPING.md). Name those changes when asking Eric about a tag, and put them first in the release notes' "What to try".
- Availability levels for risky new features (Eric, 2026-10-13): ship them hidden behind an availability rule (like `AutoGainAvailability`, `DriveOnlyAvailability`, `DemoSignalAvailability`), at one of three levels: Debug only, Debug + TestFlight, or everyone. Moving a feature up a level is its own one-line PR, after Eric has tried it on a device.
- Refactors that can't be hidden behind a rule (e.g. #85, the real-time path) merge right after a tag, never right before one, so they run on `main` as long as possible before the next tag.
- **Release branches** (since 2026-10-12): `release/1.0` was cut from `v1.0.1`, and `release/1.1` from `v1.1.18` (2026-10-31, when iOS 1.1 went to App Review). A fix for a version in review goes to main first, then is cherry-picked onto `release/X.Y` and tagged there (`v1.1.19`, …), with CI green on that branch. New features go only to main and ship in that version's patch tags. `release/1.2` was cut when 1.2 went to the App Store (its fixes are tagged there: `v1.2.15`, `v1.2.16`, …), and main moved to 1.3 (`v1.3.0`, 2026-12-02). When 1.3 goes to App Review, cut `release/1.3` the same way and move main to 1.4. Never merge main into a release branch.
- Eric tests on a real iPhone through TestFlight. Say plainly when something has only been checked in the Simulator or by tests.
- A single pull request: after its Reality Checker pass, `gh pr merge --auto --squash`. A stack lands with `gh stack merge` (next rule).
- Small stacked PRs (Eric, 2026-10-13; GitHub stacks since 2026-12-05): split a feature or refactor into small PRs that build on each other whenever the work allows, as one GitHub stack (`gh stack`), without auto-merge. Run the Reality Checker once on the top of the stack (after a fix, only on what changed), show Eric a preview of anything visual, then land the whole stack with `gh stack merge --yes --squash`. Every merge to `main` deploys the site, so one landing means about one deploy. Before the first one in a repo, check that stacked PRs are enabled (`gh stack submit --auto --open` exits 9 if not; without `--open` it makes draft PRs, which `gh stack merge` refuses) and that the required spelling check runs on stacked PRs that don't target `main` (on 2026-11-07 it ran only on PRs that already targeted `main`); tell Eric if either fails. After `gh stack push` updates two branches at once, the upper PR's Page dates check (and so the required "Test and build") can fail against the lower branch's old head though nothing is wrong; push an empty commit to the upper branch so CI runs again (stack 1360, 2026-12-06).
- Every change gets a Reality Checker review before it merges (Eric, 2026-12-05).
- Before a PR, `VERIFY_QUICK=1 ./scripts/verify.sh` must pass (spelling, vocabulary, package tests, the site); CI runs the macOS and iOS app builds. Run the full `./scripts/verify.sh` instead when the change touches `App/`, `project.yml` or `ShowRecorder.xcodeproj/` (quick mode compiles none of the app), or when CI fails (Eric, 2026-10-13: lean on CI).
- Two heavy builds at a time on this Mac (one since 2026-10-13, two since 2026-10-15): `verify.sh`, `swift build`/`swift test` and `xcodebuild` share two build slots (the `scripts/bin` shims; see docs/DEVELOPING.md). `SHOWRECORDER_BUILD_SLOTS=1` goes back to one at a time, e.g. if timing tests flake under load (#646, #652). Run them as background tasks: a build waiting its turn can pass the 10-minute command timeout.
- Simulators (since 2026-10-13): boot one only to run or screenshot the app, at most one device (or one iPhone and watch pair) at a time across all sessions. Shut it down, and delete any you created, as soon as you're done. Builds and tests never need one booted. Each booted Simulator adds hundreds of processes.

## Links we post (Eric, 2026-11-03)

- Every showrecorder.app link written for a post, reply, email or message is tagged, so PostHog (Owned Sites, filter `$host`) shows which one sent the visit: `https://showrecorder.app/mixers/x32?utm_source=facebook&utm_campaign=<group-or-post>`. Use `utm_source` for the place (facebook, reddit, email, forum) and `utm_campaign` for the post, short and lowercase.
- End the link with a space or a line break, never a word or punctuation stuck to it. On 2026-10-28 a Facebook post ran the link into "Tell", and visitors got `/mixers/x32Tell`, a 404. nginx now redirects such mixer addresses (#1025), but no other page is covered.
- An App Store link in a post gets App Store Connect campaign tags (`ct=`, `pt=`) instead, so its downloads are counted (#540).

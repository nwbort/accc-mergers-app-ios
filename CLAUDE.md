# CLAUDE.md

Guidance for Claude when working in this repository.

## What this is

The iOS app for mergers.fyi (the `nwbort/accc-mergers` repo), a port of the
Android app (`nwbort/accc-mergers-app`). It reads the site's generated JSON
from `https://mergers.fyi/data/`; there is no backend. iOS 18 and up, SwiftUI,
Swift 6.

The rules are ports, and must be kept in step with both the site and the
Android app: status and outcome wording (`MergersKit/Status.swift`, from the
site's `mergerStatus.js`/`mergerOutcome.js`), tracked-event keys
(`TrackedEvents.swift`, from `TrackingContext.jsx`: keys decide what counts as
news), the manifest hash (`Manifest.swift`, the site's
`scripts/generate/data_manifest.py`; pinned in the tests), party shards
(`Parties.swift`, FNV-1a, `utils/shard.js`), industry division files
(`Industries.swift`, `utils/industryDivision.js`), recent event types
(`RecentEventTypes.swift`), the digest (`Digest.swift`, `Digest.jsx`) and the
push topics (`Services.swift`, `scripts/push/fcm.py`). The tests use the same
data snapshot and golden fixtures as the Android app's `LogicTest`, pinned to
6 Nov 2026; when one changes there, change it here.

The follow check (`Tracker.sync`) is the Android `Tracker.kt`: manifest first,
auto-follow phase 2, forward refilings, awaited ids, industry events. It runs
when the app opens, from a `BGAppRefreshTask` (`BackgroundCheck`), and on a
silent push (`Push`, Firebase, inert without `App/GoogleService-Info.plist`).

Native over faithful: where iOS has its own way (tab bar with a search tab,
swipe actions, context menus, `ShareLink`, Safari's sheet, SF Symbols for the
outcome shapes, `ContentUnavailableView`), use it, rather than copying the
Android look.

## Building and testing

There's no Mac. `MergersKit` builds and tests on Linux:
`swift test --package-path MergersKit` (a Swift 6 toolchain; the swift.org
tarball for Ubuntu works). The app and widgets only build in CI
(`.github/workflows/build.yml`, macOS runner, XcodeGen then `xcodebuild`).
After pushing, check the run, read `build-logs` if it's red, and look at the
`screenshots` artifact after UI changes
(`gh api repos/nwbort/accc-mergers-app-ios/actions/artifacts/<id>/zip`).

The app target uses `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`; the widget
extension and MergersKit don't. Callbacks from Objective-C APIs (Firebase,
BackgroundTasks) are `@Sendable` closures that hop to the main actor.

## Commits

Don't credit Claude in anything pushed to GitHub: no `Co-Authored-By: Claude`
trailer, `Claude-Session:` line or other attribution in commit messages, and
no "Generated with Claude Code" line or session link in pull requests.

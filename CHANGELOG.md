# Changelog

## [Unreleased]

### Added
- Updates: published release builds now update themselves from this fork's own feed. Dayflow checks every hour, installs a new version by itself and relaunches; Check for Updates… does it at once. Updates are signed with the fork's own key. Draft builds are never offered. The first build with the feed has to be installed by hand. No analytics ID is sent with the check.
- Builds without a feed (built locally or by the upstream rebuild) grey out Check for Updates… instead of failing.

### Changed
- Settings and the update windows show the build number after the version, as in 2.9.9 (182.69.1). Every build of this fork is 2.9.9, so an update was impossible to see.
- Site icons on timeline cards come only from Google's icon service, and only when Settings allows any network. Dayflow no longer contacts the sites themselves, and only the registered domain is sent, so a few sites on subdomains show their parent's icon.
- Month view search shows its hits: days with a match get an accent border and the matching time with a magnifying glass, other days fade, and a line above the grid gives the number of matching days or says nothing matched ("Searching…" until the current query's results arrive, so an earlier query's hits never show under a new one). When typing pauses, the matching days pulse once; Reduce Motion keeps the highlight without the pulse.
- The menu bar follows the Selkeä menu rules (app menu, Edit, View, Go, Recording, Window, Help; there is no File menu because Dayflow has no file commands): View holds the sections and timeline zoom, a new Go menu holds Today and the previous/next day, week or month, and a new Recording menu holds Pause Dayflow (with the pause lengths in a submenu), Resume Dayflow and Open Recordings. The Recording items are disabled, not hidden, when they cannot run. While paused, Pause Dayflow changes the pause length without resuming capture first. Every menu title is translated into all supported languages.
- View Release Notes appears once, in Help, with Shift-Command-N. Check for Updates… stays in the app menu, and the status-bar menu item now has the same ellipsis.
- Reset Onboarding… moved from the app menu to Help. It now asks before it quits, with Cancel as the default button for Return and Escape, and Shift-Command-R no longer resets onboarding without warning.

### Removed
- Dead code: about 8,000 lines and 45 strings nothing used, and the videos and pictures left over from Flow. The app is about 70 MB smaller.
- Everything paid: Dayflow Pro and Plus, trials, billing, referral rewards, the Dayflow account and sign-in, and the hosted AI provider and hosted Daily recap that needed them. Settings no longer has an Account tab and onboarding no longer offers a plan. Published builds of this fork never had an address for that service, so nothing that worked is lost. Every remaining feature is free; Claude, ChatGPT, Gemini, OpenAI-compatible endpoints and local models work as before.
- A saved setup that used Dayflow Pro switches to its backup provider, or to Gemini when there is none. Old Daily recaps stay readable.

### Security
- AI prompts and answers are no longer saved in the database. Every call used to store up to 64 KB of each for good, screen text included. The log now says only how a call went, for two weeks, and what was stored before is deleted after launch.
- Pictures in chat replies show an icon and the site's name instead of loading by themselves. A reply steered by text on screen could have sent private text out in a picture's address.
- AI requests obey the network setting. They used their own connection, which skipped it. If the setting doesn't cover your provider, Dayflow asks once and comes forward to do so.
- The Daily brief's to-do run blocks browser and page-fetching connectors, and any connector call that contains a web address.
- Codex always runs in its read-only sandbox, also when your own Codex settings allow writing.
- Links in timeline cards open only web pages, not files or other apps.
- The Mac's name, error text and AgentPlayback's output are no longer part of any analytics event. Builds of this fork have no analytics key, so none were sent.
- A program that connects to Dayflow's edit socket and stays silent is dropped after five seconds.
- The Studio queue refuses to start with the template's placeholder token and deletes failed batches, screenshots included, after a week.
- The daily rebuild on an upstream release builds with read access only; a separate job publishes.
- Dashboard chat with Claude no longer runs with every permission on the Mac. It can only query the Dayflow database, read-only, through one small script; Claude refuses any other command. Text that was on screen, such as a web page, could otherwise have told the chat to run something. The chat no longer loads your own Claude Code settings.
- The Agents view runs one checked version of AgentPlayback (1.2.1) instead of whatever is newest on npm.
- The Daily brief with Claude no longer reads your connected services and opens web pages in the same run. The to-do list reads mail, Slack and agent transcripts but can't open a page; the reading and news sections open pages but see only the timeline cards.
- The Studio queue token and the local model's API key moved from the app's settings file to the Keychain. Saved values move over by themselves. If the Keychain refuses to delete a key, removing the provider stops with a message instead of leaving the key behind.
- Workflows pin GitHub's actions to exact commits, and the test build can no longer write to the repository.

### Fixed
- Choosing 1080p in Settings > Storage now sticks and is what gets recorded. The choice was saved as 720p and captures were capped at 720p, so the menu was back at 720p after a restart. Anyone who chose 1080p before has to choose it once more. The disk estimate below it was also six times too high.
- With Show Dock icon off, clicking Dayflow in the Dock made the icon vanish and come back without opening the window. The click no longer hides the icon first, and the window can be opened even when Dayflow started without one, as after an update.
- Scrolling the timeline redraws only the cards coming into view and the hours label. It used to redraw the header, the side panel and the whole grid each time a card passed the label at the bottom.
- Cards that slide under a still pointer in Day no longer flash their highlight; it waits 0.12 seconds, as in Week.
- Finding a recording's screenshots uses a database index instead of reading every row, and cleaning up recordings no longer loads one path per screenshot.
- Splitting one activity into several cards no longer counts as missing time. The check rejected correct splits, cards ending up to three minutes early and splits across midnight, so Codex, Gemini and OpenAI-compatible providers were asked again or failed for nothing.
- The first-use consent prompt names OpenRouter, Requesty and SiliconFlow for the addresses their presets use, instead of "your OpenAI-compatible endpoint".
- The Daily brief no longer tells Codex and Gemini to use a tool only Claude has.
- Codex runs quote every value in the command, so an MCP server name with a space or quote in it can't break the run.
- Go back to Sparkle 2.7.3, which keeps the 2.7.2 installer hardening. Build 182.66.4, the first with Sparkle 2.9.5, did not stay open on one Mac; the cause is not known, and the same build runs on a clean Mac. Release builds must now start and stay up before they are published.
- Import the upstream v2.9.11 Codex fix: Dayflow no longer passes `-c rmcp_client=false` or `--full-auto`, which Codex 0.175 and later reject, so Codex runs no longer fail at start. The fork keeps its own version, build number and update feed.
- With the Dock icon hidden (menu-bar mode), focusing the main window from a window switcher left Finder's menus in the menu bar because accessory apps never own it. Dayflow now runs as a regular app while the main window is on screen and returns to accessory mode when the last window closes, so the Dayflow menu and shortcuts are reachable whenever the window is in front.

## [2.9.9] - 2026-11-25

### Changed
- Command-Q, ordinary Quit and status-bar Quit now ask for confirmation, then stop Dayflow instead of hiding while recording. Cancel keeps recording; the dialog explains Command-W/red close button only closes the window. Command-H hides with recording continuing; the special Option-Command-Q shortcut is removed. App-menu shortcuts share one registry.

## [2.9.8] - 2026-11-25

### Changed
- Import upstream v2.9.8 provider retry fixes and recorded-timezone/DST handling.
- Add batch timezone and card offset columns with legacy offset backfill.
- Preserve fork rules-only local privacy masking, fail-closed capture, pending-capture accounting, timeline day clipping and week macroblocks.
- Keep upstream model downloads, helper process and upstream binary update feed disabled.

## [2.9.2] - 2026-11-23

### Fixed
- Repair upstream sync ancestry and merge newer provider retry/cancellation and availability fixes without restoring Flow, support chat, paid Privacy Shield or remote link previews.
- Preserve provider consent, header-only API keys, disk-backed screenshot videos, timeline search and bounded local frame processing during the merge.

## [2.9.1] - 2026-11-21

### Changed
- Onboarding follows the appearance setting: the warm backdrop, setup cards, provider setup, permission steps and sidebar use adaptive colors in dark mode instead of staying light-only.
- Agents and Chat follow dark mode: the tool-call bubbles, workstream blobs, status chips, highlight pills, thread cards and the tab's cream canvas use adaptive colors that switch with the appearance setting.

### Fixed
- Dark mode sweep: the Timeline review overlay (backdrop, cards, pills, rating row and summary), the Settings > Account plan cards and sign-in sheet, and the Daily Brief page base and wash now resolve per appearance instead of staying light. The plan cards no longer stay light "like printed cards"; their glow artwork is deepened by a dark wash. Rating, category, status and brand accent colors are unchanged, and the Daily Brief menu-bar notice keeps its painted card artwork in both modes.
- Daily Brief docket dark mode: the docket's cream cards, menus, pop-ups, pills and summary card now resolve per appearance through DocketColors, matching the shared dark card and panel family. The page background uses the dark window gradient, the prompt fade matches the card color, and the summary halo and "submitted" veil become a warm glow instead of a white bloom. Avatar gradients, app icons and the peach call-to-action are unchanged.
- Week view dark mode: the application-network nodes, interaction-graph badge shells and legend, Sankey ribbon washes, and work/distraction pills no longer use light-only fills. Category chips re-tint their border hue at low alpha in dark mode, near-black Sankey ribbon tints are lifted, and dark-only variants of the pictogram glyphs (cube, bars, bullseye) stay visible on dark shells. Brand glyph colors are unchanged.
- Dark mode for the What's New sheet, the video player modal and the screenshot slideshow: white cards, headers and scrubber surfaces now use the dark panel color, dark text follows the appearance, and the What's New survey text editor and placeholder resolve per appearance. The settings status-idle dot is visible in dark mode. Colored buttons, scrims and on-video chips are unchanged.
- A browser the privacy check cannot inspect is still hidden, but the placeholder now says why (for example "Automation not allowed"), the cause is logged without any URL, and the check is retried once first. Helium needs Automation allowed for Dayflow in System Settings > Privacy & Security > Automation.

## [2.9.0] - 2026-11-11

### Pending changes
- Highlight search terms inside activity titles and descriptions while preserving markdown and text selection.
- Keep Month bars at their full lengths during search and dim nonmatching portions. Double-click a matching category segment to open its first match in Day, selected and scrolled to its time.

### Changed
- Sync upstream v2.9.0: local Privacy Shield, browser privacy categories and docket thread handoffs.
- Replace the paid, backend-downloaded Privacy Shield with a local rules-only shield: no account, plan or network; pattern rules hide passwords, API keys, private keys, setup keys, seed phrases, cards and IBANs in screenshots.
- Hide the Privacy Shield footer toggle by default, like the dropped Flow UI: `defaults write teleportlabs.com.Dayflow privacyShieldUIEnabled -bool true` and a relaunch brings it back. While the toggle is hidden the shield stays off. Launch also removes any privacy model downloaded by earlier builds from Application Support.
- Keep the fork's first-send provider consent, disabled Flow/support chat, timeline search, idle capture and upstream updater restrictions.

### Fixed
- Resolve the source and release metadata conflicts blocking daily upstream sync. Keep monotonic fork build number 178.
- Apply Privacy Shield to captured sample buffers before storage while retaining zero-copy capture when it is off, and keep capture-generation checks on both storage paths.

## [2.8.4] - 2026-11-11

### Fixed
- Week view shows the whole day again while scrolling: the visible-card window now tracks the scroll position through timeline-pane geometry, so afternoon and evening cards appear instead of the grid stopping in the early afternoon.

## [2.8.3] - 2026-11-10

### Fixed
- Keep Xcode's version and build settings in sync with the app's 2.8.3 / 175 bundle metadata; the release contract test now follows the current changelog version instead of remaining pinned to 2.8.1.

### Added
- First-send consent for external AI providers: before Dayflow first sends data to Claude, Codex/ChatGPT, Antigravity, Google Gemini, Dayflow Cloud, or an OpenAI-compatible endpoint, a blocking prompt names the provider, the destination, and what is sent (screenshots, extracted text, prompts). Allowing is remembered per provider; declining sends nothing and asks again next time. Covers the agent CLIs, which talk to the network directly and bypass the network scope gate.

## [2.8.2] - 2026-11-10

### Removed
- Disable Flow entirely: the Flow tab, menu bar pill, distraction nudges, waitlist and access-code signup, and its WKWebView (which loaded dayflow.so and used the microphone) are gone, along with the audio-input entitlement and microphone usage description.
- Remove the in-app Support chat and bug report web views, which loaded dayflow.so and third-party scripts at launch.
- Remove the Twitter/X embed from the What's New sheet; social previews now render as a local card that opens the link in the browser. What's New content itself has always been built from the bundled changelog, not fetched remotely.

## [2.8.1] - 2026-11-08

### Fixed
- Reject unsafe Studio queue acknowledgment paths and return controlled errors for cyclic links or filesystem failures.
- Make release notes available from the Help menu as well as the app menu.

### Build
- Build and verify the release app for Apple Silicon only.

## [2.8.0] - 2026-11-07

### Changed
- Integrate upstream v2.8.0, including accessibility capture and the new permissions flow.
- Keep the fork's timeline search, card windowing, frame-reader cleanup and disabled upstream updater.

### Fixed
- Resolve upstream release merge conflicts that blocked the scheduled build.

## [2.7.42] - 2026-11-07

### Build
- Rebuild the v2.7.41 app code as a fresh signed and notarized release.

## [2.7.41] - 2026-11-06

### Fixed
- Keep App Nap disabled only while screen recording is starting or active, and release the guard when recording pauses or stops.
- Cover the App Nap recorder lifecycle policy with unit tests.

## [2.7.40] - 2026-11-06

### Performance
- Reduce redundant timestamp formatting while preparing Studio vision batches.

## [2.7.39] - 2026-11-06

### Fixed
- Make timeline search highlight matching activities, including matches within merged cards.

## [2.7.38] - 2026-11-06

### Added
- ⌘T jumps to today in the Timeline.

### Fixed
- Include Helium in browser privacy checks so private-window captures are hidden.

## [2.7.37] - 2026-11-06

### Fixed
- Reject malformed or out-of-order Studio job timestamps before they can block the processing queue.
- Hide browser screenshots when Dayflow cannot verify the browser's private-window state.
- Keep the bundled What's New history in sync with the repository changelog.

## [2.7.36] - 2026-11-05

### Fixed
- Hide browser captures when Dayflow cannot verify private/incognito state, and clarify which browser privacy checks are supported.
- Keep Studio analysis cards inside their screenshot batch and reject overlapping cards instead of creating timeline events with incorrect durations.

## [2.7.35] - 2026-11-05

### Build
- Retry DMG stapling when Apple notarization ticket delivery is temporarily unavailable.

## [2.7.34] - 2026-11-05

### Build
- Re-sign the embedded Sentry framework with a secure timestamp for Apple notarization.

## [2.7.33] - 2026-11-05

### Build
- Report Apple's notarization rejection details before failing the release workflow.

## [2.7.32] - 2026-11-05

### Performance
- Speed up Studio result polling by filtering completed batch files before JSON deserialization.

### Build
- Fix Developer ID signing configuration so GitHub can build, notarize, and staple release DMGs.

## [2.7.31] - 2026-11-05

### Fixed
- Keep the first dates visible in Month view when navigating between months.

### Build
- Require the configured Apple notarization credentials for release DMGs and timestamp embedded Sparkle helpers.

## [2.7.30] - 2026-11-04

### Fixed
- Accept `24:00` as an end-of-day Studio upload window stop time; the queue server previously rejected batches configured to stop at midnight.

## [2.7.29] - 2026-11-04

### Fixed
- Include the Studio queue's structured rejection reason in upload diagnostics, so HTTP 400 responses identify the validation failure.

## [2.7.28] - 2026-11-04

### Added
- Quit Dayflow Completely (⌥⌘Q) in the app menu. At that version, Cmd+Q only closed to the background so recording continued. Superseded in 2.9.4 by confirmed full quit.

### Fixed
- Allow plain-HTTP Studio uploads to the Studio's Tailscale machine name, which App Transport Security blocked even though tailnet traffic is already encrypted.
- Explain Studio upload transport failures with a fix hint when the URL scheme does not match the service (plain-HTTP service vs. `https://` URL).

## [2.7.27] - 2026-11-03

### Fixed
- Make manual Studio send clear retry backoff for pending batches while preserving in-flight protection.
- Show recent Studio upload outcomes and network errors in Storage settings.

## [2.7.26] - 2026-11-03

### Changed
- Defer automatic Studio uploads when sustained system load or serious thermal pressure indicates the Mac is busy, rather than using keyboard/mouse inactivity. Manual send can override the load check; the Studio still controls analysis timing.

## [2.7.25] - 2026-11-03

### Added
- Add a manual Studio queue send action that bypasses Dayflow's idle gate, plus a recent idle decision log in Settings.

### Fixed
- Recover screen capture after dark wake with bounded display retries and stale capture-work cancellation.
- Validate device identifiers and time zones before accepting Studio queue jobs.
- Fix idle sampling boundary and shell-escaping test expectations.
- Keep the bundled changelog in sync with CI repair notes.

### Performance
- Optimize Studio queue card parsing and time normalization.

## [2.7.24] - 2026-11-01

### Added
- Configure concurrent frame transcription for local models and use SiliconFlow as an OpenAI-compatible provider.
- Copy daily and weekly timelines as Markdown.

### Fixed
- Detect Screen Recording permission through ScreenCaptureKit and keep launch-at-login status checks off the main thread.
- Improve local-provider configuration cleanup, model connection checks, and activity-card boundary validation.
- Improve daily recap filtering and weekly dashboard summaries.

### Performance
- Build universal arm64 and x86_64 releases and bound local-model frame loading during analysis.

## [2.7.23] - 2026-10-31

### Fixed
- Keep active screen recording from being deferred or App Napped, while allowing idle system sleep; release the activity on pause (sleep/lock) and stop.

### Tests
- Cover App Nap activity acquisition, recorder state transitions, pause/resume, failed acquisition, and cleanup on deinitialization.

## [2.7.22] - 2026-10-30

### Performance
- Reduce memory footprint to 22 MB and eliminate CPU spikes via zero-copy capture and APFS remuxing.
- Integrate upstream PR 407 memory reductions.

### Fixed
- Fix duplicate FrameStore.close() redeclaration from the upstream PR 407 merge, which broke the release build.
- Deduplicate CLI person-property publications.
- Refresh persisted CLI probe cache after wall-clock rollback.

### Changed
- Support Personal Team local builds; add a local Xcode build helper and document local Mac signing requirements.


## [2.7.21] - 2026-10-29

### Changed
- Explicitly close cached HEVC frame readers on eviction, after 30 seconds idle, when recording stops, and during app shutdown.

## [2.7.20] - 2026-10-29

### Changed
- Release scripts now name the DMG `Dayflow-<version>.dmg` by default so downloaded installers are distinguishable; `DMG_NAME` still overrides.

### Fixed
- Week totals: count capture time still waiting for analysis, so the "N hours tracked this week" footer matches the visible week-grid blocks.


## [2.7.19] - 2026-10-29

### Fixed
- Week grid: keep the footer weekly tracked-activity total in sync with the grid.
- Swift argument order for the week-grid callback (broke the 2.7.18 release build, which was never published).

### Performance
- Shrink launch window-background assets.

## [2.7.17] - 2026-10-28

### Fixed
- Recording status: show the permission result without waiting for storage cleanup and scans.
- CLI argument handling and zero-duration activity processing.
- Timeline text rendering and activity coverage handling.

### Performance
- Batch database operations for recordings, observations, chat, goals, and review ratings.
- Improve timeline review category filtering and batch screenshot reads for failed cards.
- Reduce redraws during timed pauses and retain CLI version telemetry caching across launches.

### Tests
- Expand clipboard formatting, card sorting, network access, color, and duration coverage.

## [2.7.16] - 2026-10-27

### Performance
- Week timeline: render cards around the actual scroll viewport with a smaller buffer.
- Week timeline: coalesce scroll bucket updates and defer hover scaling and expanded-title measurement until hover intent is confirmed.

### Fixed
- Weekly insights: equal start and end times no longer count as 24 hours of activity.

## [2.7.15] - 2026-10-26

### Fixed
- Weekly insights: restore recorded-time totals by using SQLite-supported overlap calculations, including activity crossing the selected week's boundaries.
- Weekly insights: identify the selected week in the recording requirement message and refresh when analysis results arrive.
- Weekly navigation: support Command-Left and Command-Right with the same text-editing behavior as Timeline.
- CI: include Network in the Settings tab order test and rebuild upstream releases from main.

## [2.7.14] - 2026-10-26

### Added
- Configurable network access scopes for localhost, local network, and all network addresses in onboarding and Preferences.
- Scope-aware network gating for requests, including batched Studio analysis transfers.


## [2.7.13] - 2026-10-26

### Fixed
- CI build: copy month summary intervals into a mutable local before sorting.

## [2.7.12] - 2026-10-26

### Fixed
- CI build: restored compilation of the network access alert, month summary, and auth error mapping.

## [2.7.11] - 2026-10-26

### Fixed
- CI build: corrected static localhost checks in the network blocking protocol and fixed a malformed comment in the network access modal.

## [2.7.9] - 2026-10-25

### Added
- Studio batch analysis: analysis can run on the Mac Studio queue, and pending analysis shows as its own card in the timeline.
- Timeline: Hour and Month zoom levels; the mode switch shows all four modes.
- Week view: consecutive activities join into blocks of about 10 minutes, labelled by their dominant category. The day view keeps the fine-grained cards.
- Week view: font size and weight controls, shown in Week mode.
- Upstream sync: a daily job opens a PR when upstream JerryZLiu/Dayflow has new commits. It fails rather than pushing when a merge conflicts.

- Timeline search: a field next to the category chips (⌘F focuses it, Esc clears it). Cards that do not match are dimmed like muted categories, in Day, Hour and Week. Month day totals count only matching activities. Matches title, summaries, category, app and site; every word must match.
- ⌘← and ⌘→ step the timeline back and forward by a day, week or month (Day/Hour, Week, Month). Forward stops at today. In a text field they still move the cursor to the start or end of the line.

### Fixed
- Timeline: a background refresh that lands under the pointer no longer aborts the app (AttributeGraph crash). Refreshes wait until the pointer leaves the cards.
- Updates: the Sparkle installer launcher service is off, which fixes "The application can't be opened" (-10810) after an update.
- Historical behavior: intro video replayed after a soft quit. Soft quit was removed in 2.9.4.
- Launch hangs: the database integrity check runs off the main thread.
- Flow: one malformed goal task no longer drops the other goal tasks.
- Time parsing rejects out-of-range times such as "25:00 AM" and "9:60 AM".

### Tests
- Screenshot source regression tests: the card-bounds fallback, the day cache answering without database reads, and inclusive bounds.
- CI now runs the unit tests on every build. Previously it only built the app.
- Fixed the seven unit tests that were failing on main.
- Added `TimelineDateHelpersTests`.
- CI: the build workflow token has `contents: write` (no step uses it yet).

### Performance
- Startup: the splash video is skipped after onboarding (it held the window for ~3.6 s on every launch), and the initial scroll to "now" waits 0.4 s instead of 1.5 s.
- Startup: the database integrity check and the initial storage/timelapse purges run 45 s after launch on a background queue instead of inside `StorageManager.init`, where the main thread could wait on them (the quick check alone cost ~75 ms).
- Startup: the support-chat web view starts 20 s after launch instead of during launch.
- Layout: `normalizedTimelineDate` builds the noon date from components instead of `date(bySettingHour:)`, which is ~24x faster (0.74 µs vs 17.8 µs per call). The timeline views call it thousands of times per layout pass. Results match for every day of a 2-year range, DST changes included.
- Idle: the Day, Week and Month timelines no longer reload every 60 s while the app is hidden, minimized or covered. They refresh when the app becomes active again.
- Idle: removed the per-query "DB read/write" Sentry breadcrumbs; slow and failed queries still log them.

- Idle: the Studio queue uploads each pending batch once at a time and waits 1, 2, 5, 15, then 60 minutes after a failure, instead of re-encoding every pending batch every minute while the Studio is unreachable.
- Idle: the browser privacy check compiles each AppleScript once and skips browsers no setting needs. It now asks the browser on a background queue, so a slow or hung browser no longer freezes the main thread at capture time.
- Scrolling: the Day and Week time columns report one measured frame per scroll frame and derive the hour-label frames from it, instead of 24 per-label layout readers. The weekly-hours footer fade is unchanged.
- Scrolling: timeline cards draw their inner edge glow with three vector strokes instead of a blurred stroke, which removes an offscreen blur pass per card. The glow is an approximation of the old one and may look slightly different at the card edge.
- Scrolling: the Day footer overlap check compares vertical spans instead of building a rectangle per card.
- Week scrolling: week cards measure their expanded height only while the pointer is on them. Every card used to lay its title out a second time, hidden, and publish the height on every update (about 0.7 s of CPU per 30 s of scrolling in a trace).
- Scrolling: Day, Hour and Week build only the cards near the viewport (about a screen of margin each way) instead of every card of the day or week. Most effective in Hour zoom, where the day is several screens tall; in Day and Week the saving is small because a day is only 2 to 3 screens.

### Not yet addressed
See `docs/PERFORMANCE.md` for the findings that are still open (timeline scrolling is not measured; the window-wide re-evaluation on scroll is not found).

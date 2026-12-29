# Yardage project handoff

**Goal** — Build a private, offline-first iPhone golf companion that helps a golfer choose a shot, record what happened and learn from their own rounds. Use the golfer’s existing acoustic club tags when available. A golfer should also be able to finish an accurate scorecard with the microphone off.

**Checkpoint** — 29 December 2026, app code through `45c7f35` on `main`. The repository retains the original `club-detector` name. Yardage is the iPhone product. The Mac detector is a calibration and research tool.

**Next milestone** — Play nine holes offline, compare GPS with known markers, identify at least two shots, correct a mistake, pause and resume, then reconcile every hole with a handwritten card. This remains open in the [field checklist](https://github.com/GeorgeCorbin/club-detector/issues/1). Until the golfer can test, start with [equipment history](#what-to-do-next).

## How the project evolved

1. **Identify the hardware.** The first question was whether two existing tags could be read without disturbing their Arccos registrations. The Mac experiments compared covered, exposed and palm-tapped tags. In a blind run the detector matched A, A, A, B, B, A. That establishes two-tag recognition under those conditions. Waking a tag, identifying a club and striking a ball are three separate events.
2. **Move to iPhone.** The [OSSTagLab experiments](https://ossgolf.com/posts/osstaglab/) informed the distinction between repeating identity frames and post-impact changes. The Mac tools retain template matching and a separate reference decoder. Yardage listens passively, saves a local club association per phone and sends no commands to a tag or Arccos account. Capture requires 48 kHz input. The app processes audio locally and stores no raw audio. Optional diagnostics contain derived peaks and may include locations. The golfer wants private Xcode installs without App Store distribution for now.
3. **Play a real course.** Start with Alfred “Tup” Holmes, Chastain Park and Browns Mill in Atlanta. Replace the illustrated hole with an overhead map. The golfer wanted to search before selecting a course, drag a target continuously and see both legs of the shot. The Arccos and 18Birdies recordings informed the [feature checklist](docs/recording-backlog.md). Keep the interface readable in sunlight, usable one-handed and explicit about uncertainty.
4. **Make rounds trustworthy.** Work shifted from appearance to detection, GPS, correction, recovery and scoring. The golfer cannot currently do hitting tests. Use synthetic inputs and replay to develop the engine, and reserve field claims for measured results.
5. **Learn from prior play.** A separate Arccos export and viewer audit exposed differences between player summaries, shot logs and club profiles. Yardage now imports a local snapshot, preserves those distinctions and uses eligible measurements for club suggestions. The original exports stay untouched.
6. **Bring previews into play.** Both UI branches are in `main`. The design spec merged at `260c0bc` and the component gallery at `dd0e4f0`. Round recovery and model validation followed at `b309769`. The latest app changes connected gallery components to real data. Use the [live versus preview table](docs/backlog-ui-components.md) before implementing anything from the gallery. Its sample data belongs only in previews.

## What a golfer can do today

| Area | Available | Limits to preserve |
| --- | --- | --- |
| Start round | Search offline, favorite a course, filter nearby, resume, pick tees, nine or 18 and any starting hole, plan a warm-up. | Preserve printed hole numbers when play wraps. The directory includes incomplete listings. |
| Hole and shot plan | View GPS or tee yardages, front/center/back, set a pin, drag a target and inspect mapped hazard crossings and club options. | The three Atlanta courses have 54 detailed holes. Most other selectable layouts use tee and green diagrams. A mapped center is a fallback for an unknown pin. Total distance includes roll and cannot establish safe carry. |
| Clubs and shots | Register and test tags, listen during play, review a detection, log manually, select a lie, undo or correct a shot. | Test events never score. Confirm a candidate before counting it. Preserve missing or unreliable GPS as such. Require a marked finish for the final measured shot. |
| Scorecard | Handle penalties, drops, provisionals, recoveries and pickups. Save, resume, reconcile, reopen, restore or revise cards. | Manual scores take precedence. Blank holes stay blank. Preserve separate visits by round ID. |
| My game | Review trends, clubs, dispersion, replay at two speeds, set a gross score goal per 18 and choose a practice focus. | Keep imported and native rounds distinguishable. A practice goal is separate from a handicap. |
| 18Birdies | Copy or share a score-only card for manual entry. | The requested one-way posting from Yardage still needs a supported integration, consent, duplicate handling and verified receipt. |

## History, privacy and model decisions

- Keep raw exports, the external viewer, converted snapshots, GPS tracks, personal model reports, diagnostics, device backups and signing details outside Git. The personal history import was approved for the iPhone 17 Pro only. Earlier device build requests covered both phones. Keep that distinction for future installs.
- The original local export folder also contains **Arccos Data Guide.md** and **Arccos Calculation Notes.md**. Use the Dashboard export for the [read-only conversion workflow](docs/player-history.md#refresh-history-privately). A new snapshot replaces the previous import. Yardage round backups are separate and omit registrations, imported history and local preferences.
- Apply round exclusions before selecting recent windows. Preserve excluded rounds for inspection. For player strokes gained, omit flagged recoveries and normalize by holes played. Retain recoveries in round detail and scoring. Use the recorded skill for putts. Keep scorecard and approach greens-in-regulation definitions separate. Published Smart Distance, measured distance samples and event strokes gained have different populations.
- The [personal model](docs/player-history.md#checking-the-personal-model) estimates strokes remaining by lie and distance to the pin. Testing on later dates improved on lie alone. The advantage over simple distance bands was too small to establish reliably. Keep it experimental for review. Use measured total distances for planning. Reserve new rounds for independent validation.

## Where to work

| Change | Start in | Check with |
| --- | --- | --- |
| Course selection, map, yardages | `iOS/Home.swift`, `Yardage.swift`, `Map.swift`, `Strategy.swift`, [course sources](docs/course-data.md) | `make strategy`, catalog and Atlanta tests |
| Registration and listening | `iOS/Bag.swift`, `Tracker.swift`, `Spectrum.swift`, `Signature.swift`, `Engine.swift`, `AcousticMonitor.swift` | `make shots`, [reference replay and field procedure](docs/shot-tracking.md) |
| Score integrity and recovery | `iOS/RoundStore.swift`, `RoundArchive.swift`, `RoundSummary.swift`, `ShotSheets.swift` | `make rounds`, simulator recovery tests |
| Imported and local stats | `tools/arccos.py`, `iOS/HistoryLibrary.swift`, `HistoryBridge.swift`, `Performance.swift`, `Analysis.swift` | `make performance bridge`, optional private `HISTORY` input |
| Screens and components | `iOS/GameHub.swift`, `PlayerPanel.swift`, `HoleReview.swift`, `Backlog*.swift`, `Theme.swift` | `Tests/YardageUI.swift`, simulator launch argument `-showComponentGallery` |

## Reproduce the baseline

From the repository root on a Mac with Xcode, Python 3.10+ and Node 22+, run the following. Choose an available simulator ID from the list.

```sh
make test
xcrun simctl list devices available
xcodebuild test -project Yardage.xcodeproj -scheme Yardage \
  -destination 'platform=iOS Simulator,id=<SIMULATOR_ID>' \
  -derivedDataPath .build/ios -parallel-testing-enabled NO
```

The app includes the offline catalog. A normal build needs no course download or personal export. Use the [iPhone setup guide](docs/atlanta.md) for signing and the first round. The [Mac tools](README.md#run-the-mac-detector) are optional.

A fresh archive of the app checkpoint passed `make test` and a generic iOS Simulator build without private files or caches. In the previous full run, all ten simulator UI tests passed and the signed build opened on the iPhone 17 Pro with the history import verified. External reference replay still misses one weak putter identity. The comparison CSV and upstream audio fixtures are separate inputs. Simulations cannot establish pocket sensitivity, GPS accuracy, battery life or real strike accuracy.

## What to do next

1. **With sensors available**, run the two-tag test, then one mapped hole and the offline nine. Log missed and spurious detections, latency, rapid putts, GPS uncertainty, interruptions and locked-screen behavior. Keep [issue #1](https://github.com/GeorgeCorbin/club-detector/issues/1) open until the field checks pass.
2. **Without sensors**, give equipment and sensor assignments effective dates. Replace a club, reopen a previous round and verify that its shots still reference the original equipment. Check backup and restore as well as current club recommendations.
3. **Then** version the course data, verify tee and hazard geometry, preserve local corrections and compare model recency weighting against the existing benchmarks. Weather-adjusted distances, direct score submission and watch support remain future work.

Keep [ROADMAP.md](ROADMAP.md) as the priority list, the [recording checklist](docs/recording-backlog.md) as the feature inventory and this handoff as the rationale and verification record. Update the checkpoint when behavior or evidence changes.

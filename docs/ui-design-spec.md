# Yardage UI design spec

Draft for George · December 24, 2026

## Scope

Yardage is a private iPhone golf companion for course distances, shot tracking, scorekeeping, and recognising clubs by their acoustic sensors. This specification defines how the app looks and behaves across its nine screens, states, and sensor workflows.

Visual reference: Yardage app design. Course names, distances, and scores in examples are sample data; bundled offline geometry in [`iOS/`](../iOS) comes from OpenStreetMap contributors under ODbL 1.0 (see [course coverage and yardage](course-data.md)). Reusable UI components designed for upcoming Roadmap and Arccos/18Birdies backlog features are catalogued in [Backlog UI component designs](backlog-ui-components.md).

## Principles

- **Readable at arm's length in sun.** Light background, dark ink, one very large number. Dark mode is intentionally out of scope for v1 so outdoor contrast stays predictable.
- **Never guess silently.** Automatic shot detection is still unvalidated on the course, so a heard shot is saved only after the golfer confirms it.
- **Works without sensors.** Every automatic action has a manual equivalent.
- **One-handed.** Primary actions sit at the bottom of the screen within thumb reach.

## Colour

Status is always written in words as well as colour.

| Token | Hex | Use |
|---|---|---|
| Paper | `#FBFCF8` | Screen background |
| Ink | `#10261C` | Text, primary buttons, button borders, shot markers |
| Muted | `#4A5C52` | Secondary text, paused/off status |
| Line | `#D5DED6` | Row dividers, segmented control track, sheet drag handle |
| Green | `#1F5C3A` | Active listening status, dashed test panel border, signal meter |
| Flag | `#B03A0B` | Flag on the map, destructive actions, sensor conflict border |
| Position | `#1D5FBF` | Golfer's location dot, framed by a white ring |
| Green tint | `#EBF3EE` | Pending-shot banner, active listening chip fill |
| Flag tint | `#FBF1EC` | Sensor conflict, unrecognised sensor, or weak-signal alert panel |

**Map fills:** rough `#E4EEDC` (woods `#D2E3C8`), fairway `#B9D9A8`, green `#6FB07F` (tees `#8CC493`), sand `#E8D9A8`, water `#9CC7E0`.

## Type

Bundled in [`iOS/Fonts/`](../iOS/Fonts) under the SIL Open Font License: **Barlow** (400 Regular and 600 SemiBold) for text, and **Barlow Condensed** (700 Bold) for numbers and screen titles. Sizes are in points.

| Style | Size | Font |
|---|---:|---|
| Center distance | 96 | Barlow Condensed 700 |
| Recognised club / Round summary score | 76 | Barlow Condensed 700 |
| Screen title | 44 | Barlow Condensed 700 |
| Front and back distances | 42 | Barlow Condensed 700 |
| Row value / Stepper value | 30 | Barlow Condensed 700 |
| Panel title | 18 | Barlow 600 |
| Row title and button | 17 | Barlow 600 |
| Shot marker distance pill | 16 | Barlow Condensed 700 |
| Body | 16 | Barlow 400 |
| Row detail and distance label | 14 | Barlow 400 |

## Layout and components

The reference frame is `390 × 844` pt. Padding is `56` top (including top safe area), `20` on each side, and `28` bottom (including bottom safe area), with `14` between vertical blocks. On other iPhones, safe areas are respected and the hole map absorbs spare height.

| Component | Specification |
|---|---|
| Primary button | Minimum `52` pt high, radius `10`, `Ink` fill, white (`Paper`) text. Strictly one primary button per screen. |
| Secondary button | Minimum `52` pt high, radius `10`, transparent/`Paper` fill, `2` pt `Ink` border (or `Flag` border/text for destructive actions). |
| Distance readout | Front, center, and back in one horizontal row, center largest (`96` pt), with each label (`14` pt) positioned **under** its number. |
| Hole map | Radius `14`, `1` pt `Line` border, fills remaining height; draws hazards, golfer position, dashed line to pin, flag, shot trail, and tap-to-measure crosshair. |
| List row | Minimum `52` pt high, title and detail on the left, value or action on the right, `1` pt `Line` divider. |
| Status | Dot plus a word at the top right of the Hole screen (`Listening`, `Paused`, or `Sensors off`). |
| Test panel | `2` pt dashed `Green` border, radius `12`, padding `16`. |
| Pending-shot banner | Radius `12`, `Green tint` fill, `1` pt `Green` border, padding `12 × 16`, placed between the header and map on the Hole screen with club name, elapsed time, and `Review`. |
| Bottom sheet | `Paper` fill, top corners radius `20`, `36 × 4` pt `Line` drag handle, `20` pt side padding so the map stays visible behind. |
| Segmented control | Minimum `40` pt visual track (`44` pt touch target), radius `10`, `Line` track, `Ink` active pill with white `Barlow 600` text. |
| Stepper row | Minimum `56` pt high, label on the left, circular `44 × 44` minus and plus buttons (`2` pt `Ink` border) framing a `30` pt `Barlow Condensed 700` value. |
| Signal meter | `5` vertical bars inside the Test panel and Register sensor flow, filling in `Green` as 17–19 kHz ultrasonic energy crosses threshold without printing frequencies. |
| Shot marker | `12` pt `Ink` circle with a `2` pt `Paper` ring on the map, connected to the next shot by a `2` pt dashed `Ink` line and a compact `16` pt `Barlow Condensed 700` distance pill. |

## Screens

### 1. Hole

Top to bottom:
1. Round menu button, hole title (`Hole N`) with par and tee-adjusted length, previous/next chevrons (plus horizontal swipe on the hole title), and top-right listening status chip.
2. Conditional banners (saved confirmation, pending-shot review banner, unrecognised sensor banner, or tee-box advance prompt).
3. Hole map filling spare vertical space.
4. Front, center, and back distances in yards (or metres).
5. Bottom action row: `Scorecard` (secondary) and `Mark shot` (primary). `Mark shot` captures the current position immediately and opens the Club picker sheet.

### 2. Shot heard

Presented as a bottom sheet when a registered sensor is heard during active listening, or when tapping `Review` on the Pending-shot banner:
- **High confidence:** Hole map preview highlighting the captured position, club name in `76` pt `Barlow Condensed 700`, `Save shot` (primary), `Change club`, and `Not a shot`.
- **Uncertain match:** Hole map preview, side-by-side buttons for the two likeliest clubs, `Other club`, and `Not a shot`.
- **Pending-shot protection:** Dismissing or ignoring the sheet leaves the detection in the pending queue and displays the Pending-shot banner on the Hole screen. Detections are never saved automatically, and a second detection from another club queues (`2 shots to review`) rather than overwriting the first.

### 3. Scorecard

- Course summary strip showing total strokes, score against par, and total putts.
- `Front 9` / `Back 9` segmented control for 18-hole courses.
- One row per hole showing par, putts (or logged shot count prior to scoring), relation to par, and strokes.
- Tapping any row opens a bottom sheet with `Strokes` and `Putts` steppers. Unscored holes prefill to `logged non-putt shots + penalties + 2 putts` (or `par` when no shots were logged).
- `Back to hole` primary button returns to play.

### 4. Clubs and sensors

- Short explanatory banner when no sensors are registered yet.
- Dashed `Green` **Test panel** with the 5-bar Signal meter and `Test` / `Stop` toggle; displays the recognised club in large condensed type when heard.
- Bag list showing each club as `Sensor registered` or `Logged by hand`, with per-club add, re-register, and remove actions.
- `Add a club sensor` primary button at the bottom.

### 5. Start round

Single-screen entry point before Hole 1:
- Top search bar and scrollable course list (recent and nearby/featured Atlanta courses first, plus full offline directory search).
- Setup strip for tee set (`Blue`, `White`, `Forward` with total course length) and round length (`18 holes`, `Front 9`, `Back 9`).
- Readiness check for Location and Microphone: collapses into `Location and microphone ready` when both are granted; otherwise shows inline `Allow` / `Settings` actions while keeping Microphone optional.
- `Start round` primary button opens the starting hole (`Hole 1`, or `Hole 10` for Back 9).

### 6. Register sensor

Guided four-step registration around the sensor's ~5.4 s repeating ultrasonic burst:
1. **Choose club:** Grouped into Woods, Hybrids & irons, Wedges, and Putter.
2. **Capture samples:** Shows chosen club (`44` pt `Barlow Condensed 700`), dashed `Green` capture panel with Signal meter, and a 3-dot progress indicator. Each accepted tap triggers a rigid haptic tick and enforces a 2-second pause (`Wait a moment, then tap again`) so a single 5.4 s transmission tail is not sampled twice.
3. **Check match and uniqueness:**
   - *Internal consistency:* Pairwise self-similarity across the 3 samples must reach `0.78`. If one sample is noisy, only the outlier dot clears (`That tap was noisy — try once more`).
   - *Cross-club check:* Compares the consensus template against existing registered clubs. If any club reaches `0.75` or higher, shifts to `Flag tint` (`Sounds too similar to your [club]. Try capturing again in a quieter spot.`).
4. **Confirm:** Displays `Sensor ready`, an optional live verification panel, and `Save sensor`.

### 7. Club picker and shot editor

- **Club picker:** Bottom sheet over the Hole screen with a pinned `Last used` club (when available), a two-column grid of club pills (`52` pt min height) from Driver to Putter, and bottom toggles for `Penalty (+1)` and `Chip / recovery` (excluded from full-swing distance averages).
- **Shot editor:** Compact bottom sheet opened by tapping any Shot marker on the Hole map, displaying club, modifier tags, measured distance (or `Pending next shot`), `Change club`, and `Delete shot` (`Flag` text).

### 8. Round summary and settings

Reached from the top-left menu button on the Hole screen or after Hole 18:
- **Round summary:** Total strokes and relation to par (`76` pt `Barlow Condensed 700`), holes completed, total putts, and a club distance table (average and longest) once a club has at least two measured full-swing shots. Primary action: `End round` (with confirmation if scheduled holes remain).
- **Settings:** Distance units (`Yards` / `Metres`), Acoustic listening (`Active during round` / `Manual only`), Vibration alerts (`On` / `Off`), link to **Clubs and sensors**, and a discreet **Sensor diagnostics** row at the bottom.

### 9. Sensor diagnostics (Developer only)

Reached via Settings or by long-pressing the Test panel on **Clubs and sensors**. Keeps engineering telemetry off playing screens:
- Live ultrasonic peak frequency (`Hz`), estimated repeating cycle period (`ms`), and active burst duration (`s`).
- Top 3 candidate clubs with live correlation scores.
- `Log raw clip` toggle saving timestamped ultrasonic peak traces (`.tsv`) and GPS coordinates under `Documents/SensorClips` for offline analysis.

## Map and hole interactions

- **Tap to measure:** Tapping or dragging anywhere on the Hole map drops a crosshair with stacked distances (`From you`/`From tee` to target, and target `To center`/`To pin`). Tapping `Clear` dismisses immediately; otherwise it auto-clears after `8` seconds of inactivity.
- **Shot trail:** Consecutive logged shots on the active hole connect with dashed `Ink` segments and distance pills; the distance of shot `N` fills in automatically as soon as shot `N+1` is saved.
- **Hole navigation:** Swipe horizontally across the hole title block, tap the left/right chevrons, or tap the hole title to open the full hole grid.
- **Tee-box advance prompt:** Once GPS observes the golfer within 35 yards of the current green and subsequently within 30 yards of the next hole's tee for at least 20 seconds, a non-blocking banner offers `Move to Hole [N+1]` with a quick score sheet. It never advances silently.

## Acoustic detection behaviour

Calibrated against the two-sensor Mac benchmarks (`18.8 kHz` wake tone, `~17.9 kHz` main carrier, `~172 ms` cycle repeating for `~5.4 s`, `0.93–0.94` self-correlation vs `0.52–0.58` cross-sensor correlation):

| Signal outcome | Matching rule | UI response |
|---|---|---|
| High confidence | Best match `>= 0.85` and `>= 0.15` ahead of second best | Present **Shot heard** with club pre-selected and single medium impact haptic. |
| Uncertain match | Best match `0.70..<0.85`, or lead `< 0.15` | Present **Shot heard** with two likeliest clubs side-by-side and double light tap haptic. |
| Unrecognised sensor | Valid repeating 17–19 kHz signature, all clubs `< 0.70` | Show `Sensor not recognised` banner on Hole screen with `Pick club` and `Dismiss`. |
| Ambient noise | No coherent 5-cycle ~172 ms signature | Ignore completely. |

- **12-second burst lock:** Once a club (or uncertain club pair) triggers, repeat frames matching that same key are ignored for `12` seconds so one ~5.4 s sensor transmission cannot queue duplicate shots.
- **Lock Screen and pocket flow:** Interactive local notifications (`UNUserNotificationCenter` category `YARDAGE_SHOT_HEARD`) post `Save shot` and `Not a shot` quick actions when a detection occurs while the app is backgrounded or locked. A full ActivityKit Live Activity widget target remains deferred until pocket/background audio session reliability is verified on a physical iPhone.

## Haptics and accessibility

| Event | Haptic pattern | Visual cue |
|---|---|---|
| Shot heard (high confidence) | Single medium impact | Shot heard sheet or Lock Screen notification |
| Shot heard (uncertain) | Double light tap | Two-club choice sheet |
| Shot saved | Notification success | `Saved [Club]` banner and map shot marker |
| Registration sample accepted | Light rigid tick | Progress dot fills in `Green` |
| Registration conflict / noisy tap | Notification warning | Conflict panel shifts to `Flag tint` or outlier dot resets |

- **Contrast and targets:** All text tokens maintain `>= 4.5:1` contrast against `Paper` (`Ink` is `15.6:1`, `Muted` is `6.9:1`, `Green` is `7.6:1`, `Flag` is `5.9:1`), and interactive controls maintain `>= 44 × 44` pt touch targets.
- **Dynamic Type:** Body copy scales with Dynamic Type while the three-column distance readout applies damped scaling so Front, Center, and Back stay legible on a single row.
- **VoiceOver:** Reads green distances explicitly (for example, `"Center of green, 151 yards"` or `"Center of green, approximately 151 yards"`).
- **Wording:** Sentence case and plain golf terms throughout (`club`, `sensor`); frequencies and correlation numbers appear only in **Sensor diagnostics**.

---

## Open and lingering questions

- **Resolved by Mac tests:** Two sensors can be separated reliably via acoustic template correlation (`0.93–0.94` self-match vs `0.52–0.58` cross-sensor match), confirming template registration works on real hardware even before full numerical tag ID decoding is finalized.
- **iPhone microphone ceiling & pocket attenuation:** Does the iPhone bottom/top microphone preserve sufficient SNR at `17.8–18.9 kHz` through pocket fabric, wind, and with the screen locked under an iOS background audio session (`.record` / `.measurement`), and does adding a WidgetKit Live Activity target earn its complexity under 7-day personal provisioning?
- **Four-hour battery budget:** What is the thermal and battery draw of continuous `48 kHz` ultrasonic FFT monitoring plus `kCLLocationAccuracyBest` GPS over an 18-hole (4+ hour) round? Should listening auto-pause while walking briskly between shots or once inside 25 yards of the green?
- **Real golf shot vs club handling:** Pulling a club from the bag uncovers the light sensor and wakes its ~17.9 kHz identity burst even before a swing. Controlled on-course captures (using **Sensor diagnostics → Log raw clip**) are needed to test whether post-impact frequency hop detection, broadband strike impulse energy, or GPS departure from the wake spot best filters out practice swings, palm taps, and bag chatter.
- **Full-bag confusion matrix (14 clubs + putter):** With 14 sensors registered instead of 2, do the `0.85` high-confidence threshold, `0.15` margin, and `±110 Hz` carrier gate prevent cross-club collisions across temperature drift in direct sun, and does the putter tag use an alternate symbol framing?
- **Course data source & daily pin verification:** Bundled Atlanta layouts currently derive from OpenStreetMap (`golf-course-data` + `Geometry.json`). Will OpenStreetMap + local private GPS green corrections suffice for regular courses, or should Yardage ingest custom surveyed GeoJSON or a licensed golf vector provider (e.g., Golfbert / iGolf) for missing hazards and dynamic front/back green polygon intersections?
- **Units default for v1:** `Yards` is currently the default with a `Yards / Metres` segmented toggle in **Round summary → Settings**. Confirm after first rounds whether to keep `Metres` in v1 or trim to yards-only.

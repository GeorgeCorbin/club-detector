# Yardage on iPhone

Open Yardage.xcodeproj in Xcode. Choose Yardage and an iPhone simulator, then press Run. The app targets iOS 17 or later and implements the [Yardage UI design spec](ui-design-spec.md) in a high-contrast light outdoor palette with bundled Barlow and Barlow Condensed fonts. Choose a course, tees, and round length on **Start round**, check Location and optional Microphone readiness, and tap **Start round**. On the **Hole** screen, swipe across the hole title, tap the flanking chevrons, or tap the title to jump to any hole. Set a daily pin in the expanded map if you know today's cup position.

The largest number (`96` pt) is the distance to green center, flanked by front and back (`42` pt) with labels underneath each reading. Distances apply damped Dynamic Type scaling so all three stay on one row while body text scales up. To inspect specific states directly in Simulator, launch arguments include `-showHolePicker`, `-demoWeakGPS`, `-demoListening`, `-demoShotHeard`, `-demoUncertainShot`, and `-demoUnrecognised`.

For a private device build, add an Apple Account in Xcode Settings, connect and trust the unlocked iPhone, select the Yardage target under Signing & Capabilities and choose your Personal Team with automatic signing. Choose the phone as the run destination. Follow pairing prompts and enable [Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device/) when prompted. Restart and confirm on the device, then Run. No App Store submission is needed. [Free personal provisioning](https://developer.apple.com/help/account/basics/about-your-developer-account/) lasts seven days. Rebuild from Xcode before a round if needed. Keep signing settings local.

Location is processed locally on device. When GPS accuracy degrades (`> 20 m`) or grows stale, the header reports `Location approximate` and marks distances with `~`. When off-course or without location permission, distances fall back to the mapped tee. Use **Clubs and sensors** (from Start round or Round summary) to register and test acoustic sensors on each phone.

## Search and coverage

Search by name, including partial words, without a network connection. Clear the query or tap Done to leave search. Listings without a playable layout are disabled. Coordinates help distinguish repeated names. The Atlanta area keyword is a bounding-box approximation. Directory coverage varies by region.

Courses.tsv and Courses.pack are generated together by running `python3 tools/catalog.py` after `make data`. They come from the same pinned OpenStreetMap extract and carry the same ODbL attribution as Atlanta.json. The pack stores one JSON object per playable layout, indexed by byte offset. The directory contains 21,344 underlying listings including the three featured courses. Of those, 7,956 have enough data for 9,060 selectable layouts including separate nines. Nine-hole groups must be numbered 1–9 or 10–18. Only ordered sets of 18 are merged. These checks cannot verify actual playability, tee choices or present course condition.

The three Atlanta maps below include hazard geometry. Elsewhere a yardage diagram plots the tee and green, with a direct line rather than a fairway route. Missing green edges display dashes. Approximate means the available endpoint may not represent green center. Confirm data on the course.

## Data and checks

The bundled Atlanta.json subset is © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/), via [golf-course-data](https://github.com/shiren358/golf-course-data/tree/b73680e59851eae286ca71a5bca2a64dc81b306a). Rebuild with make data followed by python3 tools/atlanta.py. The snapshot includes 54 holes and all 162 green targets.

All hole numbers and pars matched Yard Buddy. Maximum absolute differences in rounded yards from mapped tees using Core Location are below. These sources may share mapping data. Cross-check on the course before relying on GPS accuracy.

| Layout and comparison | Par | Front | Center | Back |
|---|---:|---:|---:|---:|
| [Alfred “Tup” Holmes](https://yardbuddygolf.com/course/alfred-tup-holmes-golf-course) | 72 | 4 | 1 | 2 |
| [Chastain Park](https://yardbuddygolf.com/course/chastain-park-golf-course) | 71 | 2 | 0 | 3 |
| [Browns Mill](https://yardbuddygolf.com/course/browns-mill-golf-course) | 72 | 3 | 0 | 2 |

## First round

- Select a course on **Start round**. The heart saves it locally. Filter by **Saved**, **Recent**, **Nearby**, **9 holes**, **Maps** or **All**. Nearby requires a location and shows playable layouts within 100 km. Maps lists the three detailed Atlanta courses. You can search the full directory from **Featured** or **All**.
- Select tees and a round length. **Start on** selects any hole in that set. If you start on Hole 17 for a full round, the sequence is 17, 18, 1 through 16. Scores retain their printed numbers. Resuming returns to the last hole.
- **Warm up** divides 15, 30 or 60 minutes between four skills. A saved practice focus takes priority, followed by the largest strokes-gained loss from your last ten eligible imported rounds. With no focus the plan splits time evenly, distributing leftover minutes across skills.
- Tap or drag a target to see the distances from you or the mapped tee to the target and from there to the pin or green center. Expand the map to pan with two fingers, pinch to zoom, place a daily pin with **Set pin** or open **Shot plan** for club options and mapped hazard crossings.
- Tap **Mark shot** to capture your current position and choose a club. Tap a lie before picking the club. Tap it again to clear it. Add penalties, mark a recovery or use **Type & ball** for chips, putts, drops, provisionals and distance exclusions. The confirmation banner includes **Undo**. Sensor detections require confirmation. Review deferred shots in the pending banner. Tap a marker to change its club or delete it.
- Use **Round summary → Save & exit** to pause a round. After finishing, open **My game** to [review the card and replay holes](player-history.md).
- **Scorecard** switches between `Front 9` and `Back 9` and opens stroke and putt steppers when you tap a hole row. **Round summary** (top-left menu on the Hole screen) summarizes score to par, total putts, club distance averages once a club has two full-swing measured shots, and round settings (`Yards` / `Metres`, listening mode, vibration alerts).
- **Clubs and sensors** guides sensor registration through [three consistent readings](shot-tracking.md) with a 2-second tail guard and cross-club conflict detection, storing only the normalized 86-bin signature locally. Long-press the **Test panel** (or use the bottom row in Settings) to open **Sensor diagnostics** and toggle `Log raw clip` during field trials.

## Geometry sources

The additional Geometry.json contains selected ways and fairway polygons from [© OpenStreetMap contributors](https://www.openstreetmap.org/copyright), [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/). Keep attribution and these data separate from app code. For a deliberate refresh, save each linked API response under the indicated filename in a temporary directory, then run `python3 tools/geometry.py DIRECTORY`. Inspect any changed routes before shipping. Do not use this API for bulk downloads.

| Course | Extract | Hole lines | Fairway polygons | Bunkers | Tagged water hazards |
|---|---|---:|---:|---:|---:|
| Holmes | [mapw34772857.json](https://api.openstreetmap.org/api/0.6/map.json?bbox=-84.46817,33.70271,-84.45683,33.71675) | 18 | 17 | 22 | 3 |
| Chastain | [mapw34772909.json](https://api.openstreetmap.org/api/0.6/map.json?bbox=-84.39647,33.8604,-84.38581,33.87668) | 18 | 25 | 20 | 7 |
| Browns Mill | [mapw34772849.json](https://api.openstreetmap.org/api/0.6/map.json?bbox=-84.3815,33.67883,-84.36842,33.68965) | 18 | 18 | 34 | 5 |

Counts describe objects within each extraction rectangle. Fairway segments can split or span holes. Additional water bodies and open streams are drawn. A line width is schematic. GPS and overhead coordinates are not surveyed. Run `python3 -m unittest discover -s Tests` for geometry checks. Replay the local comparison with `make replay CSV=../Comparison.csv` after creating .build. This private CSV stays outside Git.

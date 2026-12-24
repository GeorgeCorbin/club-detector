# Yardage on iPhone

Open Yardage.xcodeproj in Xcode. Choose Yardage and an iPhone simulator, then press Run. The app targets iOS 17 or later. Tee preview requires no permissions. Tap the course name to change courses, the grid button to jump to any hole, or the unit menu to switch between yards and meters. Next hole advances one hole. On the final hole it changes to First hole. The red flag starts at the green center or approximate endpoint. Set a pin in the expanded map if you know its location.

The largest number is the distance to the center. The flanking numbers are distances to the front and back. With accessibility text sizes the readings stack vertically and the bottom controls stay within reach. The app follows the system appearance. To inspect the grid directly in Simulator, add the launch argument `-showHolePicker`.

For a private device build, add an Apple Account in Xcode Settings, connect and trust the unlocked iPhone, select the Yardage target under Signing & Capabilities and choose your Personal Team with automatic signing. Choose the phone as the run destination. Follow pairing prompts and enable [Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device/) when prompted. Restart and confirm on the device, then Run. No App Store submission is needed. [Free personal provisioning](https://developer.apple.com/help/account/basics/about-your-developer-account/) lasts seven days. Rebuild from Xcode before a round if needed. Keep signing settings local.

Select Live GPS on the course and allow precise location while using the app. Location is processed locally. The screen hides readings when the fix is over 15 seconds old, has uncertainty above 25 m, or is farther than 2.5 km from the green. Select the hole manually. A mapped tee may differ from your tee markers. Fixed targets do not account for today's cup, slope or a dogleg. Use My bag to learn and identify tags on each phone.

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

- Downloading maps during play is unnecessary. Pick a course, select the hole, switch to Live GPS, and confirm the blue position dot and accuracy. Tee preview is a fixed reference. Home offers Resume for the last course. Live location starts off each launch.
- Tap or drag with one finger to measure the first leg in yellow and the second leg in white. When GPS is invalid the measurement starts at the tee and says so. Clear with the × beside the distances. Expand to pan with two fingers or pinch to zoom. Choose Set pin, move the flag to the cup and select Done. This pin applies to the current hole view only. The three standard distance readings always refer to the green. Pale sand indicates bunkers, blue indicates water or streams and the dashed line is the mapped hole route. No satellite imagery, legal penalty boundaries or guarantee of complete hazards. Some paths start at a different tee than the preview.
- **Scorecard** stores one editable round per course on this phone. Set to par or enter strokes including penalties with + and −. Tap another row to change the hole, then scroll back to the editor. Clear only when ready for a new round. There is no archive or phone-to-phone sync.
- **My bag** uses the microphone for up to 15 seconds. Keep other tags covered. Cover the selected tag face down for 15 seconds, choose a club, start the scan and expose it to bright light close to the bottom microphone. Hold still for two matching windows, save and check with Identify. The phone stores a derived pattern per club, no audio. The 48 kHz, 2 ms stride recognizer is experimental. A scan does not imply a strike or change the score.
- Next field checks include both phone microphones, ambient noise, comparing green distances with course markers, testing in airplane mode and battery use. Future work includes shot marking and editing, per-round history, optional transfer of club mappings, impact discrimination and background operation.

## Geometry sources

The additional Geometry.json contains selected ways and fairway polygons from [© OpenStreetMap contributors](https://www.openstreetmap.org/copyright), [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/). Keep attribution and these data separate from app code. For a deliberate refresh, save each linked API response under the indicated filename in a temporary directory, then run `python3 tools/geometry.py DIRECTORY`. Inspect any changed routes before shipping. Do not use this API for bulk downloads.

| Course | Extract | Hole lines | Fairway polygons | Bunkers | Tagged water hazards |
|---|---|---:|---:|---:|---:|
| Holmes | [mapw34772857.json](https://api.openstreetmap.org/api/0.6/map.json?bbox=-84.46817,33.70271,-84.45683,33.71675) | 18 | 17 | 22 | 3 |
| Chastain | [mapw34772909.json](https://api.openstreetmap.org/api/0.6/map.json?bbox=-84.39647,33.8604,-84.38581,33.87668) | 18 | 25 | 20 | 7 |
| Browns Mill | [mapw34772849.json](https://api.openstreetmap.org/api/0.6/map.json?bbox=-84.3815,33.67883,-84.36842,33.68965) | 18 | 18 | 34 | 5 |

Counts describe objects within each extraction rectangle. Fairway segments can split or span holes. Additional water bodies and open streams are drawn. A line width is schematic. GPS and overhead coordinates are not surveyed. Run `python3 -m unittest discover -s Tests` for geometry checks. Replay the local comparison with `swiftc iOS/Signature.swift Tests/Replay.swift -o .build/replay && .build/replay ../Comparison.csv` after creating .build. This private CSV stays outside Git.

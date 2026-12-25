# Club Detector

Yardage is a private iPhone golf tracker. Find a course, drag a target on the hole map and open **Shot plan** to check both distances, mapped hazards and club options. The three detailed Atlanta courses cover 54 holes. Track a round manually or review acoustic detections, correct shots, save an unfinished round and return to it later.

**My game** lets you review finished scorecards, replay shots, study scoring trends and compare clubs and courses. You can import a converted Arccos export locally. The app keeps those rounds separate from Yardage scorecards. Read the [My game and history guide](docs/player-history.md) for import, backup, calculation and coverage details.

**[Prioritized roadmap](ROADMAP.md)** · **[iPhone setup and first round](docs/atlanta.md)** · **[UI components](docs/backlog-ui-components.md)** · **[Design spec](docs/ui-design-spec.md)** · **[Course data](docs/course-data.md)** · **[Arccos and 18Birdies feature inventory](docs/recording-backlog.md)**

## Run the Mac detector

Use macOS with Xcode command line tools and a 48 kHz microphone. Tests also use Python 3.10+ and Node 22+. No package installation is required.

```sh
make test
make run
```

Cover both tags for 15 seconds. Start a trial and expose one tag near the keyboard in bright light. The app scores five cycles against two stored templates and requires two successive decisions. It stops after a match or 15 seconds. Guesses are in ~/Library/Logs/ClubDetector.tsv. Raw audio stays in memory. The initial blind run matched A A A B B A on six trials with these two tags. Field accuracy is unknown.

## Inspect six-symbol patterns

[OSSTagLab's write-up](https://ossgolf.com/posts/osstaglab/) separates wake, repeating identity frames and post-impact behavior. The offline adapter runs the [upstream decoder](https://github.com/OSSGolf/osstaglab/tree/96395e7bd74160d121d66bbe61f8e4ba920ed217) against our 2 ms peak track. Unmodified dsp.js and tag-decoder.js are in vendor/osstaglab with the [MIT notice](vendor/osstaglab/LICENSE). The Mac live detector retains the independent correlation method.

```sh
bash tools/calibrate.sh
open ".build/Compare Clubs.app"
# After the four rounds finish, export the latest run.
python3 tools/export.py > .build/compare.csv
node tools/decode.mjs .build/compare.csv
```

Compare Clubs uses microphone and Bluetooth permissions. It replaces the local CompareClubs.tsv log on launch. Export any previous run first. Calibration collects evidence and does not retrain the app. Decoder times are relative to the first sample and assume contiguous 48 kHz input. The export omits impact-band energy.

| Local tag | Approximate rest Hz | Provisional six offsets in 100 Hz steps |
|---|---:|---|
| A | 17,906 | −4, −1, −2, +1, −2, +4 |
| B | 17,859 | −2, −4, −4, −4, −2, +4 |

The same comparison recording supplied the provisional labels. Of 13 decoded frame segments, three passed for A, nine for B and one lacked majority support. This describes a replay, not an independent accuracy test. Quantization and short symbols can distort individual offsets. Validate with new captures before relying on them as identifiers. No hop event was decoded in this recording. A tap alone cannot establish a golf shot.

## Try offline yardages

```sh
make data
python3 tools/courses.py "River Run Golf Club"
python3 tools/courses.py r3964415
python3 tools/courses.py r3964415 --nine 1 --hole 1 --gps 38.402101 -75.174829
```

This example uses a mapped tee and returns 237 / 250 / 264 yards to fixed green targets. Omit GPS for tee mode. Coordinates are latitude then longitude in decimal degrees. Course data © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), ODbL 1.0, via [golf-course-data](https://github.com/shiren358/golf-course-data). The checked snapshot is cached in .data. No network is needed for lookups after setup.

## iPhone shot detection

Follow the [sensor test guide](docs/shot-tracking.md) to register tags, run a palm-tap test, and review automatic detections during play. Only confirmed round events contribute to the score suggestion.

## Lingering field-test & product questions

Full rationale and UX thresholds live in [Open and lingering questions](docs/ui-design-spec.md#open-and-lingering-questions):

- **Pocket & lock-screen ultrasonic sensitivity:** Confirm whether iPhone microphones retain reliable `17.8–18.9 kHz` SNR inside a pocket and under screen lock before adding a separate WidgetKit Live Activity target.
- **4-hour battery & thermal budget:** Benchmark continuous `48 kHz` FFT + GPS over 18 holes and test whether listening should auto-pause while walking or on the green.
- **Strike vs club handling:** Pulling a club from the bag wakes the optical sensor; use **Sensor diagnostics → Log raw clip** on the course to test post-impact frequency hop, broadband strike energy, or GPS departure filters.
- **14-club separation & temperature drift:** Validate the `0.85` match floor and `0.15` margin across a full bag (including putter) in outdoor sun.
- **Course polygons & units scope:** Decide whether OpenStreetMap + local green overrides suffice versus custom GeoJSON or a licensed provider, and confirm whether to keep the `Yards / Metres` toggle in v1.

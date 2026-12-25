# Backlog UI component designs

Companion component specification to the [Yardage UI design spec](ui-design-spec.md), covering the UI building blocks for upcoming items in [ROADMAP.md](../ROADMAP.md) and the [Arccos and 18Birdies feature inventory](recording-backlog.md).

All components use the existing outdoor design tokens in [`iOS/Theme.swift`](../iOS/Theme.swift) (`Paper #FBFCF8`, `Ink #10261C`, `Muted #4A5C52`, `Line #D5DED6`, `Green #1F5C3A`, `Flag #B03A0B`, `Green tint #EBF3EE`, `Flag tint #FBF1EC`, plus **Barlow** and **Barlow Condensed**) and can be inspected interactively on device via **Start round → Backlog UI components** or **Round summary → Backlog UI components** (or in Simulator with `-showComponentGallery`).

## Where to find each component

The gallery remains a sandbox with sample data. The table tracks live counterparts. The component descriptions below it document the original design. Only verified readings appear on the live screens.

| Gallery design | Live screen | Still in preview or pending |
| --- | --- | --- |
| Course discovery and resume | Start round uses filter chips, saved hearts, distance, map coverage and resume cards. | Facility grouping and multiple layouts |
| Warm-up | Round setup supports a custom start and a timed plan based on practice focus. | Tournament settings and ball selection |
| Hazard strip | Expanded map → Shot plan uses mapped edges, units, stream caveats and a layup buffer. | Weather, adjusted distances and field calibration |
| Lie, rules and undo | Mark shot shows a five-way optional lie selector. The save banner offers Undo. Round summary handles pickups and finishes. | Standalone field labeling |
| Quick score | Scorecard → Hole uses the relative score grid. | Group play and left/right fairway misses |
| Gapping | My game → Clubs uses the same chart with imported equipment, ranges, gaps, windows and retired clubs. | Loft and replacement history |
| Player goal | My game → Player shows a locked skill and scoring progress. | Handicap-based target and forecasted improvement |
| Replay | My game → Rounds uses real endpoints, shot rows, a scrubber and 1× or 2× playback. | Environmental overlays |
| Round health | Round summary → Microphone and device reports the input, sample rate and thermal state. | Power estimates and green auto-pause |
| 18Birdies | Live and finished Yardage rounds support manual copy and share. | Account linking and direct score submission |

See the [history guide](player-history.md) for calculations and [first round](atlanta.md#first-round) for setup.

## Shared container and navigation chrome

- **`BacklogSurfaceCard`** ([`iOS/BacklogCourseAndPlayComponents.swift`](../iOS/BacklogCourseAndPlayComponents.swift)) — Sun-readable card surface (`Paper` fill, `1.5` pt `Line` border, radius `14`, `16` pt padding) with `18` pt `Barlow 600` title, `14` pt `Muted` subtitle, and an optional semantic status pill (`Green` on `Green tint` or `Flag` on `Flag tint`, always written in words as well as colour).
- **`FilterChipStrip`** ([`iOS/BacklogCourseAndPlayComponents.swift`](../iOS/BacklogCourseAndPlayComponents.swift)) — Horizontal `44` pt minimum-height pill selector (`Ink` active fill, `1.5` pt bordered inactive pills) used across course filters, shot lies, club sample windows, and gallery sections.

## Component families and governing invariants

### 1. Pre-round discovery, resume, and warm-up
Implemented in [`iOS/BacklogCourseAndPlayComponents.swift`](../iOS/BacklogCourseAndPlayComponents.swift) for [course setup](../ROADMAP.md#course-setup-and-play) and [round discovery](recording-backlog.md#starting-a-round--00020005-and-02080224-02530317).

- **`ActiveRoundResumeCard`** — Persistent in-progress strip displaying course, active hole, gross score, relation to par, and holes scored, with `Resume Hole N` as its single primary action and confirmation-guarded `Discard`.
- **`CourseFacilityCard`** — Filterable course rows (`Nearby`, `Recent`, `Saved`, `9-hole`, `Green maps`) with `44 × 44` favorite heart toggles, explicit polygon vs center-only map badges, multi-layout switching, and an off-course pocket-placement advisory (`front lead pocket, bottom microphone clear`).
- **`PreRoundWarmupCard`** — Starting-hole stepper for shotgun/back-nine starts, `Casual (Plays-like on)` vs `Tournament (Raw only)` rule switch, equipment tags, and a `15 / 30 / 60 min` range warm-up split.

### 2. Plays-like yardage, hazard carries, and field green calibration
Implemented in [`iOS/BacklogCourseAndPlayComponents.swift`](../iOS/BacklogCourseAndPlayComponents.swift) for [course setup and play](../ROADMAP.md#course-setup-and-play) and [outstanding course checks](../ROADMAP.md#open-work).

- **`PlaysLikeYardageCard`** — **Invariant:** never silently overwrite raw GPS distances with environmental adjustments. Shows `Plays like` and `Raw GPS` side-by-side (`Raw` / `Gust` callouts underneath Front, Center, and Back), itemized `Wind`, `Slope`, and `Air` contribution pills, and a recommended club badge.
- **`HazardCarryStrip`** — Line-of-play target rows distinguishing front **carry** (`Muted`) from back **clear** (`Ink`, `30` pt `Barlow Condensed 700`) for water crossings, bunkers, and fairway layups.
- **`GreenTargetCalibrationCard`** — **Invariant:** field GPS overrides for `Front`, `Center`, or `Back` green endpoints never destroy the underlying OpenStreetMap coordinate; every override records provenance, GPS accuracy (`±m`), and exposes a one-tap `Undo`.

### 3. Shot rules, lies, hole-out finish, undo, and quick scoring
Implemented in [`iOS/BacklogCourseAndPlayComponents.swift`](../iOS/BacklogCourseAndPlayComponents.swift) for [round integrity](../ROADMAP.md#round-integrity) and [map and scoring](recording-backlog.md#map-and-scoring--00210031-and-00390112).

- **`ShotRuleAndLieCard` & `UndoActionBanner`** — Extends shot modifiers (`Penalty (+1)`, `Chip / recovery`, `Drop`, `Provisional`, `Pickup`) alongside a 5-state lie strip (`Tee`, `Fairway`, `Rough`, `Sand`, `Green`), an explicit **`Mark hole out`** action so the final shot on a hole receives a verified cup endpoint, and an immediate `Undo` bar. **Invariant:** point-to-point GPS shot distances are always labeled `Total (GPS)`, never `Carry`.
- **`RelativeScoreQuickCard`** — One-thumb relative-to-par grid (`Eagle` through `+3`), `Fairway` (`Miss L / Fairway / Miss R`) and `GIR` (`Hit / Miss`) chips, and a compact horizontal `PlayingGroupStrip` that stays out of the way during solo rounds.

### 4. Club gapping, specs, archive, and pocket strike labeler
Implemented in [`iOS/BacklogClubAndReviewComponents.swift`](../iOS/BacklogClubAndReviewComponents.swift) for [club statistics](recording-backlog.md#clubs--00160029) and [sensor testing](shot-tracking.md).

- **`ClubGappingChartCard`** — Switches between `Distance` (proportional `min–typical–max` horizontal gapping bars in `Total (GPS)` yards with loft/model metadata and adjacent-club gap badge) and `Performance` (per-club Strokes Gained and directional miss bias), filtered by `Last 10 / Last 25 / All shots`, plus a collapsible `Archived clubs` drawer preserving historical shot counts.
- **`StrikeFieldLabelerCard`** — Built for controlled pocket and range trials: pairs phone pocket position (`Front L`, `Front R`, `Back`, `On bag`) with one-tap ground-truth counters (`Ball strike`, `Practice swing`, `Palm tap`, `Turf contact`, `Bag chatter`) and a four-tile bench readout (`True ID`, `Uncertain`, `Abstained`, `Latency`).

### 5. Player dashboard, strokes gained, dispersion, and hole replay
Implemented in [`iOS/BacklogClubAndReviewComponents.swift`](../iOS/BacklogClubAndReviewComponents.swift) for [player history](player-history.md) and [round review](recording-backlog.md#round-review-and-coaching--00580140).

- **`PlayerDashboardCard`** — Rolling scoring average (`64` pt `Barlow Condensed 700`) paired with a 6-round bar sparkline, stacked scoring distribution bar (`Birdie+ / Par / Bogey / 2+`), diverging Strokes Gained bars (`Driving`, `Approach`, `Short game`, `Putting`), and a single locked practice focus banner.
- **`DispersionAndReplayCard`** — 2D green-centered lateral/depth dispersion plot with concentric 10/20-yard rings, numbered shot proximity table (`#`, `Club · Lie`, `Total (GPS)`, `To pin`), and an interactive hole replay scrubber (`Replay / Pause`, `1× / 2×` speed toggle, shot step slider).

### 6. 18Birdies scorecard transfer and 4-hour listening health
Implemented in [`iOS/BacklogClubAndReviewComponents.swift`](../iOS/BacklogClubAndReviewComponents.swift) and wired live into **Round summary → 18Birdies scorecard** via [`iOS/BacklogGalleryView.swift`](../iOS/BacklogGalleryView.swift) for [scorecard transfer](recording-backlog.md#integration-request--send-yardage-scores-to-18birdies) and [round monitoring](shot-tracking.md).

- **`EighteenBirdiesTransferCard` & `EighteenBirdiesTransferSheet`** — **Invariants:** preserves fixed `Front 9` (`1–9`) and `Back 9` (`10–18`) grids, exports unplayed holes as `—` rather than `0`, keeps handicap posting separate, and provides a one-tap copyable manual-entry companion grid plus system `ShareLink` export immediately while direct 18Birdies write API support remains unconfirmed.
- **ListeningHealthCard** shows the active audio route, input sample rate and device thermal state. It uses a labeled example in the gallery.

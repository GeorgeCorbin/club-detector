# Backlog UI component designs

Companion component specification to the [Yardage UI design spec](ui-design-spec.md), covering the UI building blocks for upcoming items in [ROADMAP.md](../ROADMAP.md) and the [Arccos and 18Birdies feature inventory](recording-backlog.md).

All components use the existing outdoor design tokens in [`iOS/Theme.swift`](../iOS/Theme.swift) (`Paper #FBFCF8`, `Ink #10261C`, `Muted #4A5C52`, `Line #D5DED6`, `Green #1F5C3A`, `Flag #B03A0B`, `Green tint #EBF3EE`, `Flag tint #FBF1EC`, plus **Barlow** and **Barlow Condensed**) and can be inspected interactively on device via **Start round → Backlog UI components** or **Round summary → Backlog UI components** (or in Simulator with `-showComponentGallery`).

## Live screens and previews

The gallery uses sample data. The resume card, quick scoring grid, score review cards and manual 18Birdies scorecard now use real Yardage rounds outside the gallery. The transfer sheet shows the saved date and actual hole numbers. It has no account-linking control. Other gallery cards remain interactive previews. The [history guide](player-history.md) describes live behavior.

## Shared container and navigation chrome

- **`BacklogSurfaceCard`** ([`iOS/BacklogCourseAndPlayComponents.swift`](../iOS/BacklogCourseAndPlayComponents.swift)) — Sun-readable card surface (`Paper` fill, `1.5` pt `Line` border, radius `14`, `16` pt padding) with `18` pt `Barlow 600` title, `14` pt `Muted` subtitle, and an optional semantic status pill (`Green` on `Green tint` or `Flag` on `Flag tint`, always written in words as well as colour).
- **`FilterChipStrip`** ([`iOS/BacklogCourseAndPlayComponents.swift`](../iOS/BacklogCourseAndPlayComponents.swift)) — Horizontal `44` pt minimum-height pill selector (`Ink` active fill, `1.5` pt bordered inactive pills) used across course filters, shot lies, club sample windows, and gallery sections.

## Component families and governing invariants

### 1. Pre-round discovery, resume, and warm-up
Implemented in [`iOS/BacklogCourseAndPlayComponents.swift`](../iOS/BacklogCourseAndPlayComponents.swift) for [recording-backlog.md § Starting a round](recording-backlog.md#starting-a-round--00020005-and-02080224-02530317) and [§ Discover and play](recording-backlog.md#discover-and-play--00000004-00320044-and-01000112).

- **`ActiveRoundResumeCard`** — Persistent in-progress strip displaying course, active hole, gross score, relation to par, and holes scored, with `Resume Hole N` as its single primary action and confirmation-guarded `Discard`.
- **`CourseFacilityCard`** — Filterable course rows (`Nearby`, `Recent`, `Saved`, `9-hole`, `Green maps`) with `44 × 44` favorite heart toggles, explicit polygon vs center-only map badges, multi-layout switching, and an off-course pocket-placement advisory (`front lead pocket, bottom microphone clear`).
- **`PreRoundWarmupCard`** — Starting-hole stepper for shotgun/back-nine starts, `Casual (Plays-like on)` vs `Tournament (Raw only)` rule switch, equipment tags, and a `15 / 30 / 60 min` range warm-up split.

### 2. Plays-like yardage, hazard carries, and field green calibration
Implemented in [`iOS/BacklogCourseAndPlayComponents.swift`](../iOS/BacklogCourseAndPlayComponents.swift) for [ROADMAP.md § P0 Pilot course](..//ROADMAP.md#p0--verify-a-pilot-course-and-prepare-offline-data), [§ P2 Hazards](../ROADMAP.md#p2--expand-course-coverage-and-hazards), and [recording-backlog.md § Replay and live map](recording-backlog.md#replay-and-live-map--01400152-and-02210252).

- **`PlaysLikeYardageCard`** — **Invariant:** never silently overwrite raw GPS distances with environmental adjustments. Shows `Plays like` and `Raw GPS` side-by-side (`Raw` / `Gust` callouts underneath Front, Center, and Back), itemized `Wind`, `Slope`, and `Air` contribution pills, and a recommended club badge.
- **`HazardCarryStrip`** — Line-of-play target rows distinguishing front **carry** (`Muted`) from back **clear** (`Ink`, `30` pt `Barlow Condensed 700`) for water crossings, bunkers, and fairway layups.
- **`GreenTargetCalibrationCard`** — **Invariant:** field GPS overrides for `Front`, `Center`, or `Back` green endpoints never destroy the underlying OpenStreetMap coordinate; every override records provenance, GPS accuracy (`±m`), and exposes a one-tap `Undo`.

### 3. Shot rules, lies, hole-out finish, undo, and quick scoring
Implemented in [`iOS/BacklogCourseAndPlayComponents.swift`](../iOS/BacklogCourseAndPlayComponents.swift) for [ROADMAP.md § P1 Record and correct a round](../ROADMAP.md#p1--record-and-correct-a-round) and [recording-backlog.md § Map and scoring](recording-backlog.md#map-and-scoring--00210031-and-00390112).

- **`ShotRuleAndLieCard` & `UndoActionBanner`** — Extends shot modifiers (`Penalty (+1)`, `Chip / recovery`, `Drop`, `Provisional`, `Pickup`) alongside a 5-state lie strip (`Tee`, `Fairway`, `Rough`, `Sand`, `Green`), an explicit **`Mark hole out`** action so the final shot on a hole receives a verified cup endpoint, and an immediate `Undo` bar. **Invariant:** point-to-point GPS shot distances are always labeled `Total (GPS)`, never `Carry`.
- **`RelativeScoreQuickCard`** — One-thumb relative-to-par grid (`Eagle` through `+3`), `Fairway` (`Miss L / Fairway / Miss R`) and `GIR` (`Hit / Miss`) chips, and a compact horizontal `PlayingGroupStrip` that stays out of the way during solo rounds.

### 4. Club gapping, specs, archive, and pocket strike labeler
Implemented in [`iOS/BacklogClubAndReviewComponents.swift`](../iOS/BacklogClubAndReviewComponents.swift) for [ROADMAP.md § P0 Decode clubs](../ROADMAP.md#p0--decode-clubs-on-device-and-register-a-bag), [§ P1 Separate strikes](../ROADMAP.md#p1--separate-strikes-from-handling-and-practice-swings), and [recording-backlog.md § Clubs](recording-backlog.md#clubs--00160029).

- **`ClubGappingChartCard`** — Switches between `Distance` (proportional `min–typical–max` horizontal gapping bars in `Total (GPS)` yards with loft/model metadata and adjacent-club gap badge) and `Performance` (per-club Strokes Gained and directional miss bias), filtered by `Last 10 / Last 25 / All shots`, plus a collapsible `Archived clubs` drawer preserving historical shot counts.
- **`StrikeFieldLabelerCard`** — Built for controlled pocket and range trials: pairs phone pocket position (`Front L`, `Front R`, `Back`, `On bag`) with one-tap ground-truth counters (`Ball strike`, `Practice swing`, `Palm tap`, `Turf contact`, `Bag chatter`) and a four-tile bench readout (`True ID`, `Uncertain`, `Abstained`, `Latency`).

### 5. Player dashboard, strokes gained, dispersion, and hole replay
Implemented in [`iOS/BacklogClubAndReviewComponents.swift`](../iOS/BacklogClubAndReviewComponents.swift) for [recording-backlog.md § Player dashboard](recording-backlog.md#player-dashboard--00050015) and [§ Round review and coaching](recording-backlog.md#round-review-and-coaching--00580140).

- **`PlayerDashboardCard`** — Rolling scoring average (`64` pt `Barlow Condensed 700`) paired with a 6-round bar sparkline, stacked scoring distribution bar (`Birdie+ / Par / Bogey / 2+`), diverging Strokes Gained bars (`Driving`, `Approach`, `Short game`, `Putting`), and a single locked practice focus banner.
- **`DispersionAndReplayCard`** — 2D green-centered lateral/depth dispersion plot with concentric 10/20-yard rings, numbered shot proximity table (`#`, `Club · Lie`, `Total (GPS)`, `To pin`), and an interactive hole replay scrubber (`Replay / Pause`, `1× / 2×` speed toggle, shot step slider).

### 6. 18Birdies scorecard transfer and 4-hour listening health
Implemented in [`iOS/BacklogClubAndReviewComponents.swift`](../iOS/BacklogClubAndReviewComponents.swift) and wired live into **Round summary → 18Birdies scorecard** via [`iOS/BacklogGalleryView.swift`](../iOS/BacklogGalleryView.swift) for [recording-backlog.md § Send Yardage scores to 18Birdies](recording-backlog.md#integration-request--send-yardage-scores-to-18birdies) and [ROADMAP.md § P1 Listen continuously](../ROADMAP.md#p1--listen-continuously-during-a-round).

- **`EighteenBirdiesTransferCard` & `EighteenBirdiesTransferSheet`** — **Invariants:** preserves fixed `Front 9` (`1–9`) and `Back 9` (`10–18`) grids, exports unplayed holes as `—` rather than `0`, keeps handicap posting separate, and provides a one-tap copyable manual-entry companion grid plus system `ShareLink` export immediately while direct 18Birdies write API support remains unconfirmed.
- **`ListeningHealthCard`** — Surfaces active input route (`Bottom mic · 48 kHz`), 4-hour battery and thermal status, green-proximity ultrasonic auto-pause toggle, and interruption/route-change recovery policy.

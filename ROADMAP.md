# Yardage roadmap

Build a private, offline-first iPhone app for shot planning, reliable round tracking and improvement based on the golfer’s own history. Keep every round playable without acoustic sensors. The [project handoff](HANDOFF.md) explains the decisions, evidence and development workflow.

The next field milestone is a complete offline nine with a scorecard that matches a paper record. The [field checklist](https://github.com/GeorgeCorbin/club-detector/issues/1) stays open until that test passes.

## Open work

### P0 · Verify a real round

- [ ] Play a mapped nine in airplane mode. Check the tee and green distances against known markers. Confirm at least two club detections, correct a mistake, pause, resume and compare all nine scores with a handwritten card.
- [ ] Test actual strikes, practice swings, putts, turf contacts and bag noise with the phone exposed, in a pocket and locked. Record missed shots, false detections, latency and uncertain matches.

### P1 · Next work without sensors

- [ ] Track equipment replacements and sensor assignment dates. Preserve the club used for every past shot.
- [ ] Review matches between imported course IDs and local layouts. Verify tee sets, ratings, slope, green endpoints and par. Track private, reversible corrections with sources and dates.
- [ ] Add a version, date and checksum for each offline layout. Audit holes, nines, shared greens and missing targets after data updates.
- [ ] Compare recency weighting with the existing personal model. Reserve new rounds for confirmation. Keep sample limits visible.
- [ ] Compare licensed imagery, green slopes, elevation and weather providers on price, coverage, offline rights, refresh limits and attribution. Keep adjusted yardages separate from raw GPS. Require measured carry before recommending a water crossing.

### P1 · Hardware and course checks

- [ ] Improve weak putter recognition, rapid putt handling and six-offset tag decoding. Measure full-bag confusion, unknown tags and overlapping signals.
- [ ] Check calls, audio routes, background interruptions, lock-screen controls, four-hour power use and thermal behavior.
- [ ] Verify hazard boundaries and tee advance prompts at all three Atlanta courses. Record GPS uncertainty alongside each observed error.

### P2 · Integrations and expansion

- [ ] Confirm a supported [18Birdies write path](docs/recording-backlog.md#integration-request--send-yardage-scores-to-18birdies). Require consent, duplicate protection, correction handling and read-back verification.
- [ ] Track verified layouts by region, compare snapshot changes and support managing course downloads.
- [ ] Evaluate watch controls, group play, photos, practice programs, optional sharing and backup sync.

## Delivered

### Round integrity

- [x] Separate visits by round ID. Save scores, GPS fixes, accuracy, evidence, pins, pending detections and the current hole. Resume after relaunch and migrate legacy cards.
- [x] Correct clubs, move starts, mark finishes, undo edits and remove shots. Record penalties, recoveries, lies, putts, chips, drops, provisionals and pickups.
- [x] Review missing scores, strokes and putts before ending. Keep the manual score authoritative.
- [x] Export and restore local backups. Preview conflicts, skip duplicates, reject stale edits and retain revisions. Reopen or delete cards with confirmation.
- [x] Test corrupt files, interrupted writes, simulated full storage, changed layouts and recovery from a backup.

### Course setup and play

- [x] Search offline, save favorites and filter recent, nearby, nine-hole and mapped courses. Show GPS distance when available.
- [x] Pick tees, round length and a starting hole. Wrap navigation at the end of the selected layout and preserve printed numbers on the scorecard.
- [x] Measure both target legs, set a pin and show mapped bunker, water and stream crossings. Estimate layups and recommend clubs using total distances.
- [x] Register consistent tags, flag duplicates and test separately. Support continuous listening, pause, pending review, cooldown and signal expiry. See [sensor testing](docs/shot-tracking.md).
- [x] Show the active audio route, sample rate and thermal state. Select a lie and undo a just-saved shot directly on the hole screen.
- [x] Share an 18Birdies manual scorecard from live and finished Yardage rounds. Keep unplayed holes blank and coordinates private.

### History and improvement

- [x] Keep imports separate from native cards. Retain excluded rounds and retired clubs. Show scoring, putts, strokes gained, GIR, fairways, saves, streaks and course summaries.
- [x] Review each hole, inspect dispersion and replay measured shots with a scrubber and two speeds.
- [x] Compare published club profiles with measured ranges, adjacent gaps and recent equipment-specific samples. Show separate local totals.
- [x] Set a dated scoring goal and practice focus. Compare before and after results and tailor a 15, 30 or 60 minute warm-up.
- [x] Estimate personal gains from supported transitions. Validate strokes remaining on held-out dates and earlier expanding windows. Show support, bias and error by lie. See [validation details](docs/player-history.md#checking-the-personal-model).

The [feature checklist](docs/recording-backlog.md) tracks the recordings in detail. The [gallery guide](docs/backlog-ui-components.md) identifies what is live and what is still a preview.

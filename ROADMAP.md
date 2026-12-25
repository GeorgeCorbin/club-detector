# Yardage priorities

The first milestone is a full offline nine that can be interrupted, corrected, finished and compared with previous rounds. Until hardware testing resumes, prioritize history integrity and useful decisions on the course. The [feature inventory](docs/recording-backlog.md) preserves the longer list from the recordings.

## P0 · Trust each score and keep every round

- [x] Separate repeat visits by round ID. Persist scores, fixes, accuracy, evidence, pin edits, pending detections and current hole. Resume an unfinished round. Preserve legacy course records on first open.
- [x] Review and replay holes, correct a club, move a start to the current position, mark a finish and undo changes. Record penalties, recoveries, lies, putts and chips independently.
- [x] Keep imports separate from native rounds. Reconcile scores and SG, retain excluded history and retired clubs, and export a local Yardage backup.
- [x] Preview backup conflicts, skip duplicates, reject stale changes and keep a revision when replacing a card. Reopen finished rounds, review earlier versions and confirm deletion.
- [x] Test corrupted files, interrupted writes under simulated storage pressure, stale previews, changed layouts and migration. Preserve the damaged files during recovery.
- [x] Record drops, provisional outcomes and pickups. Review missing scores, stroke differences and putt differences before finishing. Keep manual scores authoritative.
- [ ] Field acceptance remains open. Complete a real nine with airplane mode on, pause mid-round and reconcile the result against a paper scorecard.

## P1 · Use the history to improve decisions

- [x] Show rolling scoring, putts, SG, scoring distribution, strengths and weaknesses, fairways, both GIR definitions where available, up-and-down holes, streaks and course trends. Keep player SG and round SG distinct.
- [x] Compare published club profiles with measured samples. Group by actual equipment for gapping and by club type for skill comparisons. Draw dispersion from measured coordinates.
- [x] Estimate personal strokes gained on supported shot transitions using historical outcomes by lie and distance. Keep these estimates separate from provider SG.
- [x] Calculate line-of-play hazard crossings and conservative layups on mapped holes. Suggest clubs from total-distance history for both target legs. Preserve the raw GPS distance.
- [x] Test strokes remaining on strictly later rounds. Report support, error and bias by lie, compare with fixed distance bands and run an earlier expanding-window check. See [model validation](docs/player-history.md#checking-the-personal-model).
- [ ] Next offline work — preserve equipment assignment history when replacing sensors or clubs. Add practice goals with start dates and progress comparisons.
- [ ] Test how quickly the model adapts to changing skill. Compare recency weighting with the current fit and reserve future rounds for confirmation.
- [ ] Add a course matching review before linking imported IDs to local layouts. Verify actual tee positions, slope, ratings and par. Persist provenance and versioned, reversible front/center/back corrections.
- [ ] Package layouts with date, checksum and attribution. Audit gaps and swapped nines against scorecards. Test cold starts offline and display missing targets explicitly.
- [ ] Evaluate licensed overhead imagery, green slopes, elevation and weather. Keep any plays-like estimates separate from raw measurements. Require measured carry before offering a club for clearing water.

## P1 · Resume field validation when clubs are available

- [x] Scan consistent signatures, flag duplicate registrations, test tags separately and listen continuously with explicit round controls. Detect transitions, expire stale identity and recover pending events after relaunch. See [sensor testing](docs/shot-tracking.md).
- [ ] Collect labeled actual strikes, practice swings, turf contacts, palm taps and bag chatter with the phone exposed, in a pocket and locked. Run the full bag including unknown and overlapping tags. Track false events per hour, misses, latency and abstentions.
- [ ] Improve weak putter identity, rapid putts inside the duplicate window and six-offset tag decoding. Test calls, audio routes, lock screen actions, four-hour power and thermal behavior.
- [ ] Walk a mapped hole offline. Compare fixes against known targets, verify all three Atlanta courses' hazard boundaries and test suggested hole advance with manual override. Reconcile a nine against a paper scorecard.

## P2 · Integrations and additional surfaces

- [x] Offer the 18Birdies manual grid during play and in finished Yardage rounds. Preserve actual hole numbers and blank scores. Keep coordinates out of the shared text.
- [ ] [18Birdies transfer](docs/recording-backlog.md#integration-request--send-yardage-scores-to-18birdies) needs a supported write path, consent, duplicate protection, corrections and read-back verification.
- [ ] Compare geometry coverage, cost, offline rights and refresh limits across sources. Track verified layouts by region and report regressions when snapshots change.
- [ ] Revisit watch and lock-screen controls, favorites, course download management, backup sync, group play, photos, training plans and optional sharing after the solo round is reliable.

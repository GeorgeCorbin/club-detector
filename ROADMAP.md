# Roadmap to the first tracked round

First milestone — walk one mapped hole with airplane mode enabled, see credible green distances, record two correctly identified shots and correct a mistake. Run the course and sensor work in parallel. Start with the first three tasks.

## P0 • Verify a pilot course and prepare offline data

- [ ] Pick a course, layout and tees. Compare each numbered hole with the course scorecard. Flag missing or duplicate holes, swapped nines, shared greens and practice areas.
- [ ] Inspect front, center and back points on each green. Record source, date and confidence. Support private corrections from field GPS observations with undo.
- [ ] Package a selected layout locally with version, checksum, attribution and last update. Test cold launch without reception and show missing targets explicitly.
- [ ] Walk one hole and compare several known locations to surveyed markers or matched rangefinder targets. Record error per target alongside GPS uncertainty. A flag measurement only tests a known pin.

## P0 • Build an iPhone yardage screen

- [ ] Add an iOS SwiftUI target and Core Location permission flow. Show nearby layouts and manual hole selection. Handle denied, stale and low-accuracy fixes.
- [ ] Port distance math using the Python tests as reference. Show front, center, back, yards/meters, accuracy and age. Label approximate endpoints separately. Allow manual pin placement.
- [ ] Verify on a physical phone with GPS, airplane mode and screen lock. Keep manual distances available if microphone access fails.

## P0 • Decode clubs on device and register a bag

- [ ] Extract a platform-neutral Swift signal module. Check against OSSTagLab frame outputs, estimate rest frequency, decode six signed offsets, measure cycle drift and refuse weak matches.
- [ ] Capture repeated wake and rest samples per club, associate a user label, persist locally and support rename, replace and delete. Flag conflicting signatures instead of overwriting.
- [ ] Test a full bag including putter, unknown tags and overlapping signals on iPhone. Report confusion matrix, abstentions and detection latency with independent trials.

## P1 • Listen continuously during a round

- [x] Start and pause continuous listening with a round. Require repeated identity readings, expire stale identity and wait for a new identification after each event. See the [sensor test guide](docs/shot-tracking.md).
- [ ] Handle sample-rate changes, route changes, calls, interruptions and lock-screen behavior. Benchmark battery and heat for four hours.
- [ ] Keep processing on device. Store derived events only by default. Include a visible listening indicator and delete/export controls.

## P1 • Separate strikes from handling and practice swings

- [ ] Collect labeled ball strikes, palm taps, turf contacts, bag chatter, misses and practice swings with the phone in different pockets.
- [x] Combine club identity with post-impact hops, sustained tone changes or alternate putter patterns. Replay reference recordings offline.
- [ ] Improve weak putter recognition and measure the effect of impact-band energy on real strikes.
- [ ] Deduplicate repeated signals without merging rapid putts. Measure false shots per hour and missed shots by club on new rounds. Prompt for ambiguous cases.

## P1 • Record and correct a round

- [x] Save shot time, club, optional position and accuracy, hole and evidence locally. Pair consecutive confirmed locations on the same hole and session.
- [ ] Mark drops, provisional balls and pickups alongside existing penalty and recovery tags.
- [ ] Support add, move, undo, change club and remove. Require a marked finish for the last shot. Never label GPS displacement as carry.
- [ ] Recover after app termination, test offline export and deletion, and reconcile one complete nine against a handwritten log.
- [ ] [Send completed scorecards from Yardage to 18Birdies](docs/recording-backlog.md#integration-request--send-yardage-scores-to-18birdies) and verify the saved round.

## P2 • Expand course coverage and hazards

- [ ] Track verified layouts by region, audit missing greens and schedule snapshot updates with regression reports. Preserve local fixes.
- [ ] Compare open geometry and licensed providers on the same courses. Verify offline rights, costs, refresh limits and attribution before integration.
- [ ] Add polygon-based distances along the player's line, water and bunker carry points, layups and tee sets. Test side approaches, doglegs and shared greens.
- [ ] Add suggested hole advance with manual override. Evaluate watch display and club-distance statistics after field data is reliable.

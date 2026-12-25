# My game

Open **My game** from the start screen. **Player** supports the last 5, 10, 20 or all eligible rounds. Switch between Combined, Arccos and Yardage. Select a skill to inspect its shot groups. **Rounds** includes excluded rounds, season and course filtering, scored hole detail and replay. **Clubs** separates imported equipment and Yardage totals. **Courses** groups by source course ID to avoid combining similarly named layouts.

## Working with your history

- Under **Player → Practice goal**, set a gross score per 18, start date and focus skill. The card compares the most recent five eligible rounds before the start date with up to five recent rounds from that day onward. It follows the source filter independently of the dashboard window. Positive strokes saved means your average fell. A positive gap means you are above your target. This is a scoring target, separate from a handicap. SG comparisons only use supported imported shots.
- The focus changes how **Start round → Warm up** allocates practice time. Goals, favorite courses and warm-up duration are local preferences outside the round backup.
- In **Clubs**, Smart shows imported distances. Measured shows median total and the middle 50% of included distance samples. Performance shows mean event SG. **Last 10**, **Last 25** and **All shots** filter qualifying observations separately per equipment ID. Measured gaps require five qualifying distances for each club. Retired equipment and local Yardage totals stay separate. The filter never changes live recommendations.
- In **Rounds**, pick a scored hole, select individual shots or drag the slider. Tap **1×** to double the replay speed. Distances remain blank where the endpoint is unknown.

## What each number means

| Question | Calculation |
| --- | --- |
| What did I score? | Imported gross equals the sum of one stroke plus penalties for each distinct event. Native scores come from the confirmed card. Missing scores stay blank. |
| How am I scoring? | Use scored holes from eligible rounds. Sum first, then multiply by 18 and divide by holes played. Nine-hole rounds have half the weight of full rounds. |
| Why does player SG differ from round detail? | Player SG removes flagged recoveries. Round detail retains them. A hole contributes to SG only with complete SG and skill data. Never subtract penalties again from supplied SG. |
| What counts as a putt? | The imported skill drives the count. A putter played off the green can be a chip. A recorded native role takes priority over lie, then the club fallback. |
| What counts as sand? | Use starting lie for the short-game split. Preserve the original subcategory separately. |
| Which GIR? | Scorecard GIR uses known played-hole flags. Published approach GIR displays only when the complete selected round ID set matches the published window. Its proprietary denominator is not inferred. |
| Which short-game opportunities? | The dashboard uses hole-level up-and-down chances. A single hole may contain multiple short-game events. Three-or-more putts includes four-putts. |
| What does the practice focus mean? | The skill with the most negative player SG in the selected window. It describes observed losses without forecasting improvement. |
| Which club distance? | Smart Distance, range and club SG are imported values. Measured shows the median and interquartile range from included distance samples in eligible rounds. Missing sample SG remains missing even if event SG exists. |
| How does the map choose a club? | Active equipment only, at least five eligible total distances. Five qualifying local measurements for a matching club name take priority over an imported suggestion. No putter or retired equipment. Local totals exclude penalties, recoveries, chips, manual exclusions, distances under 10 m and missing endpoints. |
| Why is a final segment blank? | Missing GPS stays missing. The recorded pin is a reference marker. A native last shot needs an explicitly marked finish for a measured distance. |

**Personal comparison** uses historical gross strokes remaining by lie and distance to the recorded pin. The engine orders observations by distance, pools bins with at least 12 observations and merges decreasing neighbors by sample weight. It interpolates only inside supported distances. A transition earns the difference in expected remaining strokes minus one and any penalties. On a new Yardage hole, set a pin, record lies, mark the final position and reconcile the card. A final endpoint must be within five metres of the saved pin. These experimental estimates are sensitive to GPS error and never enter the imported SG bars.

## Refresh history privately

The converter takes the existing Dashboard export folder. It does not access accounts, download data or change the originals. Choose a location outside this repository for the output. The converted snapshot contains private shot coordinates.

~~~sh
python3 tools/arccos.py "/path/to/Dashboard export" "/private/location/history.yardage"
make test HISTORY="/private/location/history.yardage"
~~~

Use **My game → … → Import Arccos snapshot** and review the count. An import replaces the imported snapshot. It does not append another copy or replace Yardage rounds. Keep the original exports for the full audit trail. This snapshot is a selected analytics dataset. Repeated original rows are not merged into the distinct dashboard events. IDs, scores, coordinates, club references and player windows are checked. Missing endpoints do not inherit invalid remaining-distance sentinels.

## Save, restore and correct rounds

**My game → … → Export Yardage rounds** saves a private JSON backup with scores, pins, locations, shots, pending reviews and earlier card versions. Keep a copy outside the app. Sensor registrations and imported Arccos data are separate.

**My game → … → Restore Yardage rounds** previews a backup before it changes anything. Current backups preserve event timestamps at full precision. Older version 1 exports with whole-second dates are supported. Files over 64 MiB, invalid coordinates, duplicate round IDs, inconsistent hole lists and unsupported versions are rejected.

| Preview | What happens when you confirm |
| --- | --- |
| New round | The round is added. |
| Already saved | The matching record is skipped. |
| Different version | The phone copy stays unless you select replacement. Replacement saves the previous card as a revision. |
| Open round or course conflict | The import skips that record. Resolve the existing open round and preview again. |

A stale preview cannot replace newer edits. Yardage saves changed records to new files and switches the library index in one atomic write. A failed write leaves the previous index in place. If the library cannot load, recovery from a validated backup requires confirmation. Yardage keeps a private copy of the unreadable folder in Application Support and opens a new library containing only the backup. Files missing from that backup need separate recovery. There is no automatic cloud sync.

In **My game → Rounds**, open a finished Yardage card and scroll to **Manage round** to reopen it or a prior revision. Return to the start screen and resume to make corrections. The last card remains in revision history. Only finished rounds appear in stats. Finish or discard any other open round at that course first. Deleting or discarding a round removes its history from the active library. A layout reorder preserves printed hole numbers. A changed par, hole set or scheduled nine blocks resumption for review.

## Check the scorecard

- In the club picker, use **Type & ball** to mark a shot after a drop or declare a provisional. Mark the first shot after a drop to prevent measuring the previous ball to the drop site. Enter penalties separately.
- Resolve provisional balls as counted or abandoned. An abandoned ball stays in shot history and contributes no strokes, putts or club distances. Undo is available in Round summary.
- In **Round summary**, mark a pickup without assigning an automatic score. Picked-up holes cannot produce a personal shot comparison.
- **End round** brings up a review for missing scores, pickups and discrepancies between a card and its logged shots. Accept the logged totals or edit a score. You can keep a manual score even without a shot log. Blank holes stay blank. Resolve pending shots and provisionals first.
- **18Birdies scorecard** in the summary or a finished Yardage round gives you a grid for manual entry. Copy or share the score-only text. The feature never signs in or posts to another account.

## Checking the personal model

Open **My game → Player → Personal model**. The check needs ten test rounds and earlier eligible data on a different date. It uses the full import independent of dashboard filters. Fit on earlier eligible rounds, hold out the most recent ten, and include any additional rounds on the same UTC date as the first test round. No held-out outcomes or provider SG enter the fitted curves. For each shot, predict strokes remaining before that shot, including penalties, and compare against actual strokes to finish. Each supported shot has equal weight.

The report compares mean absolute error on the same positions with two simpler estimates. One uses the training mean for the lie. The other uses lie and fixed distance bands with at least 12 samples, falling back to lie alone when sparse. Boundaries in yards are 1, 3, 6, 10 and 20 on greens and 25, 50, 100, 150, 200, 300 and 400 elsewhere. Positive bias means the prediction was high. A separate comparison pairs personal gains with provider SG on valid transitions. Their benchmarks differ. High correlation does not establish agreement or prove club-selection accuracy.

Run the performance tests with your converted snapshot to repeat the check and an expanding-window test.

~~~sh
make performance HISTORY="/private/location/history.yardage"
~~~

The second test only uses rounds before the holdout. It starts after at least ten training rounds and refits before each subsequent UTC day. Normal play uses all eligible imported history.

## Live play and limits

Choose **Save & exit** in Round summary to resume from the last hole. Resolve any pending shots before **End round**. On a new visit to that course, a finished round remains in history. The first visit after upgrading preserves the earlier course bucket as one open round, since older records could span outings. Check the recovered card before continuing.

In the expanded map, tap or drag a target and open **Shot plan** at the bottom. Bunker and water entry and exit are straight-line estimates where geometry is available. A stream centerline has no known width. A layup reserves a margin for GPS uncertainty. Total includes roll, so a club recommendation cannot certify a carry. Mapped tee lengths and hazard geometry still need field verification.

Further work includes model calibration, equipment identity across local replacements and linked course versions. Satellite basemaps, live wind adjustments, provider sync and direct 18Birdies posting are outside this build.

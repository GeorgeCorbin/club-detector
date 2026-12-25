# My game

Open **My game** from the start screen. **Player** supports the last 5, 10, 20 or all eligible rounds. Switch between Combined, Arccos and Yardage. Select a skill to inspect its shot groups. **Rounds** includes excluded rounds, season and course filtering, scored hole detail and replay. **Clubs** separates imported equipment and Yardage totals. **Courses** groups by source course ID to avoid combining similarly named layouts.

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

**Export Yardage rounds** creates a separate private JSON backup with scores, pins, shots, review state and locations. Keep it private. There is no restore screen yet. **Scorecard for manual entry** in a finished round shares only course, date, available tee, scored holes, par, putts and totals. No third-party account is written.

## Live play and limits

Choose **Save & exit** in Round summary to resume from the last hole. Resolve any pending shots before **End round**. On a new visit to that course, a finished round remains in history. The first visit after upgrading preserves the earlier course bucket as one open round, since older records could span outings. Check the recovered card before continuing.

In the expanded map, tap or drag a target and open **Shot plan** at the bottom. Bunker and water entry and exit are straight-line estimates where geometry is available. A stream centerline has no known width. A layup reserves a margin for GPS uncertainty. Total includes roll, so a club recommendation cannot certify a carry. Mapped tee lengths and hazard geometry still need field verification.

Backend work still awaiting fuller UI includes model calibration and uncertainty, equipment identity across local replacements, linked course versions, restoring native backups and revising finished cards. Satellite basemaps, live wind adjustments, provider sync and direct 18Birdies posting are outside this build.

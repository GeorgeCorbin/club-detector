# Golf app feature checklist

Checked items work in Yardage. Open items describe remaining functionality or validation. The [roadmap](../ROADMAP.md) sets priorities and the [component guide](backlog-ui-components.md) distinguishes live screens from gallery previews. Times refer to the two supplied recordings.

## Arccos • 12-07-20 recording

### Starting a round • 00:02–00:05 and 02:08–02:24, 02:53–03:17

- [x] Open the course finder, search offline, save courses and filter nearby, recent, saved, nine-hole and mapped layouts. Identify listings without playable data.
- [x] Select a tee set, 18 holes or a nine and a starting hole. Remember tee and length preferences, resume the actual hole and keep printed numbers.
- [x] Choose a 15, 30 or 60 minute warm-up, allocate extra time to a focus skill and show microphone placement guidance.
- [ ] Add a preferred home course, city details across the directory, facility grouping, download management and off-course confirmation.
- [ ] Add device selection, laser pairing, status and cancellation.
- [ ] Add tournament rules, alternate scoring methods, ball details, pre-round strategy and a post-round experience rating.

### Player dashboard • 00:05–00:15

- [x] Filter scoring average, distribution, trends, putts and four skill categories by source and recent-round window. Separate player and round strokes gained.
- [x] Identify the largest observed loss and inspect its shots. Lock a focus, set a dated gross scoring target and compare progress.
- [x] Show bounce-back rate, best 18, par-or-better streak, fewest putts and longest drive for the selected window.
- [x] Inspect personal prediction coverage, errors by lie and bias against later rounds.
- [ ] Add a handicap target, benchmark repeated poor holes and test improvement forecasts.
- [ ] Expand career records with dated achievements, category bests, most pars and longest putt. Build practice drills.

### Clubs • 00:16–00:29

- [x] Compare Smart Distance, measured totals and performance. Filter measured distance and event SG by the latest 10, 25 or all qualifying samples per club.
- [x] Show imported manufacturer, model, use counts, distance ranges, adjacent gaps, reported bias and SG. Retain retired profiles and separate local measurements.
- [x] Register, replace and remove sensors. Flag duplicate signatures and run a separate test panel.
- [ ] Track loft, replacement dates and assignment history. Compare any two selected clubs side by side.
- [ ] Add handicap-based filters, per-club coaching and expanded putter metrics.

### Courses and activity • 00:30–00:58, 01:54–02:08

- [x] Search round history by course, filter by season and source, and review excluded rounds separately.
- [x] Count eligible courses and rounds. Show average relative score, best 18, hole averages and links to individual rounds.
- [x] Preserve separate visits and support local import, backup, restore, revision history and confirmed deletion.
- [ ] Add a course history map with clusters, sorting controls, per-course hole and shot totals, trend lines and nine-hole splits.
- [ ] Add travel summaries, activity photos, handicap posting and per-course insights, distributions, skill trends and opportunity rankings.

### Round review and coaching • 00:58–01:40

- [x] Review gross, relative score, putts, penalties, recorded holes and numbered shots. Share score-only text.
- [x] Record shot time, club, optional GPS and accuracy. Correct, undo or remove shots, set a finish, and reopen a completed card.
- [x] Record penalties, recoveries, drops, provisional outcomes and pickups. Check missing scores, logged strokes and putts before finishing.
- [x] Show available lies, distances, SG and recovery flags. Plot lateral and depth errors, approach distance bands, greens, proximity, short-game lies and putting distance bands.
- [ ] Add round-level fairway, GIR and save summaries, goal comparisons, weather, distance played and a narrative.
- [ ] Add driving miss patterns, inside-target counts, missed saves and a hole-by-hole opportunity matrix.
- [ ] Rank key shots, clubs and stretches. Chart cumulative performance and elapsed time. Add benchmark comparisons, coaching and full-screen satellite review.

### Replay and live map • 01:40–01:52 and 02:21–02:52

- [x] Review measured segments with previous, next, play, pause, slider, shot selection, zoom and 1× or 2× playback.
- [x] Show hole metadata, tee length, front, center and back readings, a hole chooser, shot trail and score controls. Suggest the next tee with manual override.
- [x] Tap or drag a target to measure both legs from GPS or the tee. Place a daily pin, inspect hazard edges and layup margins and see club recommendations.
- [ ] Add animated flight paths, synchronized score, weather and performance overlays, hole handicap and distance arcs.
- [ ] Add satellite imagery, green slope arrows and legend, elevation, wind and adjusted distances. Explain gust, temperature, humidity, slope and altitude effects separately. Integrate laser pin readings.

## 18Birdies • 12-11-11 recording

### Discover and play • 00:00–00:04, 00:32–00:44 and 01:00–01:12

- [x] Show saved courses, distances and coverage. Select a different course before starting. Show estimated tee lengths and support manual scoring or acoustic review.
- [x] Resume with gross, score to par, pending shots and holes played. Finish, pause, discard with confirmation and exclude a round from player stats.
- [ ] Add previews, photos, access and par-3 filters, ratings, slope, social context, list/map switching, forums and tips.
- [ ] Support team formats, visibility, partners, guests, QR invitations and live score links.

### Community, improvement and profile • 00:04–00:21 and 00:31

- [x] Browse the bag, player trends and activity. Review past rounds, scoring goals, practice focus, learned distances and club suggestions.
- [ ] Add handicap information, per-par averages, arbitrary period comparisons, favorite rounds, manual past-round entry and editable club distances.
- [ ] Evaluate feeds, friends, messages, alerts, photos, QR profiles, swing analysis, video feedback and saved clips.

### Map and scoring • 00:21–00:31 and 00:39–01:12

- [x] Change holes, pan, zoom, place pins and record shots. Score relative to par, adjust putts and track fairway, GIR and saves.
- [ ] Add tee edits, recenter controls, live dispersion overlays, group scores and left/right fairway misses.
- [ ] Decide whether any premium previews or upgrade flows belong in this private app.

## Integration request • Send Yardage scores to 18Birdies

- [x] Offer a manual transfer grid, copy and share. Include the course, date, tees, start, printed hole numbers, gross and putts. Keep blank holes distinct from zero and handicap posting separate.
- [ ] Check manual entry end to end against the destination app for front nine, back nine and full rounds.
- [ ] Confirm a supported write API, partner integration or import. The [past-round guide](https://help.18birdies.com/article/51-entering-a-past-round) covers manual entry.
- [ ] Implement account connection and disconnection, preview and consent, verified receipt, offline retries and duplicate-safe corrections.

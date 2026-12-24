# Golf app feature inventory

These notes cover the visible controls, workflows and previews in the two supplied screen recordings. Times are approximate elapsed times. A visible menu or upgrade prompt establishes a feature idea, not how its underlying service works. The checklist includes refinements to features Yardage already supports. No identifying player data or recordings are stored here.

## In this iteration

- [x] Open on a course finder, with a way back from a hole, quick access to the bag and optional resume.
- [x] Search the offline directory by name. Distinguish detailed layouts, yardage-only layouts and listings without hole data.
- [x] Tap or drag a target and update both legs. Keep raw distances distinct from adjusted distances. Use green center until an actual pin is available.

## Arccos • 12-07-20 recording

### Starting a round • 00:02–00:05 and 02:08–02:24, 02:53–03:17

- [ ] Show a preferred course, nearby alternatives with distance, heart toggle, recent, favorite and downloaded lists. Show green map availability, city, holes and multiple layouts at a facility.
- [ ] Confirm a course when away from its grounds. Explain phone placement during play.
- [ ] Choose shot detection device, pair a laser rangefinder, show pairing status and handle cancellation.
- [ ] Choose starting hole, tee color, casual or tournament round, scoring method, ball brand and model. Remember common selections.
- [ ] Plan a personalized 15, 30 or 60 minute range warm-up and offer pre-round strategy.
- [ ] Gather a post-round experience rating.

### Player dashboard • 00:05–00:15

- [ ] Set a handicap target, track scoring average, gap to goal, recent rounds, direction of change and scoring distribution.
- [ ] Chart strokes gained by driving, approach, short game and putting over a rolling round window.
- [ ] Recommend an improvement area, quantify potential gains, lock a focus, track progress and suggest practice.
- [ ] Track recovery after poor holes and repeated bad holes against a benchmark.
- [ ] Keep career highlights with dates and courses, including streaks, category bests, fewest putts, most pars and longest putt.

### Clubs • 00:16–00:29

- [ ] Switch between distance and performance. Filter by handicap goal or last N shots.
- [ ] Store model, loft, manufacturer and shot count. Show typical distance, expected range, gapping bars and side-by-side comparison.
- [ ] Archive removed clubs with dates. Preserve shot histories and separate putter metrics.
- [ ] Show per-club strokes gained, strengths, weaknesses and directional bias.

### Courses and activity • 00:30–00:58, 01:54–02:08

- [ ] Season filter, list/map switch, clustered markers, name search and sorting by play frequency, name or best score.
- [ ] Count courses, rounds, holes and shots. Include averages, best scores, trend lines and nine-hole layouts.
- [ ] Build a golf travel history with first course, most-played course, years, regions, continents and new courses.
- [ ] Offer activity filters, search, round photos, stats, edit, handicap posting and additional actions.
- [ ] Summarize each course across rounds. Include generated insights, score distribution, drill-down, strokes gained by facet, best and opportunity holes, and front/back nine tables.

### Round review and coaching • 00:58–01:40

- [ ] Interactive scorecard with hole details, gross and relative score, goal comparison, weather, distance played and sharing.
- [ ] Round narrative, generated summary and comparison against typical performance. Show fairways, greens in regulation, up-and-downs and putts.
- [ ] Show shot tables with club, lie, distance, proximity and contribution. Plot dispersion, lateral and depth errors.
- [ ] Driving misses, penalties, median and longest shot. Approach performance by distance bucket, green hits, proximity and inside-target counts.
- [ ] Short-game results by lie, chips inside thresholds, sand and rough results, missed saves and hole-by-hole opportunity matrix. Add a dedicated putting breakdown.
- [ ] Rank clubs and their key shots. Plot cumulative performance, elapsed time, strong and weak stretches with tappable holes.
- [ ] Compare with elite benchmarks. Rank highlights and lost opportunities, identify recovery shots and show tips.
- [ ] Satellite hole review with numbered shots, club and distance labels, shot rows, penalties and full-screen mode.

### Replay and live map • 01:40–01:52 and 02:21–02:52

- [ ] Animate recorded paths with previous/next, play/pause, timeline scrubber, playback speeds and synchronized score, wind, temperature and performance overlays.
- [ ] Hole strip, score to par, par, handicap, tee length, shot count, add shot, putt adjustment and overflow actions.
- [ ] Satellite imagery, manual pin setting, green slope visualization with directional arrows, color legend, filters and strategy.
- [ ] Show wind, elevation and adjusted distances for both measurement legs. Recommend clubs from the bag.
- [ ] Expand front/center/back into raw, adjusted and gust distances. Explain wind, slope, temperature, humidity and altitude contributions. Support laser distance to pin.

## 18Birdies • 12-11-11 recording

### Discover and play • 00:00–00:04, 00:32–00:44 and 01:00–01:12

- [ ] Course photos, home course, public/private/resort, par-3 and nine-hole filters, saved courses, ratings, members, distance, list/map switching and friends who play there.
- [ ] Nearby course suggestion, preview before starting, switch course, course-specific forum, tips and personal course stats.
- [ ] Round setup with starting hole, 18/front/back, classic scoring, smart tracking and team mode. Show tee color, yardage, rating, slope, visibility, tournament settings and handicap exclusion.
- [ ] Add players by name, recent partners, friends, guest, QR or invitation. Share live scores by link.
- [ ] Persistent in-progress strip, resume, continue, finish and confirm deletion. Display current hole, gross, score to par and scoring counts.

### Community, improvement and profile • 00:04–00:21 and 00:31

- [ ] Community feed, compose post, add photo, friends, messages, alerts, QR and profile actions.
- [ ] Swing analyzer, instant playback, practice feedback, signature and saved swing clips.
- [ ] Profile totals, preferred course, handicap, bag, scoring trends and average per par class. Set scoring goal, find weaknesses and filter or compare periods.
- [ ] Round list, favorites, date/round filters, past round entry, participants, tee, score distribution, handicap eligibility and course links.
- [ ] Tracked shots, editable club distances, learned distances and club recommendation previews.

### Map and scoring • 00:21–00:31 and 00:39–01:12

- [ ] Satellite layer, tee edit, location recenter, zoom tools, distance arcs, dispersion overlays, green maps, wind/slope previews and precise pin edits.
- [ ] Show hole metadata, tee yardage, handicap, front/center/back bubbles and previous/next hole controls. Let a preview become a live round.
- [ ] Manual track-shot action, quick score grid relative to par, putts, other stats, group scores, finish hole, reopen and correct.
- [ ] Separate premium previews and upgrade flows from basic yardage. Decide later whether any subscription UI belongs in this private app.

## Integration request • Send Yardage scores to 18Birdies

Goal — score once in Yardage and save the round to the player's own 18Birdies round history without retyping scores.

- [ ] Verify a supported write API, partner integration or scorecard import with 18Birdies. Its [past-round guide](https://help.18birdies.com/article/51-entering-a-past-round) documents manual entry. Direct write access remains unconfirmed.
- [ ] Let the player connect and disconnect their account. Offer **Send to 18Birdies** after a round with a preview of the course, date, tees, starting hole, holes played, gross scores and total.
- [ ] Preserve front-nine and back-nine numbering. Distinguish unplayed holes from zero strokes. Transfer putts and other stats only when supported. Keep handicap posting separate.
- [ ] Report success only after confirmation. Handle offline retries and corrections without duplicating rounds. Verify 9- and 18-hole transfers against the destination history.
- [ ] If direct transfer is unavailable, provide a scorecard matching the manual entry flow. Keep direct integration open until a supported transfer is verified.

## Suggested order after field testing

1. Verify course accuracy and gesture usability, add tee choices and a manually placed daily pin.
2. Add round history, shot capture, undo, penalties, putts, export and recovery. Preserve original observations.
3. Establish enough labeled shots for personal club distances, dispersion and recommendations.
4. Evaluate imagery and elevation rights, green mapping, weather, coaching, sharing and watch support separately.

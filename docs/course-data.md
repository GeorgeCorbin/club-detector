# Course coverage and yardage

The pilot uses [shiren358/golf-course-data at b73680e](https://github.com/shiren358/golf-course-data/tree/b73680e59851eae286ca71a5bca2a64dc81b306a), derived from [© OpenStreetMap contributors](https://www.openstreetmap.org/copyright), [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/). Keep attribution visible in the app and review database sharing obligations before redistribution. The raw download stays outside Git and its digest is checked before extraction. Git includes the generated iPhone catalog (`Courses.tsv`, `Courses.pack`) and the detailed Atlanta data (`Atlanta.json`, `Geometry.json`). See [iPhone search and coverage](atlanta.md#search-and-coverage) for selectable layouts and rebuild steps.

| Snapshot measurement | Count |
|---|---:|
| Named listings | 21,344 |
| Listings with at least one hole record | 9,044 |
| Hole records | 146,758 |
| Records with front, center and back | 140,578 |
| Records lacking at least one target | 6,180 |

These are records, not independently verified layouts. A listing can contain multiple courses or just a single mapped hole. For example, this snapshot returns only hole 13 for Pinehurst No. 2 (w1358696570). Check the actual pilot layout before a round.

## What the numbers mean

Use the current ball position or a fresh phone fix. The CLI computes horizontal great-circle distance with mean Earth radius 6,371,008.8 m, converts to yards and rounds once. The default demo starts at the mapped hole-line origin, which may differ from the selected tees. Distances can differ from scorecard lengths around a dogleg.

The [upstream builder](https://github.com/shiren358/golf-course-data/blob/b73680e59851eae286ca71a5bca2a64dc81b306a/tool/build.py) estimates fixed front and back from the last approach segment. A side approach can reverse which is nearer. Without boundaries the green coordinate can be just a line endpoint. Show only an approximate target in that case. Exact pin distance requires a current cup position. For a moving front/back view, intersect a line from the player through a verified interior target with the green polygon.

## Coverage strategy

1. Start with the open snapshot, verify the user's usual layouts, and retain per-hole provenance and local edits. Fetch course packs before play. Phone positions stay local.
2. Use [OpenGolfAPI](https://github.com/opengolfapi/data) as a potential directory and scorecard supplement. Match by location, layout and hole sequence. A clubhouse coordinate cannot provide hole distances.
3. For gaps, evaluate [iGolf Simple GPS and vector maps](https://igolf.com/solutions/golf-course-data/) and [Golfbert polygons](https://golfbert.com/). iGolf advertises over 40,000 courses. Confirm the actual sample layouts, freshness, offline storage, redistribution rights and price. Keep licensed layers separate. No account, payment or license was requested.

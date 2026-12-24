# Atlanta on iPhone

Open Yardage.xcodeproj in Xcode. Choose Yardage and an iPhone simulator, then press Run. The app targets iOS 17 or later. Tee preview requires no permissions. Tap the course name to change courses, the grid button to jump to any hole, or the unit menu to switch between yards and meters. Next hole advances one hole. On hole 18 it changes to First hole. The landscape is decorative and shows neither the hole layout nor the pin location.

The largest number is the distance to the center. The flanking numbers are distances to the front and back. With accessibility text sizes the readings stack vertically and the bottom controls stay within reach. The app follows the system appearance. To inspect the grid directly in Simulator, add the launch argument `-showHolePicker`.

For a private device build, add an Apple Account in Xcode Settings, connect and trust the unlocked iPhone, select the Yardage target under Signing & Capabilities and choose your Personal Team with automatic signing. Choose the phone as the run destination. Follow pairing prompts and enable [Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device/) when prompted. Restart and confirm on the device, then Run. No App Store submission is needed. [Free personal provisioning](https://developer.apple.com/help/account/basics/about-your-developer-account/) lasts seven days. Rebuild from Xcode before a round if needed. Keep signing settings local.

Select Live GPS on the course and allow precise location while using the app. Location is processed locally. The screen hides readings when the fix is over 15 seconds old, has uncertainty above 25 m, or is farther than 2.5 km from the green. Select the hole manually. A mapped tee may differ from your tee markers. Fixed targets do not account for today's cup, slope or a dogleg. The Mac tag detector is separate.

## Data and checks

The bundled Atlanta.json subset is © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/), via [golf-course-data](https://github.com/shiren358/golf-course-data/tree/b73680e59851eae286ca71a5bca2a64dc81b306a). Rebuild with make data followed by python3 tools/atlanta.py. The snapshot includes 54 holes and all 162 green targets.

All hole numbers and pars matched Yard Buddy. Maximum absolute differences in rounded yards from mapped tees using Core Location are below. These sources may share mapping data. Cross-check on the course before relying on GPS accuracy.

| Layout and comparison | Par | Front | Center | Back |
|---|---:|---:|---:|---:|
| [Alfred “Tup” Holmes](https://yardbuddygolf.com/course/alfred-tup-holmes-golf-course) | 72 | 4 | 1 | 2 |
| [Chastain Park](https://yardbuddygolf.com/course/chastain-park-golf-course) | 71 | 2 | 0 | 3 |
| [Browns Mill](https://yardbuddygolf.com/course/browns-mill-golf-course) | 72 | 3 | 0 | 2 |

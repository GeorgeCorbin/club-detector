import CoreLocation
import SwiftUI

struct Point: Decodable {
  let lat, lon: Double
  var location: CLLocation { CLLocation(latitude: lat, longitude: lon) }
}
struct Hole: Decodable {
  let number, par: Int
  let front, back: Point?
  let green, tee: Point
}
struct Course: Decodable {
  let name, id: String
  let holes: [Hole]
}
final class GPS: NSObject, ObservableObject, CLLocationManagerDelegate {
  let manager = CLLocationManager()
  @Published var fix: CLLocation?
  @Published var denied = false
  var active = false
  override init() {
    super.init()
    manager.delegate = self
    manager.desiredAccuracy = kCLLocationAccuracyBest
  }
  func toggle(_ on: Bool) {
    active = on
    if !on {
      manager.stopUpdatingLocation()
      fix = nil
      return
    }
    if manager.authorizationStatus == .notDetermined {
      manager.requestWhenInUseAuthorization()
    } else {
      locationManagerDidChangeAuthorization(manager)
    }
  }
  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    denied = [.restricted, .denied].contains(manager.authorizationStatus)
    if denied { fix = nil }
    if active && [.authorizedAlways, .authorizedWhenInUse].contains(manager.authorizationStatus) {
      manager.startUpdatingLocation()
    }
  }
  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    if active { fix = locations.last }
  }
  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) { fix = nil }
}
@main struct YardageApp: App {
  var body: some Scene { WindowGroup { Home() } }
}
extension Color {
  init(_ rgb: Int) {
    self.init(
      red: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 255) / 255,
      blue: Double(rgb & 255) / 255)
  }
}
let pine = Color(0x083D34)
let sky = Color(0xD6ECF5)
let dusk = Color(0x142F46)

struct Round: View {
  let course: Course
  let exit: () -> Void
  @AppStorage var index: Int
  @StateObject var gps = GPS()
  init(course: Course, exit: @escaping () -> Void) {
    self.course = course
    self.exit = exit
    let key = "last." + course.id
    _tracker = StateObject(wrappedValue: Tracker(course: course.id))
    _index = AppStorage(wrappedValue: 0, key)
  }
  var layout: Layout { Layout.all[course.id] ?? Layout(lines: [:], layers: []) }
  @StateObject var tracker: Tracker
  @State var tracking = false
  @State var bag = false
  @State var card = false
  @State var live = false
  @AppStorage("meters") var meters = false
  var hole: Hole { course.holes[index] }
  var unit: String { meters ? "m" : "yd" }
  func length(_ m: Double) -> String { String(Int((m / (meters ? 1 : 0.9144)).rounded())) }
  func issue(_ now: Date) -> String? {
    if !live { return nil }
    if gps.denied { return "Allow location in Settings or use tee preview." }
    guard let f = gps.fix else { return "Waiting for your location…" }
    if abs(now.timeIntervalSince(f.timestamp)) > 15 { return "Waiting for a fresh GPS fix…" }
    if f.horizontalAccuracy < 0 || f.horizontalAccuracy > 25 {
      return "GPS accuracy is too low. Try outdoors."
    }
    if f.distance(from: hole.green.location) > 2500 {
      return "Away from this hole. Use tee preview."
    }
    return nil
  }
  #if targetEnvironment(simulator)
    @State private var picking = CommandLine.arguments.contains("-showHolePicker")
  #else
    @State private var picking = false
  #endif
  @Environment(\.dynamicTypeSize) private var type
  @Environment(\.colorScheme) private var scheme
  var dark: Bool { scheme == .dark }
  var paper: Color { dark ? Color(0x092E27) : Color(0xFAFBF6) }
  var ink: Color { dark ? .white : pine }
  var accent: Color { dark ? Color(0xBDE671) : pine }
  var muted: Color { dark ? Color(0xBDD4CA) : Color(0x47645B) }
  var wash: Color { dark ? Color(0x1D463D) : Color(0xE7EEE6) }
  var header: some View {
    HStack {
      Button {
        tracker.stop()
        gps.toggle(false)
        exit()
      } label: {
        HStack {
          Image(systemName: "chevron.left")
          Text(course.name).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(minHeight: 48).contentShape(Rectangle())
      }.accessibilityHint("Back to course search")
      Spacer()
      Menu {
        Picker("Distance unit", selection: $meters) {
          Text("Yards").tag(false)
          Text("Meters").tag(true)
        }
        Link(
          "© OpenStreetMap contributors · ODbL",
          destination: URL(string: "https://www.openstreetmap.org/copyright")!)
      } label: {
        HStack(spacing: 5) {
          Text(unit).font(.headline)
          Image(systemName: "chevron.down").font(.caption2.bold())
        }.padding(.horizontal, 13).frame(height: 44).background(
          .white.opacity(dark ? 0.14 : 0.62), in: Capsule())
      }.accessibilityLabel("Distance unit, \(meters ? "meters":"yards") and map credits")
    }.padding(.horizontal, 20).padding(.vertical, 4).foregroundStyle(ink).tint(ink).background(
      dark ? dusk : sky)
  }
  func stat(_ title: String, _ p: Point?, _ fix: CLLocation?, _ large: Bool = false) -> some View {
    let value = p.flatMap { point in fix.map { length($0.distance(from: point.location)) } } ?? "—"
    return VStack(spacing: 0) {
      Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(muted)
      Text(value).font(
        .system(size: large ? 74 : 34, weight: large ? .bold : .medium, design: .rounded)
      ).monospacedDigit()
        .lineLimit(1).minimumScaleFactor(0.36).foregroundStyle(large ? accent : ink)
    }.frame(maxWidth: .infinity).accessibilityElement(children: .ignore).accessibilityLabel(
      "\(title), " + (value == "—" ? "unavailable" : "\(value) \(meters ? "meters":"yards")"))
  }
  func mode(_ isLive: Bool) -> some View {
    Button {
      live = isLive
    } label: {
      HStack(spacing: 6) {
        Image(systemName: isLive ? "location.fill" : "flag.fill").accessibilityHidden(true)
        Text(isLive ? "Live GPS" : "Tee preview")
      }.font(.subheadline.bold()).frame(maxWidth: .infinity, minHeight: 48).padding(
        .vertical, type.isAccessibilitySize ? 6 : 0
      )
      .foregroundStyle(live == isLive ? paper : ink).background(
        live == isLive ? accent : .clear, in: Capsule()
      ).contentShape(Rectangle())
    }.accessibilityAddTraits(live == isLive ? .isSelected : [])
  }
  var controls: some View {
    HStack(spacing: 12) {
      Button {
        index = max(0, index - 1)
      } label: {
        Image(systemName: "chevron.left").frame(width: 56, height: 56).background(
          wash, in: Circle())
      }
      .disabled(index == 0).opacity(index == 0 ? 0.48 : 1).accessibilityLabel("Previous hole")
      Button {
        picking = true
      } label: {
        Image(systemName: "square.grid.3x3.fill").frame(width: 56, height: 56).background(
          wash, in: Circle())
      }.accessibilityLabel("Choose hole")
      Button {
        if index == course.holes.count - 1 { index = 0 } else { index += 1 }
      } label: {
        HStack {
          Text(index == course.holes.count - 1 ? "First hole" : "Next hole").lineLimit(1)
            .minimumScaleFactor(0.5)
          Image(systemName: index == course.holes.count - 1 ? "arrow.uturn.left" : "arrow.right")
            .accessibilityHidden(
              true)
        }.frame(maxWidth: .infinity, minHeight: 56).foregroundStyle(paper).background(
          accent, in: Capsule())
      }
    }.font(.headline).dynamicTypeSize(...DynamicTypeSize.xxxLarge).padding(.horizontal, 20).padding(
      .vertical, 12
    ).background(paper)
      .sensoryFeedback(.selection, trigger: index)
  }
  var chooser: some View {
    NavigationStack {
      ScrollView {
        LazyVGrid(
          columns: [GridItem(.adaptive(minimum: type.isAccessibilitySize ? 116 : 86), spacing: 12)],
          spacing: 12
        ) {
          ForEach(course.holes.indices, id: \.self) { i in
            let h = course.holes[i]
            Button {
              index = i
              picking = false
            } label: {
              VStack {
                Text("\(h.number)").font(.title2.bold())
                Text("Par \(h.par)").font(.subheadline)
              }.frame(maxWidth: .infinity, minHeight: 76).foregroundStyle(i == index ? paper : ink)
                .background(i == index ? accent : wash, in: RoundedRectangle(cornerRadius: 16))
            }.accessibilityLabel("Hole \(h.number), par \(h.par)").accessibilityAddTraits(
              i == index ? .isSelected : [])
          }
        }.padding()
      }.background(paper).navigationTitle("Choose hole").navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .confirmationAction) { Button("Done") { picking = false } }
        }
    }.tint(accent)
  }
  var body: some View {
    GeometryReader { geo in
      let short = geo.size.height < 700
      let art: CGFloat = max(175, min(geo.size.height * 0.39, 355))
      VStack(spacing: 0) {
        ScrollView {
          VStack(spacing: 0) {
            header.dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            TimelineView(.periodic(from: .now, by: 1)) { time in
              HoleMap(
                layout: layout, hole: hole,
                fix: live ? (issue(time.date) == nil ? gps.fix : nil) : hole.tee.location,
                live: live, meters: meters)
            }.frame(height: art).id(course.id + String(index))
            VStack(spacing: short ? 6 : 10) {
              TimelineView(.periodic(from: .now, by: 1)) { t in
                let message = issue(t.date)
                let fix = live ? (message == nil ? gps.fix : nil) : hole.tee.location
                VStack(spacing: short ? 2 : 4) {
                  if type.isAccessibilitySize {
                    VStack {
                      stat(hole.front == nil ? "Approx." : "Center", hole.green, fix, true)
                      stat("Front", hole.front, fix)
                      stat("Back", hole.back, fix)
                    }
                  } else {
                    HStack(alignment: .center, spacing: 14) {
                      stat("Front", hole.front, fix)
                      stat(hole.front == nil ? "Approx." : "Center", hole.green, fix, true).frame(
                        width: min(200, geo.size.width * 0.42))
                      stat("Back", hole.back, fix)
                    }
                  }
                  Text(
                    message
                      ?? (live
                        ? "GPS ±\(length(fix?.horizontalAccuracy ?? 0)) \(unit) • \(Int(abs(fix?.timestamp.timeIntervalSinceNow ?? 0)))s ago"
                        : "From the mapped tee to the green")
                  ).font(.subheadline).foregroundStyle(muted).multilineTextAlignment(.center)
                }
              }
              (type.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))) {
                  mode(false)
                  mode(true)
                }.padding(5).background(wash, in: RoundedRectangle(cornerRadius: 29))
              HStack(spacing: 12) {
                Button {
                  bag = true
                } label: {
                  Label("My bag", systemImage: "figure.golf").frame(
                    maxWidth: .infinity, minHeight: 46
                  ).background(wash, in: Capsule())
                }
                .disabled(tracker.running)
                Button {
                  card = true
                } label: {
                  Label("Scorecard", systemImage: "list.clipboard").frame(
                    maxWidth: .infinity, minHeight: 46
                  ).background(wash, in: Capsule())
                }
              }.font(.subheadline.bold())
              Button {
                tracking = true
              } label: {
                Label(
                  tracker.running ? tracker.status + " • Tracking" : "Shot tracking",
                  systemImage: "waveform"
                ).font(.subheadline.bold()).frame(maxWidth: .infinity, minHeight: 44)
              }.accessibilityIdentifier("shot-tracking")
              Link(
                "© OpenStreetMap contributors · ODbL",
                destination: URL(string: "https://www.openstreetmap.org/copyright")!
              ).font(.footnote).foregroundStyle(muted).frame(minHeight: 44).padding(
                .top, -10)
            }.padding(.horizontal, 18).padding(.top, short ? 4 : 10).padding(.bottom, 10)
          }.frame(maxWidth: 600)
        }.scrollBounceBehavior(.basedOnSize)
        controls.frame(maxWidth: 600)
      }.background(paper, ignoresSafeAreaEdges: .bottom)
    }.foregroundStyle(ink).buttonStyle(.plain).background((dark ? dusk : sky).ignoresSafeArea())
      .sheet(isPresented: $tracking) {
        TrackingPanel(tracker: tracker, gps: gps, hole: hole, live: live, meters: meters)
      }
      .onChange(of: index) { _, _ in tracker.changeHole(hole) }
      .onChange(of: tracker.running && live) { _, enabled in
        gps.manager.showsBackgroundLocationIndicator = enabled
        gps.manager.allowsBackgroundLocationUpdates = enabled
        gps.manager.pausesLocationUpdatesAutomatically = !enabled
      }
      .onChange(
        of: live
      ) { _, v in gps.toggle(v) }.sheet(isPresented: $picking) { chooser }.sheet(isPresented: $bag)
    { ClubBag() }.sheet(isPresented: $card) { Scorecard(course: course, index: $index) }
  }
}

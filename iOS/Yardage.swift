import CoreLocation
import SwiftUI

struct Point: Decodable {
  let lat, lon: Double
  var location: CLLocation { CLLocation(latitude: lat, longitude: lon) }
}
struct Hole: Decodable {
  let number, par: Int
  let front, green, back, tee: Point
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
  var body: some Scene { WindowGroup { Round() } }
}
extension Color {
  fileprivate init(_ rgb: Int) {
    self.init(
      red: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 255) / 255,
      blue: Double(rgb & 255) / 255)
  }
}
private let pine = Color(0x083D34)
private let sky = Color(0xD6ECF5)
private let dusk = Color(0x142F46)

// A decorative landscape, independent of the course geometry.
private struct Links: View {
  let dark: Bool
  var body: some View {
    Canvas { c, size in
      c.scaleBy(x: size.width / 400, y: size.height / 250)
      func oval(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: Int) {
        c.fill(Path(ellipseIn: CGRect(x: x, y: y, width: w, height: h)), with: .color(Color(color)))
      }
      func polygon(_ points: [CGPoint], _ color: Int) {
        var p = Path()
        p.addLines(points)
        p.closeSubpath()
        c.fill(p, with: .color(Color(color)))
      }
      func land(_ y: Double, _ a: Double, _ b: Double, _ end: Double, _ color: Int) {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: y))
        p.addCurve(
          to: CGPoint(x: 400, y: end), control1: CGPoint(x: 155, y: a),
          control2: CGPoint(x: 280, y: b))
        p.addLine(to: CGPoint(x: 400, y: 251))
        p.addLine(to: CGPoint(x: 0, y: 251))
        p.closeSubpath()
        c.fill(p, with: .color(Color(color)))
      }
      let gradient = Gradient(
        colors: dark ? [dusk, Color(0x355677), Color(0xBE928D)] : [sky, Color(0xFFF5D5)])
      c.fill(
        Path(CGRect(x: 0, y: 0, width: 400, height: 164)),
        with: .linearGradient(gradient, startPoint: .zero, endPoint: CGPoint(x: 0, y: 155)))
      oval(247, 42, 62, 62, 0xFFF6CC)
      for (x, y) in [(172.0, 77.0), (302, 41), (85, 107)] {
        for (dx, dy, w, h) in [
          (0.0, 0.0, 85.0, 5.0), (16, -4, 42, 10), (29, -9, 23, 14), (45, -3, 22, 8),
        ] { oval(x + dx, y + dy, w, h, dark ? 0x70859D : 0xFFFDF2) }
      }
      land(138, 104, 155, 87, 0x92BDB2)
      land(120, 158, 96, 125, 0x689D87)
      func tree(_ x: Double, _ y: Double, _ h: Double, _ color: Int) {
        var p = Path()
        p.addRect(CGRect(x: x - h * 0.018, y: y - h * 0.23, width: h * 0.036, height: h * 0.23))
        for i in 0..<6 {
          let z = Double(i)
          let w = h * (0.068 + z * 0.022)
          let t = y - h + z * h * 0.11
          p.move(to: .init(x: x, y: t))
          p.addLine(to: .init(x: x - w, y: t + h * 0.26))
          p.addLine(to: .init(x: x + w, y: t + h * 0.26))
          p.closeSubpath()
        }
        c.fill(p, with: .color(Color(color)), style: FillStyle(eoFill: false))
      }
      for i in 0...78 {
        let x = Double(i) * 5.3
        let y = 146 + 9 * sin(x / 54)
        let h = 31 + 9 * cos(x / 29) + 6 * sin(x * 2.7)
        tree(x, y, h, i % 3 == 1 ? 0x397A65 : 0x468774)
      }
      land(138, 165, 118, 140, 0x9FBF56)
      for (x, h) in [
        (0.0, 73.0), (16, 50), (34, 55), (57, 50), (68, 34), (368, 74), (385, 108), (402, 95),
        (342, 53), (326, 46),
      ] {
        tree(x, 158, h, 0x155744)
      }
      land(143, 195, 128, 158, 0x579547)
      land(170, 142, 195, 149, 0x84B947)
      oval(28, 167, 85, 15, 0x376F3E)
      oval(27, 170, 86, 14, 0xFFE8B1)
      oval(300, 161, 115, 18, 0x326638)
      oval(298, 164, 120, 17, 0xFFE8B1)
      land(186, 165, 198, 175, 0x408647)
      oval(47, 169, 317, 54, 0x73B44A)
      oval(62, 172, 286, 44, 0xB8D95E)
      oval(78, 176, 254, 36, 0xA6D35F)
      polygon(
        [CGPoint(x: 251, y: 196), CGPoint(x: 316, y: 203), CGPoint(x: 251, y: 193)], 0x73AD4D)
      oval(244, 192, 14, 4, 0x184735)
      c.fill(Path(CGRect(x: 249.6, y: 76, width: 2.8, height: 118)), with: .color(pine))
      for y in [108, 137, 166] {
        c.fill(Path(CGRect(x: 249.6, y: Double(y), width: 2.8, height: 14)), with: .color(.white))
      }
      var flag = Path()
      flag.move(to: CGPoint(x: 251, y: 76))
      flag.addCurve(
        to: CGPoint(x: 306, y: 88), control1: CGPoint(x: 273, y: 65),
        control2: CGPoint(x: 281, y: 91))
      flag.addCurve(
        to: CGPoint(x: 251, y: 105), control1: CGPoint(x: 282, y: 105),
        control2: CGPoint(x: 275, y: 89))
      flag.closeSubpath()
      c.fill(flag, with: .color(Color(0xEC402B)))
      land(207, 256, 198, 211, 0x2C7646)
      land(222, 237, 260, 217, 0x125E42)
    }.accessibilityHidden(true)
  }
}
struct Round: View {
  let courses = try! JSONDecoder().decode(
    [Course].self,
    from: Data(contentsOf: Bundle.main.url(forResource: "Atlanta", withExtension: "json")!))
  @StateObject var gps = GPS()
  @State var selected = 0
  @State var index = 0
  @State var live = false
  @AppStorage("meters") var meters = false
  var hole: Hole { courses[selected].holes[index] }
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
      Menu {
        Picker("Course", selection: $selected) {
          ForEach(courses.indices, id: \.self) { i in Text(courses[i].name).tag(i) }
        }
      } label: {
        HStack(spacing: 7) {
          Text(courses[selected].name).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
          Image(systemName: "chevron.down").font(.caption.bold())
        }
        .frame(minHeight: 48).contentShape(Rectangle())
      }.onChange(of: selected) { _, _ in index = 0 }.accessibilityHint("Change course")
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
  func stat(_ title: String, _ p: Point, _ fix: CLLocation?, _ large: Bool = false) -> some View {
    let value = fix.map { length($0.distance(from: p.location)) } ?? "—"
    return VStack(spacing: 0) {
      Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(muted)
      Text(value).font(
        .system(size: large ? 88 : 35, weight: large ? .bold : .medium, design: .rounded)
      ).monospacedDigit()
        .lineLimit(1).minimumScaleFactor(0.36).foregroundStyle(large ? accent : ink)
    }.frame(maxWidth: .infinity).accessibilityElement(children: .ignore).accessibilityLabel(
      "\(title), " + (fix == nil ? "unavailable" : "\(value) \(meters ? "meters":"yards")"))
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
        if index == 17 { index = 0 } else { index += 1 }
      } label: {
        HStack {
          Text(index == 17 ? "First hole" : "Next hole").lineLimit(1).minimumScaleFactor(0.5)
          Image(systemName: index == 17 ? "arrow.uturn.left" : "arrow.right").accessibilityHidden(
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
          ForEach(courses[selected].holes.indices, id: \.self) { i in
            let h = courses[selected].holes[i]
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
      let art: CGFloat = max(175, min(geo.size.height * 0.34, 310))
      VStack(spacing: 0) {
        ScrollView {
          VStack(spacing: 0) {
            header.dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            Links(dark: dark).frame(height: art).overlay(alignment: .topLeading) {
              VStack(alignment: .leading, spacing: 0) {
                Text("Hole \(index+1)").font(
                  .system(size: short ? 40 : 50, weight: .bold, design: .serif))
                Text("Par \(hole.par)").font(.headline)
              }.dynamicTypeSize(...DynamicTypeSize.xxxLarge).foregroundStyle(ink).padding(
                .leading, 20
              ).padding(.top, short ? 2 : 10)
            }
            VStack(spacing: short ? 12 : 22) {
              TimelineView(.periodic(from: .now, by: 1)) { t in
                let message = issue(t.date)
                let fix = live ? (message == nil ? gps.fix : nil) : hole.tee.location
                VStack(spacing: short ? 9 : 18) {
                  if type.isAccessibilitySize {
                    VStack {
                      stat("Center", hole.green, fix, true)
                      stat("Front", hole.front, fix)
                      stat("Back", hole.back, fix)
                    }
                  } else {
                    HStack(alignment: .center, spacing: 14) {
                      stat("Front", hole.front, fix)
                      stat("Center", hole.green, fix, true).frame(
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
              Link(
                "© OpenStreetMap contributors · ODbL",
                destination: URL(string: "https://www.openstreetmap.org/copyright")!
              ).font(.footnote).foregroundStyle(muted).frame(minHeight: 44).padding(
                .top, short ? -8 : -12)
            }.padding(.horizontal, 18).padding(.top, short ? 20 : 36).padding(.bottom, 10)
          }.frame(maxWidth: 600)
        }.scrollBounceBehavior(.basedOnSize)
        controls.frame(maxWidth: 600)
      }.background(paper, ignoresSafeAreaEdges: .bottom)
    }.foregroundStyle(ink).buttonStyle(.plain).background((dark ? dusk : sky).ignoresSafeArea())
      .onChange(
        of: live
      ) { _, v in gps.toggle(v) }.sheet(isPresented: $picking) { chooser }
  }
}

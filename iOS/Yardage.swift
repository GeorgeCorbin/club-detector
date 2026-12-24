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
struct Round: View {
  let courses = try! JSONDecoder().decode(
    [Course].self,
    from: Data(contentsOf: Bundle.main.url(forResource: "Atlanta", withExtension: "json")!))
  @StateObject var gps = GPS()
  @State var selected = 0
  @State var index = 0
  @State var live = false
  @AppStorage("meters") var meters = false
  let ink = Color(red: 0.03, green: 0.18, blue: 0.155)
  let lime = Color(red: 0.80, green: 0.98, blue: 0.48)
  var hole: Hole { courses[selected].holes[index] }
  var unit: String { meters ? "m" : "yd" }
  func length(_ m: Double) -> String { String(Int((m / (meters ? 1 : 0.9144)).rounded())) }
  func reading(_ title: String, _ point: Point, _ fix: CLLocation?, _ big: Bool = false)
    -> some View
  {
    VStack(spacing: 2) {
      Text(title).font(.caption.bold()).tracking(2)
      Text(fix.map { length($0.distance(from: point.location)) } ?? "—")
        .font(.system(size: big ? 96 : 40, weight: .semibold, design: .rounded)).monospacedDigit()
        .minimumScaleFactor(0.5).lineLimit(1)
    }.frame(maxWidth: .infinity).foregroundStyle(big ? lime : .white)
  }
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
  var body: some View {
    ZStack {
      Color(red: 0.95, green: 0.96, blue: 0.92).ignoresSafeArea()
      ScrollView {
        VStack(alignment: .leading, spacing: 18) {
          HStack {
            Label("ATLANTA   /   GA", systemImage: "flag.fill").font(.caption.bold()).tracking(1)
            Spacer()
            Button(meters ? "Meters" : "Yards") { meters.toggle() }.font(.subheadline.bold())
              .buttonStyle(.bordered)
          }
          Menu {
            ForEach(courses.indices, id: \.self) { i in
              Button(courses[i].name) {
                selected = i
                index = 0
              }
            }
          } label: {
            HStack {
              Text(courses[selected].name).font(.title.bold()).minimumScaleFactor(0.7).lineLimit(1)
              Image(systemName: "chevron.down").font(.headline)
            }
          }
          Picker("Origin", selection: $live) {
            Text("Tee preview").tag(false)
            Text("Live GPS").tag(true)
          }.pickerStyle(.segmented).onChange(of: live) { _, v in gps.toggle(v) }
          TimelineView(.periodic(from: .now, by: 1)) { time in
            let warning = issue(time.date)
            let fix = live ? (warning == nil ? gps.fix : nil) : hole.tee.location
            VStack(spacing: 16) {
              HStack {
                Text("Hole \(index+1)").font(.title2.bold())
                Spacer()
                Text("PAR \(hole.par)   •   \(unit.uppercased())").font(.caption.bold()).tracking(1)
              }.foregroundStyle(.white)
              Divider().overlay(.white.opacity(0.4))
              reading("CENTER", hole.green, fix, true)
              HStack {
                reading("FRONT", hole.front, fix)
                reading("BACK", hole.back, fix)
              }
              Divider().overlay(.white.opacity(0.4))
              Text(
                warning
                  ?? (live
                    ? "GPS   ±\(length(fix?.horizontalAccuracy ?? 0)) \(unit)   •   \(Int(abs(fix?.timestamp.timeIntervalSinceNow ?? 0)))s ago"
                    : "Preview from mapped tee")
              ).font(.subheadline.weight(.medium)).foregroundStyle(lime).multilineTextAlignment(
                .center)
            }.padding(22).background(ink, in: RoundedRectangle(cornerRadius: 28))
          }
          HStack {
            Button {
              index = max(0, index - 1)
            } label: {
              Image(systemName: "chevron.left").frame(width: 42, height: 42)
            }.disabled(index == 0)
            Spacer()
            Menu {
              ForEach(0..<18, id: \.self) { n in Button("Hole \(n+1)") { index = n } }
            } label: {
              Text("\(index+1)  /  18").monospacedDigit().bold().padding()
            }
            Spacer()
            Button {
              index = min(17, index + 1)
            } label: {
              Image(systemName: "chevron.right").frame(width: 42, height: 42)
            }.disabled(index == 17)
          }.buttonStyle(.bordered)
          Text("Fixed green targets • Pin position unknown").font(.footnote)
          Link(
            "© OpenStreetMap contributors · ODbL",
            destination: URL(string: "https://www.openstreetmap.org/copyright")!
          ).font(.caption).underline()
        }.padding(22).foregroundStyle(ink).tint(ink)
      }
    }
  }
}

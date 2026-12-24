import CoreLocation
import SwiftUI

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
private func key(_ s: String) -> String {
  s.folding(
    options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: .current
  ).filter { $0.isLetter || $0.isNumber }
}
struct Entry: Identifiable {
  let id: String, name: String, lat: Double, lon: Double, holes: Int, start: Int, bytes: Int,
    search: String
  let local: Course?
  var detailed: Bool { local != nil }
  func read() -> Course? {
    if let local { return local }
    guard bytes > 0, let url = Bundle.main.url(forResource: "Courses", withExtension: "pack"),
      let f = try? FileHandle(forReadingFrom: url)
    else { return nil }
    defer { try? f.close() }
    do {
      try f.seek(toOffset: UInt64(start))
      let data = try f.read(upToCount: bytes) ?? Data()
      let c = try JSONDecoder().decode(Course.self, from: data)
      return c.holes.count == holes && c.id == id ? c : nil
    } catch { return nil }
  }
  static func directory() -> [Entry] {
    guard let url = Bundle.main.url(forResource: "Courses", withExtension: "tsv"),
      let text = try? String(contentsOf: url, encoding: .utf8)
    else { return [] }
    return text.split(separator: "\n").compactMap { line -> Entry? in
      let a = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
      guard a.count >= 7, let lat = Double(a[2]), let lon = Double(a[3]), let n = Int(a[4]),
        let start = Int(a[5]), let bytes = Int(a[6])
      else { return nil }
      let atlanta = (33.5...34.2).contains(lat) && (-84.8 ... -84.0).contains(lon)
      return Entry(
        id: a[0], name: a[1], lat: lat, lon: lon, holes: n, start: start, bytes: bytes,
        search: key(a[1] + " " + a.dropFirst(7).joined(separator: " "))
          + (atlanta ? "atlanta" : ""), local: nil)
    }.sorted { ($0.holes == 0 ? 1 : 0, $0.name) < ($1.holes == 0 ? 1 : 0, $1.name) }
  }
}
struct Home: View {
  static let featured: [Entry] = {
    let a = try! JSONDecoder().decode(
      [Course].self,
      from: Data(contentsOf: Bundle.main.url(forResource: "Atlanta", withExtension: "json")!))
    return a.map { c in
      Entry(
        id: c.id, name: c.name, lat: c.holes[0].tee.lat, lon: c.holes[0].tee.lon, holes: 18,
        start: 0, bytes: 0, search: key(c.name + " Golf Course Atlanta"), local: c)
    }
  }()
  @State private var directory = [Entry]()
  @State private var query = ""
  @State private var browsing = false
  @State private var active: Course?
  @State private var bag = false
  @State private var problem = false
  @State private var limit = 35
  @AppStorage("recentCourse") var recentID = ""
  @FocusState var focused: Bool
  @Environment(\.colorScheme) var scheme
  var dark: Bool { scheme == .dark }
  var ink: Color { dark ? .white : pine }
  var paper: Color { dark ? Color(0x092E27) : Color(0xFAFBF6) }
  var recent: Entry? {
    recentID.isEmpty ? nil : (Self.featured + directory).first { $0.id == recentID }
  }
  var matches: [Entry] {
    let terms = query.split(whereSeparator: { $0.isWhitespace }).map { key(String($0)) }.filter {
      !$0.isEmpty
    }
    return Array(
      (Self.featured + directory).lazy.filter { e in terms.allSatisfy { e.search.contains($0) } }
        .prefix(limit + 1))
  }
  func open(_ item: Entry) {
    guard let c = item.read() else {
      problem = true
      return
    }
    focused = false
    recentID = item.id
    active = c
  }
  func row(_ item: Entry) -> some View {
    let location =
      (item.search.hasSuffix("atlanta") ? "Atlanta area   ·   " : "")
      + String(format: "%.3f, %.3f", item.lat, item.lon)
    return Button {
      open(item)
    } label: {
      HStack(spacing: 14) {
        Image(systemName: item.detailed ? "map.fill" : item.holes == 0 ? "mappin" : "flag.fill")
          .font(.headline).frame(width: 44, height: 44).background(ink.opacity(0.08), in: Circle())
        VStack(alignment: .leading, spacing: 4) {
          Text(item.name).font(.headline).multilineTextAlignment(.leading)
          Text(
            item.detailed
              ? "Atlanta, GA   ·   18 holes   ·   Hole map"
              : item.holes == 0
                ? "Listing only   ·   No hole data" : "\(item.holes) holes   ·   Yardages only"
          ).font(.subheadline).foregroundStyle(dark ? Color(0xC0D6CA) : Color(0x435F57))
          if !item.detailed {
            Text(location).font(.caption.monospacedDigit()).foregroundStyle(
              dark ? Color(0xC0D6CA) : Color(0x435F57))
          }
        }
        Spacer()
        if item.holes > 0 { Image(systemName: "chevron.right").font(.subheadline.bold()) }
      }.padding(.vertical, 13).contentShape(Rectangle())
    }.accessibilityIdentifier(item.id).disabled(item.holes == 0).buttonStyle(.plain)
  }
  var body: some View {
    if let course = active {
      Round(
        course: course,
        exit: {
          active = nil
          query = ""
          browsing = false
        }
      ).id(course.id)
    } else {
      VStack(spacing: 0) {
        if !browsing && query.isEmpty {
          Links(dark: dark).frame(height: 175).overlay(alignment: .topLeading) {
            Text("Yardage").font(.system(size: 39, weight: .bold, design: .serif)).padding(
              .horizontal, 20
            ).padding(.top, 8)
          }.overlay(alignment: .topTrailing) {
            Button {
              bag = true
            } label: {
              Label("My bag", systemImage: "figure.golf").font(.subheadline.bold()).padding(
                .horizontal, 14
              ).frame(minHeight: 44).background(paper.opacity(0.94), in: Capsule())
            }.padding(.trailing, 18).padding(.top, 8)
          }
        }
        HStack(spacing: 10) {
          Image(systemName: "magnifyingglass")
          TextField("Search courses by name", text: $query).focused($focused)
            .autocorrectionDisabled().submitLabel(.search).onSubmit { focused = false }
          if !query.isEmpty {
            Button {
              query = ""
            } label: {
              Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44)
            }.accessibilityLabel("Clear search")
          }
        }.padding(.leading, 16).frame(minHeight: 52).background(
          ink.opacity(0.08), in: RoundedRectangle(cornerRadius: 16)
        ).padding(.horizontal, 18).padding(.vertical, 14)
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 0) {
            if query.isEmpty && !browsing {
              if let recent {
                Button {
                  open(recent)
                } label: {
                  HStack {
                    VStack(alignment: .leading, spacing: 4) {
                      Text(
                        "Resume • Hole \(UserDefaults.standard.integer(forKey:"last."+recent.id)+(recent.name.hasSuffix("· IN") ? 10:1))"
                      ).font(.subheadline)
                      Text(recent.name).font(.headline).multilineTextAlignment(.leading)
                    }
                    Spacer()
                    Image(systemName: "arrow.right.circle.fill").font(.title)
                  }
                  .padding(18).background(ink, in: RoundedRectangle(cornerRadius: 18))
                  .foregroundStyle(paper)
                }.padding(.bottom, 18)
              }
              Text("Atlanta courses").font(.title2.bold())
              ForEach(Self.featured) { item in
                row(item)
                Divider()
              }
              Button {
                browsing = true
              } label: {
                Label("Browse all courses", systemImage: "globe.americas").font(.headline).frame(
                  maxWidth: .infinity, minHeight: 52)
              }.padding(.top, 8)
            } else {
              HStack {
                Text(query.isEmpty ? "All courses" : "Search results").font(.headline)
                Spacer()
                Button("Done") {
                  focused = false
                  query = ""
                  browsing = false
                }.frame(minHeight: 44)
              }
              let results = matches
              if directory.isEmpty {
                ProgressView("Opening offline directory…")
              } else if results.isEmpty {
                ContentUnavailableView.search(text: query)
              }
              ForEach(results.prefix(limit)) { item in
                row(item)
                Divider()
              }
              if results.count > limit {
                Button("Show more") { limit += 35 }.frame(maxWidth: .infinity, minHeight: 52)
              }
            }
            Link(
              "© OpenStreetMap contributors · ODbL",
              destination: URL(string: "https://www.openstreetmap.org/copyright")!
            ).font(.footnote).frame(maxWidth: .infinity, minHeight: 48)
          }.padding(.horizontal, 20)
        }.scrollDismissesKeyboard(.interactively)
      }.foregroundStyle(ink).tint(ink).background(paper, ignoresSafeAreaEdges: .bottom).background(
        (dark ? dusk : sky).ignoresSafeArea(edges: .top)
      )
      .onChange(of: focused) { _, f in if f { browsing = true } }.onChange(of: query) { _, _ in
        limit = 35
      }
      .task {
        if directory.isEmpty {
          directory = await Task.detached(priority: .userInitiated) { Entry.directory() }.value
        }
      }
      .alert("Course data unavailable", isPresented: $problem) { Button("OK", role: .cancel) {} }
      .sheet(isPresented: $bag) { ClubBag() }
    }
  }
}

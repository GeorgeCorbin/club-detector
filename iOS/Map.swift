import CoreLocation
import SwiftUI

struct Layer: Decodable {
  let kind: String
  let points: [[Double]]
  let cutouts: [[[Double]]]?
}
struct Layout: Decodable {
  let lines: [String: [[Double]]]
  let layers: [Layer]
  static let all = try! JSONDecoder().decode(
    [String: Layout].self,
    from: Data(contentsOf: Bundle.main.url(forResource: "Geometry", withExtension: "json")!))
}

// Local tangent plane, rotated to put the green above the tee.
struct Projection {
  let lat, lon, k, s, c, scale: Double
  let center: CGPoint
  init(_ hole: Hole, _ size: CGSize, _ zoom: Double, _ offset: CGSize) {
    let a = hole.tee
    let b = hole.green
    lat = (a.lat + b.lat) / 2
    lon = (a.lon + b.lon) / 2
    k = 111320 * cos(lat * .pi / 180)
    let x = (b.lon - a.lon) * k
    let y = (b.lat - a.lat) * 110920
    let distance = hypot(x, y)
    let angle = atan2(y, x) + (size.width > size.height ? -0.32 : -.pi / 2)
    c = cos(angle)
    s = sin(angle)
    scale =
      zoom
      * min(
        (size.width - 112) / max(1, abs(distance * cos(atan2(y, x) - angle))),
        (size.height - 138) / max(1, abs(distance * sin(atan2(y, x) - angle))))
    center = CGPoint(x: size.width / 2 + offset.width, y: size.height / 2 + offset.height)
  }
  func screen(_ p: [Double]) -> CGPoint {
    let x = (p[1] - lon) * k
    let y = (p[0] - lat) * 110920
    return CGPoint(x: center.x + (x * c + y * s) * scale, y: center.y + (x * s - y * c) * scale)
  }
  func screen(_ p: CLLocation) -> CGPoint {
    screen([p.coordinate.latitude, p.coordinate.longitude])
  }
  func location(_ p: CGPoint) -> CLLocation {
    let x = (p.x - center.x) / scale
    let y = (p.y - center.y) / scale
    return CLLocation(
      latitude: lat + (x * s - y * c) / 110920, longitude: lon + (x * c + y * s) / k)
  }
}
struct HoleMap: View {
  let layout: Layout, hole: Hole, fix: CLLocation?, live: Bool, meters: Bool
  @State private var target: CLLocation?
  @State private var full = false
  @State private var pin: CLLocation?
  func map(_ expanded: Bool) -> some View {
    AimMap(
      layout: layout, hole: hole, fix: fix, live: live, meters: meters, expanded: expanded,
      full: $full, target: $target, pin: $pin)
  }
  var body: some View {
    map(false).fullScreenCover(isPresented: $full) {
      VStack(spacing: 0) {
        map(true)
        Text("Drag to aim • Two fingers to pan or zoom").font(.footnote).padding(8)
        Text(
          layout.layers.isEmpty
            ? "Yardages only • No hazard map" : "Mapped hazards may be incomplete"
        ).font(.caption)
        Link(
          "© OpenStreetMap contributors · ODbL",
          destination: URL(string: "https://www.openstreetmap.org/copyright")!
        ).font(.caption).padding(8)
      }
    }
  }
}

private struct AimMap: View {
  let layout: Layout, hole: Hole, fix: CLLocation?, live: Bool, meters: Bool, expanded: Bool
  @Binding var full: Bool
  @Binding var target: CLLocation?
  @Binding var pin: CLLocation?
  @State var settingPin = false
  var destination: CLLocation { pin ?? hole.green.location }
  var origin: CLLocation { fix ?? hole.tee.location }
  var from: String { !live ? "From tee" : fix == nil ? "Tee • No GPS" : "From you" }
  @State var zoom = 1.0
  @State var offset = CGSize.zero

  @Environment(\.dismiss) var dismiss
  let colors: [String: Color] = [
    "wood": Color(0x18593F), "fairway": Color(0x7EBF61), "green": Color(0xC4E875),
    "tee": Color(0xA2D565), "bunker": Color(0xFFE5A3), "water": Color(0x50B9EC),
    "stream": Color(0x50B9EC), "cartpath": Color(0xABC1A1),
  ]
  func units(_ d: Double) -> String {
    "\(Int((d/(meters ? 1:0.9144)).rounded())) \(meters ? "m":"yd")"
  }
  func surface(_ proj: Projection) -> some View {
    Canvas { ctx, size in
      let rect = CGRect(origin: .zero, size: size)
      ctx.fill(Path(rect), with: .color(Color(0x347B4F)))
      func path(_ points: [[Double]]) -> Path {
        var p = Path()
        p.addLines(points.map { proj.screen($0) })
        return p
      }
      for l in layout.layers {
        var p = path(l.points)
        guard p.boundingRect.intersects(rect.insetBy(dx: -4, dy: -4)) else { continue }
        let color = colors[l.kind] ?? .clear
        if l.kind == "stream" || l.kind == "cartpath" {
          ctx.stroke(p, with: .color(color), lineWidth: l.kind == "stream" ? 3 : 1.3)
        } else {
          for ring in l.cutouts ?? [] { p.addPath(path(ring)) }
          ctx.fill(p, with: .color(color), style: FillStyle(eoFill: true))
          ctx.stroke(p, with: .color(.black.opacity(0.22)), lineWidth: 1)
        }
      }
      let tee = proj.screen(hole.tee.location)
      let green = proj.screen(destination)
      if layout.layers.isEmpty {
        var grid = Path()
        let step = max(28, 50 * proj.scale)
        for x in stride(from: 0.0, to: Double(size.width), by: step) {
          grid.move(to: CGPoint(x: x, y: 0))
          grid.addLine(to: CGPoint(x: x, y: size.height))
        }
        for y in stride(from: 0.0, to: Double(size.height), by: step) {
          grid.move(to: CGPoint(x: 0, y: y))
          grid.addLine(to: CGPoint(x: size.width, y: y))
        }
        ctx.stroke(grid, with: .color(.white.opacity(0.14)), lineWidth: 1)
      }
      if target == nil && pin == nil {
        let route = path(
          layout.lines[String(hole.number)] ?? [
            [hole.tee.lat, hole.tee.lon], [hole.green.lat, hole.green.lon],
          ])
        ctx.stroke(route, with: .color(.black.opacity(0.32)), lineWidth: 2.5)
        ctx.stroke(route, with: .color(.white), style: StrokeStyle(lineWidth: 1.6, dash: [5, 4]))
      }
      func dot(_ p: CGPoint, _ r: CGFloat, _ color: Color) {
        let circle = Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
        ctx.fill(circle, with: .color(color))
        ctx.stroke(circle, with: .color(.white), lineWidth: 2)
      }
      dot(tee, 5, Color(0x17342A))
      ctx.draw(
        Text("Tee").font(.caption.bold()).foregroundColor(.white),
        at: CGPoint(x: tee.x, y: tee.y + 16))
      dot(green, 4, .red)
      ctx.draw(
        Text(Image(systemName: "flag.fill")).font(.headline).foregroundColor(.red),
        at: CGPoint(x: green.x + 6, y: green.y - 11))
      if let target {
        let point = proj.screen(target)
        func segment(_ a: CGPoint, _ b: CGPoint, _ color: Color) {
          var line = Path()
          line.move(to: a)
          line.addLine(to: b)
          ctx.stroke(line, with: .color(.black.opacity(0.65)), lineWidth: 4)
          ctx.stroke(line, with: .color(color), lineWidth: 2.5)
          if expanded && hypot(b.x - a.x, b.y - a.y) > 100 {
            let mid = CGPoint(
              x: min(size.width - 42, max(42, (a.x + b.x) / 2 + 32)),
              y: min(size.height - 120, max(70, (a.y + b.y) / 2)))
            let d = proj.location(a).distance(from: proj.location(b))
            ctx.fill(
              Path(
                roundedRect: CGRect(x: mid.x - 38, y: mid.y - 15, width: 76, height: 30),
                cornerRadius: 15), with: .color(.black.opacity(0.82)))
            ctx.draw(Text(units(d)).font(.subheadline.bold()).foregroundColor(color), at: mid)
          }
        }
        segment(proj.screen(origin), point, .yellow)
        segment(point, green, .white)
        ctx.stroke(
          Path(ellipseIn: CGRect(x: point.x - 18, y: point.y - 18, width: 36, height: 36)),
          with: .color(.white), lineWidth: 2)
        dot(point, 5, .orange)
      }
      if live, let fix {
        let user = proj.screen(fix)
        let r = max(9, fix.horizontalAccuracy * proj.scale)
        ctx.fill(
          Path(ellipseIn: CGRect(x: user.x - r, y: user.y - r, width: 2 * r, height: 2 * r)),
          with: .color(.blue.opacity(0.22)))
        dot(user, 8, .blue)
      }
    }.allowsHitTesting(false)
  }
  var body: some View {
    GeometryReader { geo in
      let size = geo.size
      let proj = Projection(hole, size, zoom, offset)
      ZStack {
        surface(proj)
        MapTouch(
          expanded: expanded,
          aim: { p in
            let position = proj.location(p)
            if settingPin { pin = position } else { target = position }
          },
          pan: { delta in
            offset.width += delta.width
            offset.height += delta.height
          },
          magnify: { factor, focus in
            let next = max(0.35, min(8, zoom * factor))
            let ratio = next / zoom
            offset.width = offset.width * ratio + (focus.x - size.width / 2) * (1 - ratio)
            offset.height = offset.height * ratio + (focus.y - size.height / 2) * (1 - ratio)
            zoom = next
          }
        ).accessibilityIdentifier("surface").accessibilityLabel("Map. Tap or drag to measure.")
        VStack {
          HStack {
            Text(
              "Hole \(hole.number) · Par \(hole.par)"
                + (layout.layers.isEmpty ? " · Yardages only" : "")
            ).font(.headline).padding(
              .horizontal, 14
            ).padding(.vertical, 9).background(.black.opacity(0.56), in: Capsule())
            Spacer()
            Button {
              full = !expanded
            } label: {
              Image(systemName: expanded ? "xmark" : "arrow.up.left.and.arrow.down.right").frame(
                width: 44, height: 44
              ).background(.black.opacity(0.55), in: Circle())
            }.accessibilityLabel(expanded ? "Close map" : "Expand map")
          }
          Spacer()
          if expanded {
            if settingPin {
              Text("Drag the flag to the cup, then tap Done").font(.caption.bold()).padding(8)
                .background(.black.opacity(0.78), in: Capsule())
            }
            HStack(spacing: 5) {
              Button(settingPin ? "Done" : "Set pin") { settingPin.toggle() }
              if pin != nil {
                Button("Reset pin") {
                  pin = nil
                  settingPin = false
                }
              }
              Button("Fit hole") {
                offset = .zero
                zoom = 1
                settingPin = false
              }
              Spacer()
              if let fix, live, pin == nil {
                Button("Find me") {
                  let p = Projection(hole, size, zoom, .zero).screen(fix)
                  offset = CGSize(width: size.width / 2 - p.x, height: size.height / 2 - p.y)
                }
              }
            }.font(.subheadline.bold()).buttonStyle(.borderedProminent).tint(.black.opacity(0.65))
          }
          if let target {
            HStack(spacing: 10) {
              leg(from, origin.distance(from: target), .yellow)
              Divider().frame(height: 32).overlay(.white.opacity(0.5))
              leg(
                pin != nil ? "To pin" : hole.front == nil ? "To green ≈" : "To center",
                target.distance(from: destination), .white)
              Button {
                self.target = nil
              } label: {
                Image(systemName: "xmark.circle.fill").font(.title2).frame(width: 44, height: 44)
              }.accessibilityLabel("Clear target")
            }.padding(.leading, 8).padding(.vertical, 4).background(
              .black.opacity(0.83), in: RoundedRectangle(cornerRadius: 18))
          } else {
            HStack {
              Text(
                pin == nil
                  ? "Tap or drag to measure" : units(origin.distance(from: destination)) + " to pin"
              ).font(.caption.bold()).padding(8).background(
                .black.opacity(0.55), in: Capsule())
              Spacer()
              if live, let fix, !CGRect(origin: .zero, size: size).contains(proj.screen(fix)) {
                Text("GPS off map").font(.caption.bold()).padding(6).background(
                  .black.opacity(0.65), in: Capsule())
              }
            }
          }
        }.foregroundStyle(.white).padding(10)
      }.clipped()
    }.background(Color(0x347B4F))
  }
  func leg(_ label: String, _ value: Double, _ color: Color) -> some View {
    VStack(spacing: 1) {
      Text(label).font(.caption.weight(.medium))
      Text(units(value)).font(.headline.monospacedDigit()).foregroundStyle(color)
    }.lineLimit(1).minimumScaleFactor(0.65).frame(maxWidth: .infinity).allowsHitTesting(false)
      .accessibilityElement(children: .combine).accessibilityIdentifier(label)
  }
}

// Own one finger inside the map, leaving two fingers for camera movement.
private struct MapTouch: UIViewRepresentable {
  let expanded: Bool
  let aim: (CGPoint) -> Void
  let pan: (CGSize) -> Void
  let magnify: (CGFloat, CGPoint) -> Void
  func makeCoordinator() -> Handler { Handler(self) }
  func makeUIView(context: Context) -> UIView {
    let v = UIView()
    let h = context.coordinator
    let tap = UITapGestureRecognizer(target: h, action: #selector(Handler.aimAt))
    let move = UIPanGestureRecognizer(target: h, action: #selector(Handler.aimAt))
    move.maximumNumberOfTouches = 1
    move.delegate = h
    v.addGestureRecognizer(tap)
    v.addGestureRecognizer(move)
    if expanded {
      let pan = UIPanGestureRecognizer(target: h, action: #selector(Handler.shift))
      pan.minimumNumberOfTouches = 2
      pan.delegate = h
      v.addGestureRecognizer(pan)
      let scale = UIPinchGestureRecognizer(target: h, action: #selector(Handler.scale))
      scale.delegate = h
      v.addGestureRecognizer(scale)
    }
    return v
  }
  func updateUIView(_ v: UIView, context: Context) { context.coordinator.map = self }
  final class Handler: NSObject, UIGestureRecognizerDelegate {
    var map: MapTouch
    init(_ map: MapTouch) { self.map = map }
    @objc func aimAt(_ g: UIGestureRecognizer) {
      guard let v = g.view, g.state != .cancelled, g.state != .failed else { return }
      let p = g.location(in: v)
      map.aim(CGPoint(x: min(v.bounds.width, max(0, p.x)), y: min(v.bounds.height, max(0, p.y))))
    }
    @objc func shift(_ g: UIPanGestureRecognizer) {
      let p = g.translation(in: g.view)
      map.pan(CGSize(width: p.x, height: p.y))
      g.setTranslation(.zero, in: g.view)
    }
    @objc func scale(_ g: UIPinchGestureRecognizer) {
      map.magnify(g.scale, g.location(in: g.view))
      g.scale = 1
    }
    func gestureRecognizer(
      _ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer
    ) -> Bool { other.view is UIScrollView }
    func gestureRecognizer(
      _ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
      g.view === other.view && (g is UIPinchGestureRecognizer || other is UIPinchGestureRecognizer)
    }
  }
}

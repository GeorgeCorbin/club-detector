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
  var expanded = false
  @State var full = false
  @State var target: CLLocation?
  @State var zoom = 1.0
  @State var offset = CGSize.zero
  @GestureState var drag = CGSize.zero
  @GestureState var pinch = 1.0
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
      let green = proj.screen(hole.green.location)
      let route = path(layout.lines[String(hole.number)] ?? [])
      ctx.stroke(route, with: .color(.black.opacity(0.32)), lineWidth: 2.5)
      ctx.stroke(route, with: .color(.white), style: StrokeStyle(lineWidth: 1.6, dash: [5, 4]))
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
        var line = Path()
        if let fix {
          line.move(to: proj.screen(fix))
          line.addLine(to: point)
        } else {
          line.move(to: point)
        }
        line.addLine(to: green)
        ctx.stroke(line, with: .color(.black.opacity(0.65)), lineWidth: 3)
        ctx.stroke(line, with: .color(.yellow), lineWidth: 1.6)
        dot(point, 6, .orange)
      }
      if live, let fix {
        let user = proj.screen(fix)
        let r = max(9, fix.horizontalAccuracy * proj.scale)
        ctx.fill(
          Path(ellipseIn: CGRect(x: user.x - r, y: user.y - r, width: 2 * r, height: 2 * r)),
          with: .color(.blue.opacity(0.22)))
        dot(user, 8, .blue)
      }
    }.contentShape(Rectangle()).onTapGesture { p in target = proj.location(p) }
  }
  var body: some View {
    GeometryReader { geo in
      let size = geo.size
      let delta = CGSize(width: offset.width + drag.width, height: offset.height + drag.height)
      let proj = Projection(hole, size, max(0.3, min(zoom * pinch, 8)), delta)
      ZStack {
        if expanded {
          surface(proj).gesture(
            DragGesture(minimumDistance: 8).updating($drag) { v, s, _ in s = v.translation }.onEnded
            { v in
              offset.width += v.translation.width
              offset.height += v.translation.height
            }
          )
          .simultaneousGesture(
            MagnifyGesture().updating($pinch) { v, s, _ in s = v.magnification }.onEnded { v in
              let next = max(0.3, min(zoom * v.magnification, 8))
              offset = CGSize(
                width: offset.width * next / zoom, height: offset.height * next / zoom)
              zoom = next
            })
        } else {
          surface(proj)
        }
        VStack {
          HStack {
            Text("Hole \(hole.number)   ·   Par \(hole.par)").font(.headline).padding(
              .horizontal, 14
            ).padding(.vertical, 9).background(.black.opacity(0.56), in: Capsule())
            Spacer()
            Button {
              if expanded { dismiss() } else { full = true }
            } label: {
              Image(systemName: expanded ? "xmark" : "arrow.up.left.and.arrow.down.right").frame(
                width: 44, height: 44
              ).background(.black.opacity(0.55), in: Circle())
            }.accessibilityLabel(expanded ? "Close map" : "Expand map")
          }
          Spacer()
          if expanded {
            HStack {
              Button("Fit hole") {
                offset = .zero
                zoom = 1
                target = nil
              }
              Spacer()
              if let fix, live {
                Button("Find me") {
                  let p = Projection(hole, size, zoom, .zero).screen(fix)
                  offset = CGSize(width: size.width / 2 - p.x, height: size.height / 2 - p.y)
                }
              }
            }.buttonStyle(.borderedProminent).tint(.black.opacity(0.65))
          }
          if let target {
            Button {
              self.target = nil
            } label: {
              HStack {
                Text(
                  (fix.map { units($0.distance(from: target)) + " to target   •   " } ?? "")
                    + units(target.distance(from: hole.green.location)) + " left")
                Image(systemName: "xmark.circle.fill")
              }.font(.subheadline.bold()).padding(12).background(
                .black.opacity(0.78), in: Capsule())
            }.accessibilityHint("Clear target")
          } else {
            HStack {
              Text("Tap to measure").font(.caption.bold()).padding(8).background(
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
    }.background(Color(0x347B4F)).fullScreenCover(isPresented: $full) {
      VStack(spacing: 0) {
        HoleMap(
          layout: layout, hole: hole, fix: fix, live: live, meters: meters, expanded: true,
          target: target)
        Text("Pinch to zoom • Drag to pan • Tap to measure").font(.footnote).padding(8)
        Text("Mapped hazards may be incomplete").font(.caption)
        Link(
          "© OpenStreetMap contributors · ODbL",
          destination: URL(string: "https://www.openstreetmap.org/copyright")!
        ).font(.caption).padding(8)
      }
    }
  }
}

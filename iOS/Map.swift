import CoreLocation
import SwiftUI

// Local tangent plane rotated to put the green above the tee.
struct Projection {
  let lat, lon, k, s, c, scale: Double
  let center: CGPoint

  init(_ hole: Hole, _ size: CGSize, _ zoom: Double, _ offset: CGSize, bottomInset: CGFloat = 0) {
    let a = hole.tee
    let b = hole.green
    lat = (a.lat + b.lat) / 2
    lon = (a.lon + b.lon) / 2
    k = 111320 * cos(lat * .pi / 180)
    let x = (b.lon - a.lon) * k
    let y = (b.lat - a.lat) * 110920
    let distance = hypot(x, y)
    let angle = atan2(y, x) + (size.width > size.height * 1.35 ? -0.32 : -.pi / 2)
    c = cos(angle)
    s = sin(angle)
    let usableHeight = max(24, size.height - 96 - bottomInset)
    scale =
      zoom
      * min(
        max(24, size.width - 88) / max(1, abs(distance * cos(atan2(y, x) - angle))),
        usableHeight / max(1, abs(distance * sin(atan2(y, x) - angle)))
      )
    center = CGPoint(
      x: size.width / 2 + offset.width,
      y: (size.height - bottomInset * 0.6) / 2 + offset.height
    )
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
      latitude: lat + (x * s - y * c) / 110920,
      longitude: lon + (x * c + y * s) / k
    )
  }
}

struct HoleMapPreview: View {
  let layout: Layout
  let hole: Hole
  let highlight: CLLocation?

  var body: some View {
    GeometryReader { geo in
      let proj = Projection(hole, geo.size, 1.0, .zero)
      Canvas { ctx, size in
        drawHoleSurface(
          ctx: &ctx,
          size: size,
          proj: proj,
          layout: layout,
          hole: hole,
          destination: hole.green.location,
          golferFix: highlight,
          showGolferDot: highlight != nil,
          shots: [],
          target: nil,
          formatDistance: { _ in "" }
        )
      }
    }
    .background(Theme.mapRough)
    .clipShape(RoundedRectangle(cornerRadius: 12))
    .overlay(
      RoundedRectangle(cornerRadius: 12)
        .strokeBorder(Theme.line, lineWidth: 1)
    )
    .allowsHitTesting(false)
  }
}

struct HoleMap: View {
  let layout: Layout
  let hole: Hole
  let golferFix: CLLocation?
  let usingLiveGPS: Bool
  let meters: Bool
  let shots: [LoggedShot]
  var clubs: [StrategyClub] = []
  var storedPin: [Double]? = nil
  var pinChanged: (([Double]?) -> Void)? = nil
  let onSelectShot: (LoggedShot) -> Void

  @State private var target: CLLocation?
  @State private var targetRevision: Int = 0
  @State private var full = false
  @State private var pin: CLLocation?
  @State private var loadedHole: Int?

  private func restorePin() {
    guard let storedPin, storedPin.count == 2,
      CLLocationCoordinate2DIsValid(.init(latitude: storedPin[0], longitude: storedPin[1]))
    else {
      pin = nil
      return
    }
    pin = CLLocation(latitude: storedPin[0], longitude: storedPin[1])
  }

  private var readout: StrategyReadout? {
    if let fix = golferFix, abs(fix.timestamp.timeIntervalSinceNow) > 15 { return nil }
    let start = golferFix ?? hole.tee.location
    let end = pin ?? hole.green.location
    guard
      let first = StrategyPlan(
        from: start, to: target ?? end, layout: layout, clubs: clubs,
        accuracy: golferFix?.horizontalAccuracy ?? 0)
    else { return nil }
    let next = target.flatMap { StrategyPlan(from: $0, to: end, layout: layout, clubs: clubs) }
    return StrategyReadout(
      first: first, next: next, start: golferFix == nil ? "Tee" : "You",
      end: pin == nil ? "green" : "pin")
  }

  private func mapContent(expanded: Bool, strategy: StrategyReadout? = nil) -> some View {
    AimMap(
      layout: layout,
      hole: hole,
      golferFix: golferFix,
      usingLiveGPS: usingLiveGPS,
      meters: meters,
      shots: shots,
      expanded: expanded,
      plan: strategy?.first,
      full: $full,
      target: $target,
      targetRevision: $targetRevision,
      pin: $pin,
      pinChanged: pinChanged,
      onSelectShot: onSelectShot
    )
  }

  var body: some View {
    mapContent(expanded: false)
      .clipShape(RoundedRectangle(cornerRadius: 14))
      .overlay(
        RoundedRectangle(cornerRadius: 14)
          .strokeBorder(Theme.line, lineWidth: 1)
      )
      .task(id: targetRevision) {
        guard target != nil else { return }
        try? await Task.sleep(nanoseconds: 8_000_000_000)
        if !Task.isCancelled {
          target = nil
        }
      }
      .onChange(of: hole.number, initial: true) { _, number in
        guard loadedHole != number else { return }
        loadedHole = number
        target = nil
        restorePin()
      }
      .onChange(of: storedPin) { _, _ in restorePin() }
      .fullScreenCover(isPresented: $full) {
        VStack(spacing: 0) {
          let line = readout
          mapContent(expanded: true, strategy: line)
          StrategyBar(readout: line, meters: meters)
          HStack {
            Text(
              layout.layers.isEmpty
                ? "Drag to measure · Yardage diagram only"
                : "Drag to measure · Two fingers to pan or zoom"
            )
            .font(Theme.regular(14, relativeTo: .footnote))
            .foregroundStyle(Theme.muted)
            Spacer()
            Link(
              "© OpenStreetMap",
              destination: URL(string: "https://www.openstreetmap.org/copyright")!
            )
            .font(Theme.regular(14, relativeTo: .footnote))
            .foregroundStyle(Theme.muted)
          }
          .padding(.horizontal, 20)
          .padding(.vertical, 12)
          .background(Theme.paper)
        }
        .background(Theme.paper)
        .preferredColorScheme(.light)
      }
  }
}

/// A frozen readout keeps a player's selection available while the crosshair timer expires.
private struct StrategyReadout: Identifiable {
  let id = UUID()
  let first: StrategyPlan
  let next: StrategyPlan?
  let start: String
  let end: String

  var firstLeg: String { "\(start) to \(next == nil ? end : "target")" }
}

private struct StrategyBar: View {
  let readout: StrategyReadout?
  let meters: Bool
  @State private var details: StrategyReadout?

  private func units(_ m: Double, _ rule: FloatingPointRoundingRule = .toNearestOrAwayFromZero)
    -> String
  {
    "\(Int((m / (meters ? 1 : 0.9144)).rounded(rule))) \(meters ? "m" : "yd")"
  }

  private func stat(_ label: String, _ value: String) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(label).font(Theme.regular(13, relativeTo: .caption)).foregroundStyle(Theme.muted)
      Text(value).font(Theme.semiBold(16)).foregroundStyle(Theme.ink)
        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
    }
  }

  @ViewBuilder private func summary(_ info: StrategyReadout) -> some View {
    let plan = info.first
    stat(info.firstLeg, units(plan.distance))
    if let obstacle = plan.crossings.first {
      stat(obstacle.kind.rawValue, obstacle.entry == 0 ? "Inside" : units(obstacle.entry, .down))
    } else if plan.mapped {
      stat("On line", "No crossing")
    }
    if let pick = plan.suggestion {
      stat(pick.use.rawValue, pick.club.name)
    } else if let limit = plan.layupLimit {
      stat("Lay up by", units(limit, .down))
    } else if !plan.mapped {
      stat("Hazards", "Unmapped")
    } else if let exit = plan.crossings.first?.exit {
      stat("Far edge", units(exit, .up))
    }
  }

  var body: some View {
    VStack(spacing: 0) {
      Divider().overlay(Theme.line)
      if let info = readout {
        Button {
          details = info
        } label: {
          HStack(spacing: 10) {
            HStack(spacing: 12) { summary(info) }
              .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.up.circle.fill").font(.title2).foregroundStyle(Theme.green)
          }
          .padding(.horizontal, 20).padding(.vertical, 9).frame(minHeight: 52)
          .contentShape(Rectangle())
        }.buttonStyle(.plain)
          .accessibilityIdentifier("shotStrategy")
          .accessibilityHint("Review mapped hazards and club ranges")
      } else {
        Text("Choose a longer line or wait for a reliable GPS fix.")
          .font(Theme.regular(14)).padding(.vertical, 10).foregroundStyle(Theme.muted)
      }
    }.background(Theme.paper)
      .sheet(item: $details) { info in
        NavigationStack {
          ScrollView {
            VStack(alignment: .leading, spacing: 24) {
              leg(info.first, title: info.firstLeg)
              if let next = info.next {
                Divider().overlay(Theme.line)
                leg(next, title: "Target to " + info.end)
              }
              Text(
                "Distances follow a straight line. Club totals include roll. Check the required carry and actual conditions before choosing a shot."
              )
              .font(Theme.regular(15)).foregroundStyle(Theme.muted)
            }.padding(20).frame(maxWidth: 600, alignment: .leading)
          }.background(Theme.paper)
            .navigationTitle("Shot plan").navigationBarTitleDisplayMode(.inline)
            .toolbar {
              ToolbarItem(placement: .confirmationAction) {
                Button("Done") { details = nil }
              }
            }
        }.foregroundStyle(Theme.ink).tint(Theme.green)
          .presentationDetents([.medium, .large])
          .presentationDragIndicator(.visible)
      }
  }

  private func leg(_ plan: StrategyPlan, title: String) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .firstTextBaseline) {
        Text(title).font(Theme.semiBold(19))
        Spacer()
        Text(units(plan.distance)).font(Theme.condensedScaled(30)).monospacedDigit()
      }
      if !plan.crossings.isEmpty {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
          GridRow {
            Text("Hazard")
            Text("Near edge").gridColumnAlignment(.trailing)
            Text("Far edge").gridColumnAlignment(.trailing)
          }.font(Theme.regular(14)).foregroundStyle(Theme.muted)
          ForEach(plan.crossings.indices, id: \.self) { index in
            let hit = plan.crossings[index]
            GridRow {
              HStack {
                Circle().fill(hit.kind == .bunker ? Theme.mapSand : Theme.mapWater)
                  .frame(width: 10, height: 10)
                Text(hit.kind.rawValue)
              }.frame(maxWidth: .infinity, alignment: .leading)
              Text(hit.entry == 0 ? (hit.exit == nil ? "Here" : "Inside") : units(hit.entry, .down))
              Text(hit.exit.map { units($0, .up) } ?? "—")
            }.font(Theme.semiBold(16)).monospacedDigit()
          }
        }
        if plan.crossings.contains(where: { $0.exit == nil }) {
          Text("Streams show a mapped centerline. Width is unknown.").font(Theme.regular(14))
            .foregroundStyle(Theme.muted)
        }
        if let limit = plan.layupLimit {
          Text(
            "Lay up by " + units(limit, .down) + " to leave " + units(plan.buffer)
              + " before the first hazard."
          )
          .font(Theme.regular(16))
        }
      } else {
        Text(
          plan.mapped
            ? "No mapped bunker or water crossing on this line." : "No hazard map for this layout."
        )
        .font(Theme.regular(15)).foregroundStyle(Theme.muted)
      }
      if let suggestion = plan.suggestion {
        let club = suggestion.club
        VStack(alignment: .leading, spacing: 4) {
          Text(suggestion.use.rawValue + " · " + club.name).font(Theme.semiBold(18))
            .foregroundStyle(Theme.green)
          Text("Median total " + units(club.medianMeters) + " · " + String(club.count) + " shots")
          Text("Middle 50% " + units(club.lowMeters) + " – " + units(club.highMeters))
        }.font(Theme.regular(15)).padding(14).frame(maxWidth: .infinity, alignment: .leading)
          .background(Theme.greenTint, in: RoundedRectangle(cornerRadius: 12))
      }
    }
  }
}

private let mapLayerColors: [String: Color] = [
  "wood": Theme.mapWoods,
  "fairway": Theme.mapFairway,
  "green": Theme.mapGreen,
  "tee": Theme.mapTee,
  "bunker": Theme.mapSand,
  "water": Theme.mapWater,
  "stream": Theme.mapWater,
  "cartpath": Theme.line,
]

private func drawHoleSurface(
  ctx: inout GraphicsContext,
  size: CGSize,
  proj: Projection,
  layout: Layout,
  hole: Hole,
  destination: CLLocation,
  golferFix: CLLocation?,
  showGolferDot: Bool,
  shots: [LoggedShot],
  target: CLLocation?,
  plan: StrategyPlan? = nil,
  formatDistance: (Double) -> String
) {
  let rect = CGRect(origin: .zero, size: size)
  ctx.fill(Path(rect), with: .color(Theme.mapRough))

  func polygonPath(_ points: [[Double]]) -> Path {
    var p = Path()
    p.addLines(points.map { proj.screen($0) })
    return p
  }

  for layer in layout.layers {
    var p = polygonPath(layer.points)
    guard p.boundingRect.intersects(rect.insetBy(dx: -6, dy: -6)) else { continue }
    let color = mapLayerColors[layer.kind] ?? .clear
    if layer.kind == "stream" || layer.kind == "cartpath" {
      ctx.stroke(p, with: .color(color), lineWidth: layer.kind == "stream" ? 3.2 : 1.4)
    } else {
      for cutout in layer.cutouts ?? [] {
        p.addPath(polygonPath(cutout))
      }
      ctx.fill(p, with: .color(color), style: FillStyle(eoFill: true))
      ctx.stroke(p, with: .color(Theme.ink.opacity(0.12)), lineWidth: 0.8)
    }
  }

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
    ctx.stroke(grid, with: .color(Theme.ink.opacity(0.08)), lineWidth: 1)
  }

  let teePoint = proj.screen(hole.tee.location)
  let pinPoint = proj.screen(destination)
  let customPinActive = destination.distance(from: hole.green.location) > 1.0
  let originLocation = golferFix ?? hole.tee.location
  let originPoint = proj.screen(originLocation)

  // Baseline line to the pin when not actively measuring a target
  if target == nil {
    var lineToPin = Path()
    if golferFix != nil || customPinActive || plan != nil {
      lineToPin.move(to: originPoint)
      lineToPin.addLine(to: pinPoint)
    } else {
      let pts =
        layout.lines[String(hole.number)] ?? [
          [hole.tee.lat, hole.tee.lon],
          [destination.coordinate.latitude, destination.coordinate.longitude],
        ]
      lineToPin = polygonPath(pts)
    }
    ctx.stroke(
      lineToPin,
      with: .color(Theme.ink.opacity(0.45)),
      style: StrokeStyle(lineWidth: 1.8, dash: [5, 4])
    )
  }

  // Tee marker
  let teeRect = CGRect(x: teePoint.x - 4.5, y: teePoint.y - 4.5, width: 9, height: 9)
  ctx.fill(Path(ellipseIn: teeRect), with: .color(Theme.ink.opacity(0.75)))
  ctx.stroke(Path(ellipseIn: teeRect), with: .color(Theme.paper), lineWidth: 1.5)

  // Shot trail: 2 pt dashed Ink lines, compact distance pills, and 12 pt Ink circles with 2 pt Paper rings
  if !shots.isEmpty {
    for i in shots.indices {
      let shot = shots[i]
      guard let origin = shot.location else { continue }
      let end: CLLocation
      let dist: Double
      if let marked = shot.markedDistance, let endpoint = shot.endpoint {
        dist = marked
        end = endpoint.location
      } else if i + 1 < shots.count, let measured = shot.distance(to: shots[i + 1]),
        let next = shots[i + 1].location
      {
        dist = measured
        end = next
      } else {
        continue
      }
      let a = proj.screen(origin)
      let b = proj.screen(end)
      var seg = Path()
      seg.move(to: a)
      seg.addLine(to: b)
      ctx.stroke(
        seg,
        with: .color(Theme.ink),
        style: StrokeStyle(lineWidth: 2, dash: [5, 4])
      )
      if hypot(b.x - a.x, b.y - a.y) >= 34 {
        let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        let pillRect = CGRect(x: mid.x - 27, y: mid.y - 11, width: 54, height: 22)
        let pillPath = Path(roundedRect: pillRect, cornerRadius: 11)
        ctx.fill(pillPath, with: .color(Theme.paper))
        ctx.stroke(pillPath, with: .color(Theme.ink), lineWidth: 1.2)
        ctx.draw(
          Text(formatDistance(dist))
            .font(Theme.condensed(16))
            .foregroundColor(Theme.ink),
          at: mid
        )
      }
    }

    if showGolferDot, let fix = golferFix, shots.last?.markedDistance == nil,
      let latest = shots.last?.location,
      fix.distance(from: latest) >= 8
    {
      var liveTrail = Path()
      liveTrail.move(to: proj.screen(latest))
      liveTrail.addLine(to: originPoint)
      ctx.stroke(
        liveTrail,
        with: .color(Theme.ink.opacity(0.45)),
        style: StrokeStyle(lineWidth: 2, dash: [4, 4])
      )
    }

    for shot in shots {
      guard let location = shot.location else { continue }
      let pt = proj.screen(location)
      let marker = Path(ellipseIn: CGRect(x: pt.x - 6, y: pt.y - 6, width: 12, height: 12))
      ctx.fill(marker, with: .color(Theme.ink))
      ctx.stroke(marker, with: .color(Theme.paper), lineWidth: 2)
    }
  }

  // Flag on green (#B03A0B)
  let cupRect = CGRect(x: pinPoint.x - 4, y: pinPoint.y - 4, width: 8, height: 8)
  ctx.fill(Path(ellipseIn: cupRect), with: .color(Theme.flag))
  ctx.stroke(Path(ellipseIn: cupRect), with: .color(Theme.paper), lineWidth: 1.5)

  var pole = Path()
  pole.move(to: pinPoint)
  pole.addLine(to: CGPoint(x: pinPoint.x, y: pinPoint.y - 20))
  ctx.stroke(pole, with: .color(Theme.ink), lineWidth: 1.8)

  var pennant = Path()
  pennant.move(to: CGPoint(x: pinPoint.x, y: pinPoint.y - 20))
  pennant.addLine(to: CGPoint(x: pinPoint.x + 12, y: pinPoint.y - 15.5))
  pennant.addLine(to: CGPoint(x: pinPoint.x, y: pinPoint.y - 11))
  pennant.closeSubpath()
  ctx.fill(pennant, with: .color(Theme.flag))

  // Tap-to-measure crosshair
  if let target {
    let targetPt = proj.screen(target)
    var leg1 = Path()
    leg1.move(to: originPoint)
    leg1.addLine(to: targetPt)
    ctx.stroke(leg1, with: .color(Theme.ink), lineWidth: 2.2)

    var leg2 = Path()
    leg2.move(to: targetPt)
    leg2.addLine(to: pinPoint)
    ctx.stroke(
      leg2,
      with: .color(Theme.ink.opacity(0.65)),
      style: StrokeStyle(lineWidth: 2, dash: [5, 4])
    )

    let ring = Path(
      ellipseIn: CGRect(x: targetPt.x - 15, y: targetPt.y - 15, width: 30, height: 30))
    ctx.fill(ring, with: .color(Theme.paper.opacity(0.35)))
    ctx.stroke(ring, with: .color(Theme.ink), lineWidth: 2)

    var ticks = Path()
    ticks.move(to: CGPoint(x: targetPt.x - 20, y: targetPt.y))
    ticks.addLine(to: CGPoint(x: targetPt.x - 9, y: targetPt.y))
    ticks.move(to: CGPoint(x: targetPt.x + 9, y: targetPt.y))
    ticks.addLine(to: CGPoint(x: targetPt.x + 20, y: targetPt.y))
    ticks.move(to: CGPoint(x: targetPt.x, y: targetPt.y - 20))
    ticks.addLine(to: CGPoint(x: targetPt.x, y: targetPt.y - 9))
    ticks.move(to: CGPoint(x: targetPt.x, y: targetPt.y + 9))
    ticks.addLine(to: CGPoint(x: targetPt.x, y: targetPt.y + 20))
    ctx.stroke(ticks, with: .color(Theme.ink), lineWidth: 1.6)

    let centerDot = Path(
      ellipseIn: CGRect(x: targetPt.x - 3.5, y: targetPt.y - 3.5, width: 7, height: 7))
    ctx.fill(centerDot, with: .color(Theme.ink))
  }

  if let plan {
    let end = proj.screen(target ?? destination)
    func along(_ m: Double) -> CGPoint {
      let t = m / plan.distance
      return CGPoint(
        x: originPoint.x + (end.x - originPoint.x) * t,
        y: originPoint.y + (end.y - originPoint.y) * t)
    }
    for hit in plan.crossings {
      let tint = hit.kind == .bunker ? Theme.flag : Theme.position
      var span = Path()
      span.move(to: along(hit.entry))
      span.addLine(to: along(min(plan.distance, hit.exit ?? hit.entry)))
      ctx.stroke(span, with: .color(tint), style: StrokeStyle(lineWidth: 4, lineCap: .round))
      for mark in [hit.entry, hit.exit].compactMap({ $0 }) where mark <= plan.distance {
        let point = along(mark)
        let dot = Path(ellipseIn: CGRect(x: point.x - 3.5, y: point.y - 3.5, width: 7, height: 7))
        ctx.fill(dot, with: .color(tint))
        ctx.stroke(dot, with: .color(Theme.paper), lineWidth: 1.5)
      }
    }
  }

  // Golfer position dot (#1D5FBF with white ring)
  if showGolferDot {
    if let fix = golferFix, fix.horizontalAccuracy > 0 {
      let radius = min(44, max(10, fix.horizontalAccuracy * proj.scale))
      let halo = Path(
        ellipseIn: CGRect(
          x: originPoint.x - radius,
          y: originPoint.y - radius,
          width: radius * 2,
          height: radius * 2
        )
      )
      ctx.fill(halo, with: .color(Theme.position.opacity(0.16)))
    }
    let dotRect = CGRect(x: originPoint.x - 7.5, y: originPoint.y - 7.5, width: 15, height: 15)
    ctx.fill(Path(ellipseIn: dotRect), with: .color(Theme.position))
    ctx.stroke(Path(ellipseIn: dotRect), with: .color(.white), lineWidth: 2.5)
  }
}

private struct AimMap: View {
  let layout: Layout
  let hole: Hole
  let golferFix: CLLocation?
  let usingLiveGPS: Bool
  let meters: Bool
  let shots: [LoggedShot]
  let expanded: Bool
  let plan: StrategyPlan?

  @Binding var full: Bool
  @Binding var target: CLLocation?
  @Binding var targetRevision: Int
  @Binding var pin: CLLocation?
  let pinChanged: (([Double]?) -> Void)?
  let onSelectShot: (LoggedShot) -> Void

  @State private var settingPin = false
  @State private var zoom = 1.0
  @State private var offset = CGSize.zero

  var destination: CLLocation { pin ?? hole.green.location }
  var origin: CLLocation { golferFix ?? hole.tee.location }
  var originLabel: String { usingLiveGPS && golferFix != nil ? "From you" : "From tee" }
  var targetToPinLabel: String {
    pin != nil ? "To pin" : (hole.front == nil ? "To green ≈" : "To center")
  }

  func units(_ distanceMeters: Double) -> String {
    let val = Int((distanceMeters / (meters ? 1.0 : 0.9144)).rounded())
    return "\(val) \(meters ? "m" : "yd")"
  }

  var body: some View {
    GeometryReader { geo in
      let size = geo.size
      let proj = Projection(hole, size, zoom, offset, bottomInset: expanded ? 64 : 0)
      ZStack {
        Canvas { ctx, canvasSize in
          drawHoleSurface(
            ctx: &ctx,
            size: canvasSize,
            proj: proj,
            layout: layout,
            hole: hole,
            destination: destination,
            golferFix: golferFix,
            showGolferDot: usingLiveGPS && golferFix != nil,
            shots: shots,
            target: target,
            plan: plan,
            formatDistance: units
          )
        }
        .allowsHitTesting(false)

        MapTouch(
          expanded: expanded,
          tap: { point in
            if !settingPin {
              if let hit = nearestShot(at: point, proj: proj) {
                onSelectShot(hit)
                return
              }
            }
            applyAim(at: point, proj: proj)
          },
          drag: { point, ended in
            applyAim(at: point, proj: proj, commit: ended)
          },
          pan: { delta in
            offset.width += delta.width
            offset.height += delta.height
          },
          magnify: { factor, focus in
            let next = max(0.4, min(8.0, zoom * factor))
            let ratio = next / zoom
            offset.width = offset.width * ratio + (focus.x - size.width / 2) * (1 - ratio)
            offset.height = offset.height * ratio + (focus.y - size.height / 2) * (1 - ratio)
            zoom = next
          }
        )
        .accessibilityIdentifier("surface")
        .accessibilityLabel("Hole map. Tap to measure distances or tap a shot marker to edit.")

        VStack(alignment: .leading, spacing: 8) {
          HStack(alignment: .top) {
            if target == nil && pin != nil {
              Text("\(units(origin.distance(from: destination))) to pin")
                .font(Theme.semiBold(14, relativeTo: .caption))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Theme.paper.opacity(0.95), in: Capsule())
                .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
            }

            Spacer()

            Button {
              full = !expanded
            } label: {
              Image(systemName: expanded ? "xmark" : "arrow.up.left.and.arrow.down.right")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .frame(width: 44, height: 44)
                .background(Theme.paper.opacity(0.95), in: Circle())
                .overlay(Circle().strokeBorder(Theme.line, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(expanded ? "Close map" : "Expand map")
          }

          Spacer()

          if let target {
            // Bottom-anchored two-distance readout card so the green and flag stay unobstructed
            HStack(spacing: 12) {
              Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 2) {
                GridRow(alignment: .firstTextBaseline) {
                  Text(originLabel)
                    .font(Theme.regular(14, relativeTo: .caption))
                    .foregroundStyle(Theme.muted)
                  Text(units(origin.distance(from: target)))
                    .font(Theme.condensedScaled(24, relativeTo: .headline))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                    .gridColumnAlignment(.trailing)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(originLabel)

                GridRow(alignment: .firstTextBaseline) {
                  Text(targetToPinLabel)
                    .font(Theme.regular(14, relativeTo: .caption))
                    .foregroundStyle(Theme.muted)
                  Text(units(target.distance(from: destination)))
                    .font(Theme.condensedScaled(24, relativeTo: .headline))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                    .gridColumnAlignment(.trailing)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(targetToPinLabel)
              }

              Button("Clear") {
                self.target = nil
              }
              .font(Theme.semiBold(14, relativeTo: .subheadline))
              .foregroundStyle(Theme.ink)
              .padding(.horizontal, 10)
              .frame(minWidth: 44, minHeight: 44)
              .background(Theme.line.opacity(0.75), in: RoundedRectangle(cornerRadius: 8))
              .buttonStyle(.plain)
              .accessibilityLabel("Clear target")
            }
            .padding(.leading, 12)
            .padding(.trailing, 8)
            .padding(.vertical, 8)
            .background(Theme.paper.opacity(0.97), in: RoundedRectangle(cornerRadius: 12))
            .overlay(
              RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Theme.line, lineWidth: 1)
            )
          }

          if expanded {
            if settingPin {
              Text("Tap the cup position on the green, then tap Done")
                .font(Theme.semiBold(14, relativeTo: .caption))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Theme.paper.opacity(0.95), in: Capsule())
                .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
            }
            HStack(spacing: 8) {
              mapPillButton(settingPin ? "Done" : "Set pin", active: settingPin) {
                settingPin.toggle()
              }
              if pin != nil {
                mapPillButton("Reset pin") {
                  pin = nil
                  pinChanged?(nil)
                  settingPin = false
                }
              }
              mapPillButton("Fit hole") {
                offset = .zero
                zoom = 1
                settingPin = false
              }
              Spacer()
              if let golferFix, usingLiveGPS {
                mapPillButton("Center on me") {
                  let pt = Projection(hole, size, zoom, .zero).screen(golferFix)
                  offset = CGSize(width: size.width / 2 - pt.x, height: size.height / 2 - pt.y)
                }
              }
            }
          }
        }
        .padding(10)
      }
      .clipped()
    }
    .background(Theme.mapRough)
  }

  private func applyAim(at point: CGPoint, proj: Projection, commit: Bool = true) {
    let loc = proj.location(point)
    if settingPin {
      pin = loc
      if commit { pinChanged?([loc.coordinate.latitude, loc.coordinate.longitude]) }
    } else {
      target = loc
      targetRevision += 1
    }
  }

  private func nearestShot(at point: CGPoint, proj: Projection) -> LoggedShot? {
    var best: (shot: LoggedShot, dist: CGFloat)? = nil
    for shot in shots {
      guard let location = shot.location else { continue }
      let pt = proj.screen(location)
      let d = hypot(pt.x - point.x, pt.y - point.y)
      if d <= 24 {
        if best == nil || d < best!.dist {
          best = (shot, d)
        }
      }
    }
    return best?.shot
  }

  private func mapPillButton(_ title: String, active: Bool = false, action: @escaping () -> Void)
    -> some View
  {
    Button(action: action) {
      Text(title)
        .font(Theme.semiBold(15, relativeTo: .subheadline))
        .foregroundStyle(active ? Theme.paper : Theme.ink)
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
        .background(
          active ? Theme.ink : Theme.paper.opacity(0.95),
          in: RoundedRectangle(cornerRadius: 10)
        )
        .overlay(
          RoundedRectangle(cornerRadius: 10)
            .strokeBorder(Theme.ink, lineWidth: active ? 0 : 1.5)
        )
    }
    .buttonStyle(.plain)
  }
}

private struct MapTouch: UIViewRepresentable {
  let expanded: Bool
  let tap: (CGPoint) -> Void
  let drag: (CGPoint, Bool) -> Void
  let pan: (CGSize) -> Void
  let magnify: (CGFloat, CGPoint) -> Void

  func makeCoordinator() -> Handler { Handler(self) }

  func makeUIView(context: Context) -> UIView {
    let view = UIView()
    let coordinator = context.coordinator
    let tapGesture = UITapGestureRecognizer(target: coordinator, action: #selector(Handler.onTap))
    let dragGesture = UIPanGestureRecognizer(target: coordinator, action: #selector(Handler.onDrag))
    dragGesture.maximumNumberOfTouches = 1
    dragGesture.delegate = coordinator
    view.addGestureRecognizer(tapGesture)
    view.addGestureRecognizer(dragGesture)
    if expanded {
      let twoFingerPan = UIPanGestureRecognizer(
        target: coordinator, action: #selector(Handler.onTwoFingerPan))
      twoFingerPan.minimumNumberOfTouches = 2
      twoFingerPan.delegate = coordinator
      view.addGestureRecognizer(twoFingerPan)
      let pinch = UIPinchGestureRecognizer(target: coordinator, action: #selector(Handler.onPinch))
      pinch.delegate = coordinator
      view.addGestureRecognizer(pinch)
    }
    return view
  }

  func updateUIView(_ uiView: UIView, context: Context) {
    context.coordinator.parent = self
  }

  final class Handler: NSObject, UIGestureRecognizerDelegate {
    var parent: MapTouch
    init(_ parent: MapTouch) { self.parent = parent }

    private func clamped(_ g: UIGestureRecognizer) -> CGPoint? {
      guard let v = g.view, g.state != .cancelled, g.state != .failed else { return nil }
      let p = g.location(in: v)
      return CGPoint(x: min(v.bounds.width, max(0, p.x)), y: min(v.bounds.height, max(0, p.y)))
    }

    @objc func onTap(_ g: UITapGestureRecognizer) {
      if let p = clamped(g) { parent.tap(p) }
    }

    @objc func onDrag(_ g: UIPanGestureRecognizer) {
      if let p = clamped(g) { parent.drag(p, g.state == .ended) }
    }

    @objc func onTwoFingerPan(_ g: UIPanGestureRecognizer) {
      let delta = g.translation(in: g.view)
      parent.pan(CGSize(width: delta.x, height: delta.y))
      g.setTranslation(.zero, in: g.view)
    }

    @objc func onPinch(_ g: UIPinchGestureRecognizer) {
      parent.magnify(g.scale, g.location(in: g.view))
      g.scale = 1
    }

    func gestureRecognizer(
      _ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer
    ) -> Bool {
      other.view is UIScrollView
    }

    func gestureRecognizer(
      _ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
      g.view === other.view && (g is UIPinchGestureRecognizer || other is UIPinchGestureRecognizer)
    }
  }
}

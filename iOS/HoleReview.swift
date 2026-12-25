import SwiftUI

/// Replays recorded shot segments independently. A flag, a subsequent start or
/// a score never substitutes for a missing endpoint.
struct HoleReview: View {
  let hole: PlayHole
  let meters: Bool

  var body: some View {
    if hole.shots.isEmpty {
      Label("No recorded shots for this hole.", systemImage: "figure.golf")
        .font(Theme.regular(16)).foregroundStyle(Theme.muted)
        .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 14)
    } else {
      ShotReplay(hole: hole, meters: meters)
        .id(
          ReplayKey(
            number: hole.number, starts: hole.shots.map(\.start), times: hole.shots.map(\.time),
            clubs: hole.shots.map(\.club)))
    }
  }

  private struct ReplayKey: Hashable {
    let number: Int
    let starts: [[Double]?]
    let times: [Double?]
    let clubs: [String]
  }
}

private struct ShotReplay: View {
  let hole: PlayHole
  let meters: Bool
  @State private var index = 0
  @State private var playing = false
  @State private var doubleSpeed = false
  @State private var zoomed = false
  @Environment(\.scenePhase) private var phase
  private var shots: [PlayShot] { hole.shots }
  private var current: PlayShot { shots[index] }

  private func distance(_ shot: PlayShot) -> String {
    guard let yd = shot.yards, yd.isFinite, yd >= 0 else { return "—" }
    if meters {
      let m = yd * 0.9144
      return m.formatted(.number.precision(.fractionLength(m < 10 ? 1 : 0))) + " m"
    }
    if shot.skill == .putting {
      return (yd * 3).formatted(.number.precision(.fractionLength(1))) + " ft"
    }
    return yd.formatted(.number.precision(.fractionLength(0))) + " yd"
  }
  private func select(_ n: Int) {
    playing = false
    index = min(max(n, 0), shots.count - 1)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .firstTextBaseline) {
        Text("Shot replay").font(Theme.semiBold(19))
        Spacer()
        Text("\(index+1) of \(shots.count)").font(Theme.regular(15))
          .foregroundStyle(Theme.muted).monospacedDigit()
      }
      VStack(spacing: 0) {
        let route = RecordedRoute(hole: hole)
        if route.hasPoints {
          ZStack(alignment: .topTrailing) {
            Canvas { context, size in
              route.draw(in: &context, size: size, index: index, zoomed: zoomed)
            }.frame(height: 190)
              .accessibilityLabel(
                "Recorded positions for hole \(hole.number). Selected shot \(current.number), \(current.club), \(distance(current))."
              )
            Button {
              zoomed.toggle()
            } label: {
              Image(
                systemName: zoomed ? "arrow.down.right.and.arrow.up.left" : "plus.magnifyingglass"
              )
              .foregroundStyle(Theme.green).frame(width: 44, height: 44)
              .background(Theme.paper.opacity(0.92), in: Circle())
            }.buttonStyle(.plain).padding(5)
              .accessibilityLabel(zoomed ? "Fit recorded hole" : "Zoom to selected shot")
          }.clipped()
        }
        HStack(alignment: .center, spacing: 10) {
          badge(current.number, selected: true)
          VStack(alignment: .leading, spacing: 2) {
            Text(current.club).font(Theme.semiBold(18))
            Text(route.caption(at: index)).font(Theme.regular(13, relativeTo: .caption))
              .foregroundStyle(Theme.muted)
          }
          Spacer(minLength: 0)
          Text(distance(current)).font(Theme.condensedScaled(25)).monospacedDigit()
        }.padding(.horizontal, 14).padding(.vertical, 10).background(Theme.paper.opacity(0.7))
        if shots.count > 1 { controls }
      }
      .background(Theme.greenTint, in: RoundedRectangle(cornerRadius: 16))
      .clipShape(RoundedRectangle(cornerRadius: 16))
      .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.line, lineWidth: 1))
      HStack {
        Text("Shots").font(Theme.semiBold(16))
        Spacer()
        Text("Distance   /   SG").font(Theme.regular(14)).foregroundStyle(Theme.muted)
      }
      VStack(spacing: 4) {
        ForEach(shots.indices, id: \.self) { i in
          row(shots[i], at: i)
        }
      }
    }
    .foregroundStyle(Theme.ink)
    .onChange(of: phase) { _, new in if new != .active { playing = false } }
    .onDisappear { playing = false }
    .task(id: [playing, doubleSpeed]) {
      while playing && !Task.isCancelled {
        do { try await Task.sleep(for: .milliseconds(doubleSpeed ? 800 : 1600)) } catch { return }
        guard playing, !Task.isCancelled else { return }
        if index < shots.count - 1 { index += 1 }
        if index >= shots.count - 1 { playing = false }
      }
    }
  }

  private var controls: some View {
    HStack(spacing: 0) {
      Button {
        select(index - 1)
      } label: {
        Image(systemName: "backward.end.fill").frame(width: 44, height: 44)
      }.disabled(index == 0).accessibilityLabel("Previous shot")
      Button {
        if !playing && index == shots.count - 1 { index = 0 }
        playing.toggle()
      } label: {
        Image(systemName: playing ? "pause.fill" : "play.fill")
          .foregroundStyle(Theme.paper).frame(width: 40, height: 40)
          .background(Theme.green, in: Circle()).frame(width: 44, height: 44)
      }.accessibilityLabel(playing ? "Pause replay" : "Play shots")
      Button {
        select(index + 1)
      } label: {
        Image(systemName: "forward.end.fill").frame(width: 44, height: 44)
      }.disabled(index == shots.count - 1).accessibilityLabel("Next shot")
      Slider(
        value: Binding(get: { Double(index) }, set: { select(Int($0.rounded())) }),
        in: 0...Double(shots.count - 1), step: 1
      )
      .tint(Theme.green)
      .accessibilityLabel("Shot number").accessibilityValue(String(current.number))
      ReplaySpeedButton(doubleSpeed: $doubleSpeed).padding(.leading, 6)
    }.padding(.leading, 4).padding(.trailing, 14).padding(.vertical, 6)
      .buttonStyle(.borderless)
      .tint(Theme.ink)
  }

  private func badge(_ number: Int, selected: Bool) -> some View {
    Text(String(number)).font(Theme.semiBold(14, relativeTo: .caption)).monospacedDigit()
      .foregroundStyle(selected ? Theme.paper : Theme.ink).frame(minWidth: 28, minHeight: 28)
      .background(selected ? Theme.green : Theme.line, in: Capsule())
  }

  private func row(_ shot: PlayShot, at i: Int) -> some View {
    let selected = i == index
    let lie = [shot.lie, shot.endLie].compactMap { $0?.capitalized }.joined(separator: " → ")
    let detail = [shot.category, lie.isEmpty ? nil : lie].compactMap { $0 }.joined(separator: " · ")
    let flags = [
      shot.recovery ? "Recovery" : nil,
      shot.penalties > 0
        ? "+\(shot.penalties) penalty \(shot.penalties==1 ? "stroke":"strokes")" : nil,
    ].compactMap { $0 }.joined(separator: " · ")
    return Button {
      select(i)
    } label: {
      HStack(spacing: 10) {
        badge(shot.number, selected: selected)
        VStack(alignment: .leading, spacing: 3) {
          Text(shot.club).font(Theme.semiBold(16))
          if !detail.isEmpty {
            Text(detail).font(Theme.regular(14)).foregroundStyle(Theme.muted)
          }
          if !flags.isEmpty {
            Text(flags).font(Theme.semiBold(14)).foregroundStyle(Theme.flag)
          }
        }
        Spacer(minLength: 0)
        VStack(alignment: .trailing, spacing: 3) {
          Text(distance(shot)).font(Theme.semiBold(16))
          if let sg = shot.sg {
            Text(sg.formatted(.number.precision(.fractionLength(2)).sign(strategy: .always())))
              .foregroundStyle(sg < 0 ? Theme.flag : Theme.green).accessibilityLabel(
                "Strokes gained \(sg.formatted(.number.precision(.fractionLength(2))))")
          } else {
            Text("—").foregroundStyle(Theme.muted).accessibilityLabel("Strokes gained unavailable")
          }
        }.font(Theme.regular(14)).monospacedDigit()
      }.padding(.horizontal, 10).padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        .background(selected ? Theme.greenTint : .clear, in: RoundedRectangle(cornerRadius: 12))
        .contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
      .accessibilityIdentifier("replayShot.\(shot.number)")
  }
}

private struct RecordedRoute {
  struct Segment {
    let number: Int
    let start, end: CGPoint?
  }
  let segments: [Segment]
  let marker: CGPoint?
  let pin: Bool
  var hasPoints: Bool { segments.contains { $0.start != nil || $0.end != nil } }

  init(hole: PlayHole) {
    func coordinate(_ pair: [Double]?) -> CGPoint? {
      guard let p = pair, p.count == 2, (-90...90).contains(p[0]), (-180...180).contains(p[1])
      else { return nil }
      return CGPoint(x: p[1], y: p[0])
    }
    let raw = hole.shots.map {
      Segment(number: $0.number, start: coordinate($0.start), end: coordinate($0.end))
    }
    let points = raw.flatMap { [$0.start, $0.end] }.compactMap { $0 }
    let flag = coordinate(hole.pin)
    let aim = flag ?? coordinate(hole.green)
    let base = points.first ?? .zero
    let scale = 111320 * cos(base.y * .pi / 180)
    func plane(_ point: CGPoint) -> CGPoint {
      var dx = point.x - base.x
      if dx > 180 { dx -= 360 }
      if dx < -180 { dx += 360 }
      return CGPoint(x: dx * scale, y: (point.y - base.y) * 110920)
    }
    let vector = plane(aim ?? points.last ?? base)
    let angle = atan2(vector.y, vector.x)
    let c = cos(angle)
    let s = sin(angle)
    func project(_ p: CGPoint) -> CGPoint {
      let xy = plane(p)
      return CGPoint(x: xy.x * c + xy.y * s, y: xy.x * s - xy.y * c)
    }
    segments = raw.map {
      Segment(number: $0.number, start: $0.start.map(project), end: $0.end.map(project))
    }
    marker = aim.map(project)
    pin = flag != nil
  }

  func caption(at i: Int) -> String {
    switch (segments[i].start, segments[i].end) {
    case (nil, nil): return "No recorded positions"
    case (nil, _): return "End position only"
    case (_, nil): return "Start position only"
    default:
      return marker == nil
        ? "Recorded positions" : (pin ? "Flag shows pin" : "Ring shows green center")
    }
  }

  func draw(in ctx: inout GraphicsContext, size: CGSize, index: Int, zoomed: Bool) {
    let current = segments[index]
    var points = segments.flatMap { [$0.start, $0.end] }.compactMap { $0 }
    if let marker { points.append(marker) }
    let focus = [current.start, current.end].compactMap { $0 }
    if zoomed && !focus.isEmpty { points = focus }
    let xs = points.map(\.x)
    let ys = points.map(\.y)
    guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() else {
      return
    }
    let scale = max(
      0.01, min((size.width - 68) / max(15, maxX - minX), (size.height - 88) / max(15, maxY - minY))
    )
    func screen(_ p: CGPoint) -> CGPoint {
      CGPoint(
        x: size.width / 2 + (p.x - (minX + maxX) / 2) * scale,
        y: size.height / 2 + (p.y - (minY + maxY) / 2) * scale)
    }
    func dot(_ p: CGPoint, _ r: CGFloat) -> Path {
      Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
    }
    var grid = Path()
    for x in stride(from: CGFloat(0), through: size.width, by: 28) {
      grid.move(to: CGPoint(x: x, y: 0))
      grid.addLine(to: CGPoint(x: x, y: size.height))
    }
    for y in stride(from: CGFloat(0), through: size.height, by: 28) {
      grid.move(to: CGPoint(x: 0, y: y))
      grid.addLine(to: CGPoint(x: size.width, y: y))
    }
    ctx.stroke(grid, with: .color(Theme.green.opacity(0.07)), lineWidth: 1)
    if let marker {
      let p = screen(marker)
      ctx.stroke(dot(p, 9), with: .color(Theme.flag), lineWidth: 2)
      if pin {
        var flag = Path()
        flag.move(to: p)
        flag.addLine(to: CGPoint(x: p.x, y: p.y - 27))
        flag.addLine(to: CGPoint(x: p.x - 13, y: p.y - 22))
        flag.addLine(to: CGPoint(x: p.x, y: p.y - 17))
        ctx.stroke(flag, with: .color(Theme.flag), lineWidth: 2)
      }
    }
    // Paint the active stroke last to keep short putts visible near overlapping points.
    for i in segments.indices.filter({ $0 != index }) + [index] {
      let hit = segments[i]
      let active = index == i
      let color = active ? Theme.green : Theme.ink.opacity(i < index ? 0.65 : 0.25)
      if let a = hit.start, let b = hit.end {
        var leg = Path()
        leg.move(to: screen(a))
        leg.addLine(to: screen(b))
        ctx.stroke(
          leg, with: .color(color),
          style: StrokeStyle(
            lineWidth: active ? 4 : 2, lineCap: .round, dash: i > index ? [3, 5] : []))
      }
      if let end = hit.end {
        let p = screen(end)
        ctx.fill(dot(p, active ? 5 : 3), with: .color(Theme.paper))
        ctx.stroke(dot(p, active ? 5 : 3), with: .color(color), lineWidth: 2)
      }
      if let start = hit.start {
        let p = screen(start)
        ctx.fill(dot(p, active ? 6 : 3), with: .color(color))
        if active {
          let label = CGPoint(x: p.x, y: p.y + 22)
          ctx.fill(dot(label, 12), with: .color(Theme.green))
          ctx.draw(
            Text(String(hit.number)).font(Theme.semiBold(13)).foregroundColor(Theme.paper),
            at: label)
        }
      }
    }
  }
}

import CoreLocation
import Foundation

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
    from: Data(contentsOf: Bundle.main.url(forResource: "Geometry", withExtension: "json")!)
  )
}

/// Each club represents one active piece of equipment. The range includes roll.
struct StrategyClub: Equatable {
  let name: String
  let medianMeters: Double
  let lowMeters: Double
  let highMeters: Double
  let count: Int

  fileprivate var usable: Bool {
    count >= 5 && !name.isEmpty && name.lowercased() != "putter" && lowMeters.isFinite
      && medianMeters.isFinite && highMeters.isFinite && lowMeters >= 0 && medianMeters > 0
      && lowMeters <= medianMeters && medianMeters <= highMeters
  }
}

struct HazardCrossing: Equatable {
  enum Kind: String {
    case bunker = "Bunker"
    case water = "Water"
    case stream = "Stream"
  }

  let kind: Kind
  /// Metres down the ray. Entry is zero when starting inside.
  let entry: Double
  /// Full far edge, even if the target is in the hazard. A stream centreline has no known width.
  let exit: Double?
}

struct StrategyPlan {
  enum ClubUse: String {
    case target = "Target"
    case first = "First shot"
    case layup = "Lay up"
  }

  struct Suggestion: Equatable {
    let club: StrategyClub
    let use: ClubUse
  }

  let distance: Double
  let mapped: Bool
  let crossings: [HazardCrossing]
  let buffer: Double
  let layupLimit: Double?
  let suggestion: Suggestion?

  /// Recompute the line as the player moves the target, including hazards between the target
  /// and a club's possible long finish. The layup buffer is a planning margin, not a guarantee.
  init?(
    from origin: CLLocation, to aim: CLLocation, layout: Layout, clubs: [StrategyClub],
    accuracy: Double = 0
  ) {
    guard CLLocationCoordinate2DIsValid(origin.coordinate),
      CLLocationCoordinate2DIsValid(aim.coordinate),
      let ray = AimRay(from: origin, to: aim), accuracy.isFinite, (0...25).contains(accuracy)
    else { return nil }

    let length = ray.length
    distance = length
    mapped = layout.layers.contains { ["water", "bunker", "stream"].contains($0.kind) }
    let margin = 10.0 + accuracy
    buffer = margin
    let hazards = ray.crossings(in: layout)
    let onLine = hazards.filter { $0.entry <= length }
    crossings = onLine
    let stop = hazards.first.map { $0.entry - margin }
    layupLimit = !onLine.isEmpty && (stop ?? 0) > 0 ? stop : nil

    // Total distances cannot establish that a club will fly over an obstacle. If there's
    // one ahead, only suggest a club whose upper bound finishes short of the buffer.
    let options = clubs.filter { $0.usable && $0.highMeters <= (stop ?? .infinity) }
    let goal = min(stop ?? length, length)
    guard
      let nearest = options.min(by: { lhs, rhs in
        let a = abs(lhs.medianMeters - goal)
        let b = abs(rhs.medianMeters - goal)
        if a != b { return a < b }
        if lhs.count != rhs.count { return lhs.count > rhs.count }
        return lhs.name < rhs.name
      })
    else {
      suggestion = nil
      return
    }
    let tolerance = max(5, length * 0.05)
    if !onLine.isEmpty || goal < length {
      suggestion = Suggestion(club: nearest, use: .layup)
    } else if length + tolerance < nearest.lowMeters {
      suggestion = nil
    } else if length > nearest.highMeters + tolerance {
      suggestion = Suggestion(club: nearest, use: .first)
    } else {
      suggestion = Suggestion(club: nearest, use: .target)
    }
  }
}

/// A local tangent plane rotated so the positive x axis points along the chosen shot.
/// Along-line units are scaled to the Core Location length used by the map readout.
private struct AimRay {
  private struct XY {
    let x: Double
    let y: Double
  }
  private let origin: CLLocationCoordinate2D
  private let longitudeScale: Double
  private let east: Double
  private let north: Double
  let length: Double

  init?(from start: CLLocation, to target: CLLocation) {
    origin = start.coordinate
    length = start.distance(from: target)
    guard (0.5...5000).contains(length) else { return nil }
    longitudeScale = cos(origin.latitude * .pi / 180)
    let dx = Self.delta(target.coordinate.longitude - origin.longitude) * longitudeScale
    let dy = target.coordinate.latitude - origin.latitude
    let square = dx * dx + dy * dy
    guard square > 0 else { return nil }
    east = length * dx / square
    north = length * dy / square
  }

  private static func delta(_ d: Double) -> Double {
    if d > 180 { return d - 360 }
    if d < -180 { return d + 360 }
    return d
  }

  private func xy(_ p: [Double]) -> XY? {
    guard p.count >= 2, (-90...90).contains(p[0]), (-180...180).contains(p[1]) else { return nil }
    let x = Self.delta(p[1] - origin.longitude) * longitudeScale
    let y = p[0] - origin.latitude
    let lateral = y * east - x * north
    return XY(x: x * east + y * north, y: abs(lateral) < 0.000001 ? 0 : lateral)
  }

  // Half-open scan line. A shared vertex contributes once on a crossing and zero or twice
  // at a tangent. Close polygon rings implicitly, but never close an open stream.
  private func intersections(_ points: [[Double]], closed: Bool) -> [Double] {
    guard points.count >= (closed ? 3 : 2), var a = xy(closed ? points.last! : points[0])
    else { return [] }
    var hits: [Double] = []
    for point in points {
      guard let b = xy(point) else { return [] }
      if (a.y > 0) != (b.y > 0) {
        hits.append(a.x + (b.x - a.x) * (-a.y / (b.y - a.y)))
      } else if !closed && b.y == 0 {
        hits.append(b.x)
      }
      a = b
    }
    return hits
  }

  func crossings(in layout: Layout) -> [HazardCrossing] {
    var raw: [HazardCrossing] = []
    for layer in layout.layers {
      let kind: HazardCrossing.Kind
      switch layer.kind {
      case "bunker": kind = .bunker
      case "water": kind = .water
      case "stream":
        for point in intersections(layer.points, closed: false) where point >= 0 {
          raw.append(HazardCrossing(kind: .stream, entry: point, exit: nil))
        }
        continue
      default: continue
      }

      // Even-odd parity matches the map's cutouts, including islands and concave banks.
      var hits = intersections(layer.points, closed: true)
      guard !hits.isEmpty else { continue }
      for ring in layer.cutouts ?? [] { hits += intersections(ring, closed: true) }
      hits.sort()
      for i in stride(from: 0, to: hits.count - 1, by: 2) {
        let entry = max(0, hits[i])
        let exit = hits[i + 1]
        if exit - entry > 0.001 { raw.append(HazardCrossing(kind: kind, entry: entry, exit: exit)) }
      }
    }

    var result: [HazardCrossing] = []
    // Merge overlapping features of the same kind before ordering different kinds together.
    for hit in raw.sorted(by: { $0.entry < $1.entry }) {
      if let idx = result.lastIndex(where: { $0.kind == hit.kind }),
        hit.entry <= (result[idx].exit ?? result[idx].entry) + 0.001
      {
        if let end = hit.exit {
          result[idx] = HazardCrossing(
            kind: hit.kind, entry: result[idx].entry, exit: max(result[idx].exit ?? 0, end))
        }
      } else {
        result.append(hit)
      }
    }
    // A stream centreline inside a mapped water polygon is usually the same crossing.
    let banks = result.filter { $0.kind == .water }
    result.removeAll { mark in
      mark.kind == .stream
        && banks.contains {
          $0.entry <= mark.entry && mark.entry <= ($0.exit ?? $0.entry)
        }
    }
    return result.sorted { lhs, rhs in
      lhs.entry == rhs.entry ? lhs.kind.rawValue < rhs.kind.rawValue : lhs.entry < rhs.entry
    }
  }
}

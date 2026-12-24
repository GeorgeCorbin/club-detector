import CoreLocation
import Foundation

enum Evidence: String, Codable {
  case hops = "Tag hops + impact"
  case tagOnly = "Tag hops only"
  case putt = "Putter pattern change"
  case tap = "Impact only"
}

struct Detection {
  let club: String
  let evidence: Evidence
  let tick: Int
  let score: Double
  let alternative: String?
}

// Each tick is a 96-sample step at 48 kHz. Never infer a shot from wake-up alone.
struct ShotEngine {
  let bag: [String: Signature]
  private(set) var tick = 0
  private(set) var armed: String?
  private var lastMatch = -5000
  private var previous: String?
  private var window = [Peak]()
  private var baseline: Double?
  private var impact: Int?
  private var recentTransient: Int?
  private var score = 0.0
  private var alternative: String?
  private var changedPutter: Signature?
  private var cooldown = 0
  private var carrier = [Peak]()
  init(_ bag: [String: Signature]) { self.bag = bag }

  mutating func feed(_ frame: Frame) -> Detection? {
    tick += 1
    let level = Double(frame.impact)
    let floor = baseline ?? level
    baseline = floor + min(5, level - floor) * 0.01
    guard tick > cooldown else { return nil }
    if level > max(-63, floor + 15) { recentTransient = tick }
    window.append(frame.peak)
    if window.count == 430 {
      let signature = Signature(window, floorDB: -82)
      window.removeFirst(40)
      if let signature {
        // A putter's second code can resemble another club. Keep the pre-impact
        // identity while verifying the new code across overlapping windows.
        if armed == "Putter", let impact, let ref = bag["Putter"],
          abs(signature.rest - ref.rest) < 110, signature.similarity(ref) < 0.65
        {
          if tick - impact >= 380, let changedPutter, signature.similarity(changedPutter) >= 0.75 {
            return emit("Putter", .putt, impact)
          }
          changedPutter = signature
        } else if let match = signature.identify(bag), let reference = bag[match] {
          if armed != match { disarm() }
          if match == previous {
            armed = match
            lastMatch = tick
            score = signature.similarity(reference)
            let next = bag.filter { $0.key != match }.map {
              ($0.key, signature.similarity($0.value))
            }.max { $0.1 < $1.1 }
            alternative = next.flatMap { score - $0.1 < 0.15 ? $0.0 : nil }
          }
          previous = match
        } else {
          disarm()
          previous = nil
        }
      } else {
        previous = nil
      }
    }
    guard let club = armed, let ref = bag[club] else { return nil }
    if tick - lastMatch > 1750 {
      disarm()
      return nil
    }
    if let recentTransient, tick - recentTransient <= 40, tick - lastMatch < 600,
      impact == nil || recentTransient - (impact ?? tick) > 120
    {
      impact = recentTransient
    }
    carrier.append(frame.peak)
    if carrier.count > 235 { carrier.removeFirst(10) }
    if tick % 10 == 0, carrier.count >= 90, let offset = hops(ref.rest) {
      let onset = tick - carrier.count + offset
      if let impact, abs(impact - onset) <= 120 { return emit(club, .hops, impact) }
      return emit(club, .tagOnly, onset)
    }
    if let impact, tick - impact >= 550 { return emit(club, .tap, impact) }
    return nil
  }

  private mutating func disarm() {
    armed = nil
    impact = nil
    changedPutter = nil
    carrier.removeAll(keepingCapacity: true)
  }
  private mutating func emit(_ club: String, _ evidence: Evidence, _ start: Int) -> Detection {
    disarm()
    recentTransient = nil
    previous = nil
    window.removeAll(keepingCapacity: true)
    cooldown = tick + 750
    return Detection(
      club: club, evidence: evidence, tick: start, score: score, alternative: alternative)
  }

  // Require three bursts above a stable post-hit carrier, separated by returns
  // to that carrier. Periods span roughly 60 to 122 ms across observed tags.
  private func hops(_ rest: Double) -> Int? {
    let center = Int(rest) + 1000
    func valid(_ p: Peak) -> Bool { p.1 >= -82 && p.2 >= 11 }
    let base = carrier.filter { valid($0) && abs($0.0 - center) < 120 }.map { $0.0 }.sorted()
    guard base.count >= 36 else { return nil }
    let hz = base[base.count / 2]
    var starts = [Int]()
    var low = 0
    var high = 0
    var first: Int?
    for (i, p) in carrier.enumerated() {
      if valid(p), abs(p.0 - hz) < 95 {
        if first == nil { first = i }
        low += 1
        high = 0
      } else if valid(p), (145...550).contains(p.0 - hz) {
        high += 1
        if high == 4 && low >= 6 {
          starts.append(i - 3)
          low = 0
          if starts.count >= 3 {
            let j = starts.count - 1
            let a = starts[j] - starts[j - 1]
            let b = starts[j - 1] - starts[j - 2]
            if (26...66).contains(a) && abs(a - b) <= 5 { return first }
          }
        }
      } else {
        high = 0
      }
    }
    return nil
  }
}

struct ShotFix: Codable {
  let lat, lon, accuracy: Double
  let timestamp: Date
  init?(_ fix: CLLocation?, at time: Date, near green: CLLocation) {
    guard let fix, CLLocationCoordinate2DIsValid(fix.coordinate),
      (0...25).contains(fix.horizontalAccuracy),
      (-2...15).contains(time.timeIntervalSince(fix.timestamp)),
      fix.distance(from: green) < 2500
    else { return nil }
    lat = fix.coordinate.latitude
    lon = fix.coordinate.longitude
    accuracy = fix.horizontalAccuracy
    timestamp = fix.timestamp
  }
  var location: CLLocation { CLLocation(latitude: lat, longitude: lon) }
}
struct Shot: Identifiable, Codable {
  let id: UUID
  let session: UUID
  let hole: Int
  let time: Date
  let club: String
  let evidence: Evidence
  let fix: ShotFix?
  var accepted: Bool
  func distance(to next: Shot) -> Double? {
    guard accepted, next.accepted, session == next.session, hole == next.hole, time < next.time,
      let fix, let end = next.fix
    else { return nil }
    return end.location.distance(from: fix.location)
  }
}

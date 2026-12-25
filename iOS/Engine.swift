import CoreLocation
import Foundation

enum Evidence: String, Codable {
  case hops = "Tag hops + impact"
  case tagOnly = "Tag hops only"
  case putt = "Putter pattern change"
  case tone = "Tone change + impact"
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
  private var elevatedTicks = 0
  private var toneAfterImpact = false
  private var recentTransient: Int?
  private var score = 0.0
  private var alternative: String?
  private var changedPutter: Signature?
  private var cooldown = 0
  private var carrier = [Peak]()
  private let includeTaps: Bool
  init(_ bag: [String: Signature], includeTaps: Bool = false) {
    self.bag = bag
    self.includeTaps = includeTaps
  }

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
        } else {
          let ranked = signature.rankedCandidates(in: bag)
          guard let first = ranked.first, first.score >= 0.75,
            first.score - (ranked.dropFirst().first?.score ?? 0) > 0.09
          else {
            disarm()
            previous = nil
            return nil
          }
          if armed != first.club { disarm() }
          if first.club == previous {
            armed = first.club
            lastMatch = tick
            score = first.score
            alternative = ranked.dropFirst().first.flatMap {
              score < Signature.highConfidenceFloor
                || score - $0.score < Signature.highConfidenceGap ? $0.club : nil
            }
          }
          previous = first.club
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
      elevatedTicks = 0
      toneAfterImpact = false
    }
    if let impact, tick - impact <= 200 {
      let (frequency, db, snr) = frame.peak
      if abs(frequency - Int(ref.rest) - 1000) < 140, db >= -82, snr >= 11 {
        elevatedTicks += 1
        if elevatedTicks >= 80 { toneAfterImpact = true }
      }
    }
    carrier.append(frame.peak)
    if carrier.count > 235 { carrier.removeFirst(10) }
    if tick % 10 == 0, carrier.count >= 90, let offset = hops(ref.rest) {
      let onset = tick - carrier.count + offset
      if let impact, abs(impact - onset) <= 120 { return emit(club, .hops, impact) }
      return emit(club, .tagOnly, onset)
    }
    if let impact, tick - impact >= 550 {
      if toneAfterImpact { return emit(club, .tone, impact) }
      if includeTaps { return emit(club, .tap, impact) }
      self.impact = nil
      changedPutter = nil
    }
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

struct ShotFix: Codable, Equatable {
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
enum ShotRole: String, Codable, CaseIterable {
  case full = "Full swing"
  case chip = "Chip"
  case putt = "Putt"
}

enum BallStatus: String, Codable, CaseIterable {
  case provisional = "Provisional"
  case used = "Provisional in play"
  case abandoned = "Provisional abandoned"
}

struct LoggedShot: Codable, Identifiable, Equatable {
  var id = UUID()
  var holeNumber: Int
  var club: String
  var lat: Double?
  var lon: Double?
  var timestamp: Date = Date()
  var penalty: Bool = false
  var recovery: Bool = false

  var session: UUID?
  var accuracy: Double?
  var fixTimestamp: Date?
  var evidence: Evidence?
  var matchScore: Double?
  // Optional additions keep pre-archive sensor logs decodable.
  var role: ShotRole?
  var penalties: Int?
  var excludedFromDistance: Bool?
  var endpoint: ShotFix?
  var startLie: String?
  var afterDrop: Bool?
  var ballStatus: BallStatus?
  var counts: Bool { ballStatus != .provisional && ballStatus != .abandoned }

  var penaltyStrokes: Int { max(0, penalties ?? (penalty ? 1 : 0)) }
  var isPutt: Bool {
    if let role { return role == .putt }
    if let startLie { return startLie == "green" }
    return club == "Putter"
  }
  var isChip: Bool {
    if let role { return role == .chip }
    return club == "Putter" && !isPutt
  }
  var eligibleForDistance: Bool {
    counts && penaltyStrokes == 0 && !recovery && !isPutt && role != .chip && club != "Putter"
      && excludedFromDistance != true
  }

  var markedDistance: Double? {
    guard let endpoint, let location, endpoint.timestamp >= timestamp else { return nil }
    return endpoint.location.distance(from: location)
  }

  var location: CLLocation? {
    guard let lat, let lon else { return nil }
    return CLLocation(latitude: lat, longitude: lon)
  }

  func distance(to next: LoggedShot) -> Double? {
    guard session == next.session, holeNumber == next.holeNumber, timestamp < next.timestamp,
      let location, let end = next.location
    else { return nil }
    return end.distance(from: location)
  }
}

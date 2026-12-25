import Foundation

// Distances in an interchange snapshot are yards. Live GPS and the strategy engine use metres.
struct GolfHistory: Codable {
  let version: Int
  let clubs: [Equipment]
  let rounds: [PlayRound]
  let windows: [PublishedWindow]
  static let empty = GolfHistory(version: 1, clubs: [], rounds: [], windows: [])
  enum Invalid: Error { case incompatible, invalidClub, invalidRound, invalidHole, invalidShot }

  static func read(_ data: Data) throws -> Self {
    guard data.count <= 64 * 1024 * 1024 else { throw Invalid.incompatible }
    let file = try JSONDecoder().decode(Self.self, from: data)
    guard file.version == 1, !file.rounds.isEmpty else { throw Invalid.incompatible }
    func valid(_ p: [Double]?) -> Bool {
      guard let p else { return true }
      return p.count == 2 && (-90...90).contains(p[0]) && (-180...180).contains(p[1])
    }
    let equipment = Set(file.clubs.map(\.id))
    guard equipment.count == file.clubs.count,
      file.clubs.allSatisfy({ c in
        !c.id.isEmpty && !c.name.isEmpty
          && [c.smart, c.low, c.high, c.longest].compactMap { $0 }.allSatisfy {
            (0...2000).contains($0)
          }
      })
    else { throw Invalid.invalidClub }
    guard Set(file.rounds.map(\.id)).count == file.rounds.count,
      file.windows.allSatisfy({
        $0.count > 0 && $0.approachHits >= 0 && $0.approachHits <= $0.approachAttempts
      })
    else { throw Invalid.invalidRound }
    for r in file.rounds {
      guard !r.id.isEmpty, !r.course.isEmpty, !r.courseID.isEmpty,
        (0...4_102_444_800).contains(r.time),
        (1...36).contains(r.holes.count), Set(r.holes.map(\.number)).count == r.holes.count
      else { throw Invalid.invalidRound }
      for h in r.holes {
        guard (1...36).contains(h.number), (1...10).contains(h.par), (1...100).contains(h.score),
          valid(h.pin), valid(h.green), Set(h.shots.map(\.number)).count == h.shots.count,
          h.shots.count <= 100
        else { throw Invalid.invalidHole }
        for s in h.shots {
          guard (0...100).contains(s.penalties), (0...500).contains(s.number),
            valid(s.start), valid(s.end), s.clubID.map(equipment.contains) ?? true,
            [s.yards, s.sampleYards, s.toGreen, s.remaining].compactMap({ $0 }).allSatisfy({
              (0...3000).contains($0)
            }),
            s.sg.map({ abs($0) < 100 }) ?? true
          else { throw Invalid.invalidShot }
        }
        guard h.putts == h.shots.filter({ $0.skill == .putting }).count,
          h.score == h.shots.reduce(0, { $0 + 1 + $1.penalties })
        else { throw Invalid.invalidHole }
      }
      guard r.score == r.holes.map(\.score).reduce(0, +), r.par == r.holes.map(\.par).reduce(0, +)
      else { throw Invalid.invalidRound }
    }
    return file
  }
}
struct Equipment: Codable, Identifiable {
  let id, name: String
  let make, model: String?
  let retired: Bool
  let smart, low, high, longest, sg: Double?
  let sgCount: Int?
  let bias: Double?
}
struct PublishedWindow: Codable {
  let count, approachHits, approachAttempts: Int
  let goal: Double?
  var roundIDs: [String]? = nil
}
enum Skill: String, Codable, CaseIterable {
  case driving, approach, short, putting
  var label: String { self == .short ? "Short game" : rawValue.capitalized }
}
struct PlayRound: Codable, Identifiable {
  let id, courseID, course: String
  let time: Double
  let excluded: Bool
  let score, par: Int
  let holes: [PlayHole]
  var date: Date { Date(timeIntervalSince1970: time) }
  var shots: [PlayShot] { holes.flatMap(\.shots) }
  var relative: Int { score - par }
  var totalSG: Double? {
    guard !shots.isEmpty, shots.allSatisfy({ $0.sg != nil }) else { return nil }
    return shots.compactMap(\.sg).reduce(0, +)
  }
}
struct PlayHole: Codable, Identifiable {
  let number, par, score, putts: Int
  let gir, fairway, upDown: Bool?
  let pin, green: [Double]?
  let shots: [PlayShot]
  var id: Int { number }
  var relative: Int { score - par }
}
struct PlayShot: Codable, Identifiable {
  let number: Int
  let clubID: String?
  let club: String
  let penalties: Int
  let recovery: Bool
  let skill: Skill?
  let subskill, lie, endLie: String?
  let yards: Double?
  let start, end: [Double]?
  let sg: Double?
  let included: Bool?
  let sampleSG, sampleYards, toGreen, remaining: Double?
  var time: Double? = nil
  var id: Int { number }
  var isSand: Bool { skill == .short && lie == "sand" }
  var category: String? { skill == .short ? (isSand ? "Sand" : "Chip") : skill?.label }
}
struct Rate {
  let hits, total: Int
  init(_ values: [Bool?]) {
    let known = values.compactMap { $0 }
    hits = known.filter { $0 }.count
    total = known.count
  }
  init(_ hits: Int, _ total: Int) {
    self.hits = hits
    self.total = total
  }
  var percent: Double? { total > 0 ? 100 * Double(hits) / Double(total) : nil }
}
struct DistanceProfile {
  let count: Int
  let low, median, high, longest: Double
  init?(_ values: [Double]) {
    let sorted = values.filter { $0.isFinite && $0 > 0 && $0 < 650 }.sorted()
    guard let last = sorted.last else { return nil }
    func quantile(_ p: Double) -> Double {
      let index = Double(sorted.count - 1) * p
      let i = Int(index)
      return sorted[i] + (sorted[min(i + 1, sorted.count - 1)] - sorted[i]) * (index - Double(i))
    }
    count = sorted.count
    median = quantile(0.5)
    low = quantile(0.25)
    high = quantile(0.75)
    longest = last
  }
}
struct ClubPerformance: Identifiable {
  let equipment: Equipment
  let uses: [PlayShot]
  var id: String { equipment.id }
  var measured: DistanceProfile? {
    DistanceProfile(uses.filter { $0.included == true }.compactMap(\.sampleYards))
  }
  var gainPerShot: Double? { uses.compactMap(\.sg).mean }

  // Windows are per piece of equipment. Missing measurements cannot consume
  // a place in a distance window. Performance uses recorded event SG.
  func measured(last count: Int) -> DistanceProfile? {
    let values = uses.compactMap { s -> Double? in
      guard s.included == true, let y = s.sampleYards, y > 0, y < 650 else { return nil }
      return y
    }
    return DistanceProfile(Array(values.prefix(count > 0 ? count : values.count)))
  }

  func performance(last count: Int) -> (mean: Double?, count: Int) {
    let values = uses.compactMap(\.sg)
    let recent = Array(values.prefix(count > 0 ? count : values.count))
    return (recent.mean, recent.count)
  }
}
extension Array where Element == Double {
  var mean: Double? { isEmpty ? nil : reduce(0, +) / Double(count) }
}
struct FacetReport: Identifiable {
  var id: Skill { skill }
  let skill: Skill
  let events: [PlayShot]
  let gain: Double
  var byClub: [String: [PlayShot]] { Dictionary(grouping: events, by: { $0.club }) }
  var byLie: [String: [PlayShot]] { Dictionary(grouping: events, by: { $0.lie ?? "Unknown" }) }
}
struct CoursePerformance: Identifiable {
  let id, name: String
  let rounds: [PlayRound]
  var best18: Int? { rounds.filter { $0.holes.count == 18 }.map(\.score).min() }
  var averageRelative: Double? {
    rounds.filter { !$0.holes.isEmpty }.map { Double($0.relative) * 18 / Double($0.holes.count) }
      .mean
  }
  var byHole: [(number: Int, count: Int, over: Double)] {
    Dictionary(grouping: rounds.flatMap(\.holes), by: { $0.number }).map { number, holes in
      (number, holes.count, holes.map { Double($0.relative) }.mean ?? 0)
    }.sorted { $0.0 < $1.0 }
  }
}

struct PlayerReport {
  let rounds: [PlayRound]
  let holes: [PlayHole]
  let shots: [PlayShot]
  let facets: [FacetReport]
  let gainShots: [PlayShot]
  let recoveries: [PlayShot]
  let gross, putts, penalties: Int
  let gir, fairways, saves: Rate
  let threePutts: Int
  let sgHoles: Int
  let published: PublishedWindow?
  var equivalent: Double { Double(holes.count) / 18 }
  var scoring: Double? { equivalent > 0 ? Double(gross) / equivalent : nil }
  var putting: Double? { equivalent > 0 ? Double(putts) / equivalent : nil }
  var recoveryGain: Double { recoveries.compactMap(\.sg).reduce(0, +) }
  var gain: Double { facets.map(\.gain).reduce(0, +) }
  func per18(_ value: Double) -> Double? { sgHoles > 0 ? value * 18 / Double(sgHoles) : nil }
  var focus: FacetReport? {
    facets.filter { !$0.events.isEmpty && $0.gain < 0 }.min { $0.gain < $1.gain }
  }
  var best18: PlayRound? { rounds.filter { $0.holes.count == 18 }.min { $0.score < $1.score } }
  var threePuttRate: Double? {
    let n = holes.filter { $0.putts > 0 }.count
    return n > 0 ? 18 * Double(threePutts) / Double(n) : nil
  }
  var distribution: [Int] {
    (-2...3).map { bucket in holes.filter { max(-2, min(3, $0.relative)) == bucket }.count }
  }
  var bouncedBack: Rate {
    var results = [Bool?]()
    for r in rounds {
      for (a, b) in zip(r.holes, r.holes.dropFirst())
      where a.relative >= 2 && a.number + 1 == b.number {
        results.append(b.relative <= 1)
      }
    }
    return Rate(results)
  }
  var courses: [CoursePerformance] {
    Dictionary(grouping: rounds, by: { $0.courseID }).map { id, rs in
      CoursePerformance(id: id, name: rs[0].course, rounds: rs)
    }.sorted {
      $0.rounds.count == $1.rounds.count ? $0.name < $1.name : $0.rounds.count > $1.rounds.count
    }
  }

  // Filter at round scope before selecting a rolling window. Scores and shot SG
  // have different denominators. A local score without SG never dilutes a gain.
  init(_ archive: [PlayRound], limit: Int? = nil, windows: [PublishedWindow] = []) {
    let eligible = archive.filter { !$0.excluded && !$0.holes.isEmpty }.sorted { $0.time > $1.time }
    let selected = Array(eligible.prefix(max(0, limit ?? eligible.count)))
    rounds = selected
    let ids = Set(selected.map(\.id))
    published = windows.first { $0.count == selected.count && Set($0.roundIDs ?? []) == ids }
    let played = selected.flatMap(\.holes)
    holes = played
    gross = played.map(\.score).reduce(0, +)
    putts = played.map(\.putts).reduce(0, +)
    let events = played.flatMap(\.shots)
    shots = events
    penalties = events.map(\.penalties).reduce(0, +)
    gir = Rate(played.map(\.gir))
    fairways = Rate(played.map(\.fairway))
    saves = Rate(played.map(\.upDown))
    threePutts = played.filter { $0.putts >= 3 }.count
    let complete = played.filter {
      !$0.shots.isEmpty && $0.shots.allSatisfy { $0.sg != nil && $0.skill != nil }
    }
    sgHoles = complete.count
    let all = complete.flatMap(\.shots)
    recoveries = all.filter(\.recovery)
    let scoringEvents = all.filter { !$0.recovery }
    gainShots = scoringEvents
    facets = Skill.allCases.map { skill in
      let samples = scoringEvents.filter { $0.skill == skill }
      return FacetReport(skill: skill, events: samples, gain: samples.compactMap(\.sg).reduce(0, +))
    }
  }
}
extension GolfHistory {
  var profiles: [ClubPerformance] {
    // An export may arrive unordered. If any timestamp is missing within a
    // round, preserve play order for the whole round instead of inventing times.
    let newestFirst = rounds.filter { !$0.excluded }.sorted { $0.time > $1.time }.flatMap {
      round -> [PlayShot] in
      let shots = Array(round.shots.reversed())
      guard shots.allSatisfy({ $0.time != nil }) else { return shots }
      return shots.sorted { ($0.time ?? 0) > ($1.time ?? 0) }
    }
    let uses = Dictionary(grouping: newestFirst, by: { $0.clubID })
    return clubs.map { ClubPerformance(equipment: $0, uses: uses[$0.id] ?? []) }.sorted {
      if $0.equipment.retired != $1.equipment.retired { return !$0.equipment.retired }
      return ($0.equipment.smart ?? 0) > ($1.equipment.smart ?? 0)
    }
  }
}

struct GoalProgress {
  let before: PlayerReport
  let after: PlayerReport
  let scoreTarget: Int

  init(rounds: [PlayRound], since date: Date, target: Int) {
    before = PlayerReport(rounds.filter { $0.date < date }, limit: 5)
    after = PlayerReport(rounds.filter { $0.date >= date }, limit: 5)
    scoreTarget = target
  }

  var gap: Double? { after.scoring.map { $0 - Double(scoreTarget) } }
  var improvement: Double? {
    guard let start = before.scoring, let now = after.scoring else { return nil }
    return start - now
  }
  func gain(_ skill: Skill, in report: PlayerReport) -> Double? {
    guard let facet = report.facets.first(where: { $0.skill == skill }), !facet.events.isEmpty
    else { return nil }
    return report.per18(facet.gain)
  }
}

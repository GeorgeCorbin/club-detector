import Foundation

// Offset from the intended line to the recorded target. Positive lateral is
// right looking down the shot. Positive depth is beyond the target.
struct Miss {
  let lateral, depth: Double
  var proximity: Double { hypot(lateral, depth) }
  init?(start: [Double]?, target: [Double]?, end: [Double]?) {
    guard let a = start, let b = target, let c = end, a.count == 2, b.count == 2, c.count == 2
    else { return nil }
    let y = 111132 / 0.9144
    let x = 111320 * cos(b[0] * .pi / 180) / 0.9144
    let dx = (b[1] - a[1]) * x
    let dy = (b[0] - a[0]) * y
    let n = hypot(dx, dy)
    guard n > 1, n < 1000 else { return nil }
    let u = (c[1] - b[1]) * x
    let v = (c[0] - b[0]) * y
    lateral = (u * dy - v * dx) / n
    depth = (u * dx + v * dy) / n
  }
}

struct ShotSample {
  let shot: PlayShot
  let miss: Miss?
  let holed: Bool
  let holeNumber: Int
  var proximity: Double? { holed ? 0 : miss?.proximity }
}
struct ShotBand: Identifiable {
  let id: String
  let samples: [ShotSample]
  var gain: Double? { samples.compactMap { $0.shot.sg }.mean }
  var green: Rate {
    Rate(
      samples.map { sample in
        sample.holed ? true : sample.shot.endLie.map { $0 == "green" }
      })
  }
  var holed: Rate { Rate(samples.map { $0.holed }) }
  var proximity: Double? { samples.compactMap(\.proximity).mean }
}
extension PlayerReport {
  func samples(for skill: Skill) -> [ShotSample] {
    holes.filter { !$0.shots.isEmpty && $0.shots.allSatisfy { $0.sg != nil && $0.skill != nil } }
      .flatMap { h -> [ShotSample] in
        let target = h.pin ?? h.green
        return h.shots.compactMap { s in
          guard !s.recovery, s.skill == skill else { return nil }
          return ShotSample(
            shot: s, miss: Miss(start: s.start, target: target, end: s.end),
            holed: s.number == h.shots.last?.number
              && h.shots.count + h.shots.map(\.penalties).reduce(0, +) == h.score && s.sg != nil,
            holeNumber: h.number)
        }
      }
  }
  func bands(for skill: Skill) -> [ShotBand] {
    let values = samples(for: skill)
    if skill == .short || skill == .driving {
      let groups = Dictionary(grouping: values) {
        skill == .driving ? $0.shot.club : ($0.shot.lie ?? "Unknown").capitalized
      }
      return groups.map { ShotBand(id: $0.key, samples: $0.value) }.sorted {
        $0.samples.count > $1.samples.count
      }
    }
    let putts = skill == .putting
    let boundaries: [Double] =
      putts ? [0, 3, 6, 10, 20, 40] : [0, 75, 100, 125, 150, 175, 200, 225]
    let groups = Dictionary(grouping: values) { s -> Int in
      guard let d = putts ? s.shot.yards.map({ $0 * 3 }) : s.shot.toGreen else { return -1 }
      return boundaries.lastIndex(where: { $0 <= d }) ?? -1
    }
    return groups.keys.sorted().map { i in
      let label: String
      if i < 0 {
        label = "Unknown"
      } else if i == boundaries.count - 1 {
        label = "\(Int(boundaries[i]))+"
      } else {
        label = "\(Int(boundaries[i]))–<\(Int(boundaries[i+1]))"
      }
      return ShotBand(id: label, samples: groups[i] ?? [])
    }
  }
  var streak: Int {
    var best = 0
    for round in rounds {
      var n = 0
      var prior = 0
      for hole in round.holes {
        if hole.number != prior + 1 { n = 0 }
        n = hole.relative <= 0 ? n + 1 : 0
        prior = hole.number
        best = max(best, n)
      }
    }
    return best
  }
}

// A personal expected-strokes curve, distinct from provider SG. Learn the
// remaining gross score by lie and distance. Pool adjacent decreasing bins
// using sample weights. Store support and refuse to extrapolate outside it.
struct PersonalBaseline {
  struct Point {
    let distance, strokes: Double
    let count: Int
  }
  let curves: [String: [Point]]
  static func fitted(_ values: [(distance: Double, strokes: Double)], minCount: Int = 12) -> [Point]
  {
    let sorted = values.filter {
      $0.distance > 0 && $0.distance.isFinite && $0.strokes.isFinite && $0.strokes >= 1
    }.sorted { $0.distance < $1.distance }
    let size = max(1, minCount)
    guard sorted.count >= size else { return [] }
    var result = [Point]()
    var i = 0
    while i < sorted.count {
      var j = min(sorted.count, i + size)
      while j < sorted.count && sorted[j - 1].distance == sorted[j].distance { j += 1 }
      if sorted.count - j < size { j = sorted.count }
      let range = sorted[i..<j]
      // Preserve exact support when all samples share the same start. A
      // rounded mean can lie one ULP outside a single-point distance range.
      let distance =
        sorted[i].distance == sorted[j - 1].distance
        ? sorted[i].distance : range.map(\.distance).mean!
      var current = Point(
        distance: distance, strokes: range.map(\.strokes).mean!,
        count: range.count)
      while let previous = result.last, previous.strokes > current.strokes {
        result.removeLast()
        let n = previous.count + current.count
        let weight = Double(previous.count) / Double(n)
        current = Point(
          distance: weight * previous.distance + (1 - weight) * current.distance,
          strokes: weight * previous.strokes + (1 - weight) * current.strokes, count: n)
      }
      result.append(current)
      i = j
    }
    return result
  }
  struct Observation {
    let lie: String
    let yards, strokes: Double
    var band: String {
      let limits: [Double] =
        lie == "green" ? [1, 3, 6, 10, 20] : [25, 50, 100, 150, 200, 300, 400]
      return lie + "." + String(limits.firstIndex { yards < $0 } ?? limits.count)
    }
  }

  static func observations(_ rounds: [PlayRound]) -> [Observation] {
    var result = [Observation]()
    for hole in rounds.filter({ !$0.excluded }).flatMap(\.holes) {
      guard let pin = hole.pin, pin.count == 2,
        hole.shots.reduce(0, { $0 + 1 + $1.penalties }) == hole.score
      else { continue }
      var left = 0
      for s in hole.shots.reversed() {
        left += 1 + s.penalties
        guard let lie = s.lie, let start = s.start, start.count == 2 else { continue }
        let yards =
          hypot(
            (pin[0] - start[0]) * 111132,
            (pin[1] - start[1]) * 111320 * cos(pin[0] * .pi / 180)) / 0.9144
        guard yards > 0 && yards < 800 else { continue }
        result.append(Observation(lie: lie, yards: yards, strokes: Double(left)))
      }
    }
    return result
  }
  init(rounds: [PlayRound]) {
    curves = Dictionary(grouping: Self.observations(rounds), by: \.lie).mapValues {
      Self.fitted($0.map { ($0.yards, $0.strokes) })
    }
  }
  func expected(lie: String, yards: Double) -> Double? {
    guard let line = curves[lie], let first = line.first, let last = line.last,
      yards >= first.distance, yards <= last.distance
    else { return nil }
    guard let index = line.firstIndex(where: { $0.distance >= yards }), index > 0 else {
      return first.strokes
    }
    let a = line[index - 1]
    let b = line[index]
    return a.strokes + (b.strokes - a.strokes) * (yards - a.distance) / (b.distance - a.distance)
  }
  func gain(from: (lie: String, yards: Double), to: (lie: String, yards: Double)?, penalties: Int)
    -> Double?
  {
    guard penalties >= 0, let a = expected(lie: from.lie, yards: from.yards) else { return nil }
    var end = 0.0
    if let to {
      guard let b = expected(lie: to.lie, yards: to.yards) else { return nil }
      end = b
    }
    return a - end - 1 - Double(penalties)
  }
}

extension PersonalBaseline {
  // Never substitute an OSM center for the player's saved pin, or guess
  // a lie from the club. Only compare complete, reconciled native hole logs.
  func comparison(_ hole: PlayHole) -> [(number: Int, gain: Double)] {
    guard let pin = hole.pin, pin.count == 2,
      hole.score > 0, hole.shots.reduce(0, { $0 + 1 + $1.penalties }) == hole.score,
      hole.shots.filter({ $0.skill == .putting }).count == hole.putts
    else { return [] }
    func state(_ s: PlayShot) -> (String, Double)? {
      guard let lie = s.lie, let p = s.start, p.count == 2 else { return nil }
      let yards =
        hypot((pin[0] - p[0]) * 111132, (pin[1] - p[1]) * 111320 * cos(pin[0] * .pi / 180)) / 0.9144
      return (lie, yards)
    }
    var result = [(Int, Double)]()
    for i in hole.shots.indices {
      let shot = hole.shots[i]
      guard let start = state(shot), let end = shot.end, end.count == 2 else { continue }
      var finish: (String, Double)?
      if i + 1 < hole.shots.count {
        let next = hole.shots[i + 1]
        guard next.start == end, let position = state(next) else { continue }
        finish = position
      } else {
        // A manually recorded finish must be near the saved cup.
        let distance = hypot(
          (pin[0] - end[0]) * 111132, (pin[1] - end[1]) * 111320 * cos(pin[0] * .pi / 180))
        guard distance <= 5 else { continue }
      }
      if let value = gain(from: start, to: finish, penalties: shot.penalties) {
        result.append((shot.number, value))
      }
    }
    return result
  }
}

extension PlayRound {
  // Deliberately excludes GPS, shot-level data, account details and equipment.
  func scoreText(tee: String? = nil) -> String {
    let known = holes.filter { $0.score > 0 }
    var lines = [course, date.formatted(date: .abbreviated, time: .omitted)]
    if let tee { lines.append(tee + " tees") }
    for h in known {
      lines.append("Hole \(h.number)    \(h.score) strokes    \(h.putts) putts    Par \(h.par)")
    }
    lines.append(
      "Gross \(known.map(\.score).reduce(0,+))    Par \(known.map(\.par).reduce(0,+))    \(known.count) scored holes"
    )
    return lines.joined(separator: "\n")
  }
}

// Score predictions once on a strictly later set. Keep published SG out of
// training and out of the target. It is only a descriptive cross-check below.
struct ModelCheck {
  struct Errors {
    var total = 0
    var predicted = 0
    var absolute = 0.0, squares = 0.0, signed = 0.0
    var lieAbsolute = 0.0, bandAbsolute = 0.0
    var mae: Double? { predicted == 0 ? nil : absolute / Double(predicted) }
    var rmse: Double? { predicted == 0 ? nil : sqrt(squares / Double(predicted)) }
    var bias: Double? { predicted == 0 ? nil : signed / Double(predicted) }
    var byLie: Double? { predicted == 0 ? nil : lieAbsolute / Double(predicted) }
    var byBand: Double? { predicted == 0 ? nil : bandAbsolute / Double(predicted) }
    mutating func merge(_ other: Errors) {
      total += other.total
      predicted += other.predicted
      absolute += other.absolute
      squares += other.squares
      signed += other.signed
      lieAbsolute += other.lieAbsolute
      bandAbsolute += other.bandAbsolute
    }
    mutating func add(_ actual: Double, _ estimate: Double?, lie: Double?, band: Double?) {
      total += 1
      guard let estimate, let lie else { return }
      predicted += 1
      let error = estimate - actual
      absolute += abs(error)
      squares += error * error
      signed += error
      lieAbsolute += abs(lie - actual)
      bandAbsolute += abs((band ?? lie) - actual)
    }
  }

  let trainingCount, testCount, testShots, matchedSG: Int
  let firstTest, lastTest: Date
  let trainSamples: [String: Int]
  let correlation: Double?
  var overall = Errors()
  var lies = [String: Errors]()
  struct WalkForward {
    var error = Errors()
    var rounds = 0, days = 0, improved = 0
  }
  // Expanding validation only inside the earlier training period. Freeze
  // each day's fit before evaluating that entire day. Never reuse the holdout.
  static func walkForward(_ rounds: [PlayRound], before: Date, minimum: Int = 10) -> WalkForward {
    var report = WalkForward()
    let eligible = rounds.filter {
      !$0.excluded && floor($0.time / 86400) < floor(before.timeIntervalSince1970 / 86400)
    }
    let days = Dictionary(grouping: eligible) { floor($0.time / 86400) }
    var prior = [PlayRound]()
    for day in days.keys.sorted() {
      let next = days[day]!
      if prior.count >= minimum, let result = ModelCheck(rounds: prior + next, holdout: next.count)
      {
        report.error.merge(result.overall)
        report.rounds += next.count
        report.days += 1
        report.improved += result.roundsBetter
      }
      prior += next
    }
    return report
  }
  var roundsBetter = 0
  var roundsCompared = 0

  init?(rounds: [PlayRound], holdout: Int = 10) {
    let eligible = rounds.filter { !$0.excluded }.sorted { $0.time < $1.time }
    guard holdout > 0, eligible.count > holdout else { return nil }
    // Never split rounds sharing a UTC calendar date.
    let cutoff = floor(eligible[eligible.count - holdout].time / 86400) * 86400
    let training = eligible.filter { $0.time < cutoff }
    let test = eligible.filter { $0.time >= cutoff }
    guard !training.isEmpty else { return nil }
    trainingCount = training.count
    testCount = test.count
    firstTest = test.first!.date
    lastTest = test.last!.date
    testShots = test.reduce(0) { $0 + $1.shots.count }
    let model = PersonalBaseline(rounds: training)
    let samples = PersonalBaseline.observations(training)
    let groups = Dictionary(grouping: samples, by: \.lie)
    trainSamples = groups.mapValues(\.count)
    let means = groups.compactMapValues { $0.map(\.strokes).mean }
    let bands = Dictionary(grouping: samples, by: \.band).compactMapValues {
      $0.count >= 12 ? $0.map(\.strokes).mean : nil
    }
    var pairs = [(Double, Double)]()
    for round in test {
      var check = Errors()
      for o in PersonalBaseline.observations([round]) {
        let expected = model.expected(lie: o.lie, yards: o.yards)
        let mean = means[o.lie]
        let band = bands[o.band]
        overall.add(o.strokes, expected, lie: mean, band: band)
        lies[o.lie, default: Errors()].add(o.strokes, expected, lie: mean, band: band)
        check.add(o.strokes, expected, lie: mean, band: band)
      }
      if check.predicted > 0 {
        roundsCompared += 1
        if check.absolute < check.bandAbsolute { roundsBetter += 1 }
      }
      for h in round.holes {
        for item in model.comparison(h) {
          if let sg = h.shots.first(where: { $0.number == item.number })?.sg {
            pairs.append((item.gain, sg))
          }
        }
      }
    }
    matchedSG = pairs.count
    if let x = pairs.map(\.0).mean, let y = pairs.map(\.1).mean {
      var xx = 0.0
      var yy = 0.0
      var xy = 0.0
      for (a, b) in pairs {
        xx += (a - x) * (a - x)
        yy += (b - y) * (b - y)
        xy += (a - x) * (b - y)
      }
      correlation = xx * yy > 0 ? xy / sqrt(xx * yy) : nil
    } else {
      correlation = nil
    }
  }
}

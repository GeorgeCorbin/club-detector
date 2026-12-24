import Foundation

typealias Peak = (Int, Int, Int)

struct ClubCandidate: Equatable, Identifiable {
  let club: String
  let score: Double
  var id: String { club }
}

enum AcousticClassification: Equatable {
  case highConfidence(club: String, score: Double)
  case uncertain(first: ClubCandidate, second: ClubCandidate)
  case unrecognised(bestScore: Double)
}

enum RegistrationCheck: Equatable {
  case accepted(Signature)
  case outlier(index: Int)
  case conflict(existingClub: String, score: Double)
}

struct Signature: Codable, Equatable {
  let shape: [Double]
  let rest: Double

  static let highConfidenceFloor = 0.85
  static let highConfidenceGap = 0.15
  static let recognitionFloor = 0.70
  static let registrationConsistencyFloor = 0.78
  static let registrationConflictFloor = 0.75

  init(shape: [Double], rest: Double) {
    self.shape = Self.normalized(shape)
    self.rest = rest
  }

  static func normalized(_ data: [Double]) -> [Double] {
    guard !data.isEmpty else { return [] }
    let mean = data.reduce(0, +) / Double(data.count)
    let centered = data.map { $0 - mean }
    let size = sqrt(centered.reduce(0) { $0 + $1 * $1 })
    return centered.map { $0 / max(1e-9, size) }
  }

  init?(_ peaks: [Peak], floorDB: Int = -65) {
    guard peaks.count == 430 else { return nil }
    let values = peaks.map { (h, d, s) -> Double in
      (17100...18600).contains(h) && d >= floorDB && s >= 11 ? Double(h) : 0
    }
    let good = values.filter { $0 > 0 }.sorted()
    guard good.count >= 350 else { return nil }
    let hz = good[good.count / 2]
    let cycles = (0..<5).map { n in
      Self.normalized(values[(n * 86)..<(n * 86 + 86)].map { $0 == 0 ? hz : $0 })
    }
    var average = [Double](repeating: 0, count: 86)
    for cycle in cycles {
      for i in 0..<86 { average[i] += cycle[i] / 5 }
    }
    // A steady tone and random noise must not register as a repeating tag.
    let coherence = average.reduce(0) { $0 + $1 * $1 }
    guard coherence > 0.53, good[good.count - 10] - good[10] >= 240 else { return nil }
    var median = [Double]()
    for i in 0..<86 { median.append(cycles.map { $0[i] }.sorted()[2]) }
    rest = hz
    shape = Self.normalized(median)
  }

  func bestAlignment(to other: Signature) -> (shift: Int, score: Double) {
    guard shape.count == 86, other.shape.count == 86 else { return (0, 0) }
    var bestShift = 0
    var bestScore = -1.0
    for shift in 0..<86 {
      var sum = 0.0
      for i in 0..<86 {
        sum += shape[i] * other.shape[(i + shift) % 86]
      }
      if sum > bestScore {
        bestScore = sum
        bestShift = shift
      }
    }
    // Older registrations were stored with norms below one.
    let energy = shape.reduce(0) { $0 + $1 * $1 } * other.shape.reduce(0) { $0 + $1 * $1 }
    return (bestShift, min(1, max(0, bestScore) / max(1e-9, sqrt(energy))))
  }

  func similarity(_ other: Signature) -> Double {
    guard abs(rest - other.rest) <= 110 else { return 0 }
    return bestAlignment(to: other).score
  }

  func rankedCandidates(in bag: [String: Signature]) -> [ClubCandidate] {
    bag.map { ClubCandidate(club: $0.key, score: similarity($0.value)) }
      .sorted {
        if abs($0.score - $1.score) > 1e-6 { return $0.score > $1.score }
        return $0.club < $1.club
      }
  }

  func classify(in bag: [String: Signature]) -> AcousticClassification {
    let ranked = rankedCandidates(in: bag)
    guard let first = ranked.first, first.score >= Self.recognitionFloor else {
      return .unrecognised(bestScore: ranked.first?.score ?? 0)
    }
    let secondScore = ranked.dropFirst().first?.score ?? 0
    if first.score >= Self.highConfidenceFloor
      && (first.score - secondScore) >= Self.highConfidenceGap
    {
      return .highConfidence(club: first.club, score: first.score)
    }
    if let second = ranked.dropFirst().first {
      return .uncertain(first: first, second: second)
    }
    return .highConfidence(club: first.club, score: first.score)
  }

  // Preserves Replay CLI threshold behavior while supporting bag identification.
  func identify(_ bag: [String: Signature]) -> String? {
    let sorted = rankedCandidates(in: bag)
    guard let top = sorted.first,
      top.score >= 0.75,
      top.score - (sorted.dropFirst().first?.score ?? 0) > 0.09
    else { return nil }
    return top.club
  }

  static func evaluateRegistration(
    samples: [Signature],
    club: String,
    existingBag: [String: Signature]
  ) -> RegistrationCheck {
    precondition(samples.count == 3)
    let s01 = samples[0].similarity(samples[1])
    let s12 = samples[1].similarity(samples[2])
    let s02 = samples[0].similarity(samples[2])

    if min(s01, min(s12, s02)) < registrationConsistencyFloor {
      let totals = [s01 + s02, s01 + s12, s02 + s12]
      let outlier = totals.enumerated().min(by: { $0.element < $1.element })?.offset ?? 2
      return .outlier(index: outlier)
    }

    let anchor = samples[0]
    let shift1 = anchor.bestAlignment(to: samples[1]).shift
    let shift2 = anchor.bestAlignment(to: samples[2]).shift
    var combined = [Double](repeating: 0, count: 86)
    for i in 0..<86 {
      let vals = [
        anchor.shape[i],
        samples[1].shape[(i + shift1) % 86],
        samples[2].shape[(i + shift2) % 86],
      ].sorted()
      combined[i] = vals[1]
    }
    let medianRest = [samples[0].rest, samples[1].rest, samples[2].rest].sorted()[1]
    let consensus = Signature(shape: combined, rest: medianRest)

    let conflicts =
      existingBag
      .filter { $0.key != club }
      .map { ($0.key, consensus.similarity($0.value)) }
      .sorted { $0.1 > $1.1 }
    if let topConflict = conflicts.first, topConflict.1 >= registrationConflictFloor {
      return .conflict(existingClub: topConflict.0, score: topConflict.1)
    }
    return .accepted(consensus)
  }

  static let sampleTagA = Signature(
    shape: [
      17906, 17906, 17906, 17859, 17718, 17718, 17718, 17718, 17718, 17859,
      17906, 17906, 17906, 17953, 17953, 18000, 18000, 18000, 17953, 17953,
      17906, 17906, 17906, 17906, 17906, 17718, 17718, 17718, 17859, 17906,
      17906, 17906, 17906, 17906, 17906, 18281, 18281, 18281, 17953, 17906,
      17906, 17906, 17906, 17906, 17906, 17906, 17906, 17906, 17906, 17906,
      17906, 17906, 17906, 17906, 17906, 17906, 17906, 17906, 17906, 17906,
      17906, 17906, 17906, 17906, 17906, 17906, 17906, 17906, 17906, 17906,
      17531, 17531, 17531, 17531, 17906, 17906, 17906, 17906, 17906, 17859,
      17859, 17812, 17812, 17812, 17859, 17859,
    ],
    rest: 17906
  )

  static let sampleTagB = Signature(
    shape: [
      17671, 17718, 17812, 17859, 17859, 17812, 17812, 17484, 17484, 17484,
      17484, 17484, 17859, 17859, 17859, 17859, 17859, 17484, 17484, 17484,
      17484, 17484, 17859, 17859, 17859, 17859, 17859, 17484, 17484, 17484,
      17484, 17484, 17812, 17859, 17859, 17859, 17812, 17765, 17671, 17671,
      17671, 17671, 17718, 17859, 17859, 17859, 17859, 17859, 17859, 18234,
      18234, 17859, 17859, 17859, 17859, 17859, 17859, 17859, 17859, 17859,
      17859, 17859, 17859, 17859, 17859, 17859, 17859, 17859, 17859, 17859,
      17859, 17859, 17859, 17859, 17859, 17859, 17859, 17859, 17859, 17859,
      17859, 17859, 17859, 17671, 17671, 17671,
    ],
    rest: 17859
  )

  static func synthetic(seed: Int, rest: Double = 17890) -> Signature {
    var bins = [Double](repeating: rest, count: 86)
    for slot in 0..<6 {
      let step = ((seed * 7 + slot * 13) % 9) - 4
      let start = (slot * 11 + (seed % 5)) % 78
      for k in 0..<5 {
        bins[(start + k) % 86] = rest + Double(step == 0 ? 3 : step) * 95
      }
    }
    return Signature(shape: bins, rest: rest)
  }
}

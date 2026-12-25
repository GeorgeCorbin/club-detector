import CoreLocation
import Foundation

enum RoundLength: String, CaseIterable, Codable, Hashable {
  case eighteen = "18 holes"
  case frontNine = "Front 9"
  case backNine = "Back 9"

  func activeIndices(for holeCount: Int) -> Range<Int> {
    guard holeCount >= 18 else { return 0..<holeCount }
    switch self {
    case .eighteen: return 0..<18
    case .frontNine: return 0..<9
    case .backNine: return 9..<18
    }
  }

  func startingIndex(for holeCount: Int) -> Int {
    activeIndices(for: holeCount).lowerBound
  }
}

enum TeeSet: String, CaseIterable, Codable, Hashable {
  case blue = "Blue"
  case white = "White"
  case forward = "Forward"

  var distanceScale: Double {
    switch self {
    case .blue: return 1.04
    case .white: return 1.00
    case .forward: return 0.88
    }
  }
}

struct HoleScore: Codable, Equatable {
  var strokes: Int = 0
  var putts: Int = 2
  var fairwayHit: Bool?
  var greenInRegulation: Bool?
  var upAndDown: Bool?
}

struct PendingShot: Codable, Identifiable, Equatable {
  enum MatchKind: Codable, Equatable {
    case high(club: String, score: Double)
    case uncertain(first: String, second: String)
  }

  var id = UUID()
  var holeNumber: Int
  var detectedAt: Date
  var lat: Double?
  var lon: Double?
  var match: MatchKind

  var session: UUID?
  var accuracy: Double?
  var fixTimestamp: Date?
  var evidence: Evidence?
  var matchScore: Double?

  var location: CLLocation? {
    guard let lat, let lon else { return nil }
    return CLLocation(latitude: lat, longitude: lon)
  }

  var primaryClub: String {
    switch match {
    case .high(let club, _): return club
    case .uncertain(let first, _): return first
    }
  }

  var bannerSummary: String {
    switch match {
    case .high(let club, _): return club
    case .uncertain(let first, let second): return "\(first) or \(second)"
    }
  }
}

// A score retains its position in the course's hole list. The printed hole number
// used by shot events can differ from index + 1 (for example a back-nine layout).
struct SavedRound: Codable, Identifiable, Equatable {
  var id = UUID()
  var courseID: String
  var courseName: String
  var holeNumbers: [Int]
  var pars: [Int]
  var startedAt = Date()
  var finishedAt: Date?
  var currentIndex: Int
  var teeSet: TeeSet
  var roundLength: RoundLength
  var excluded = false
  var shots: [LoggedShot] = []
  var pending: [PendingShot] = []
  var scores: [HoleScore]
  var migrated = false
  var greenCenters: [[Double]]?
  var pins: [Int: [Double]]?

  static func validPoint(_ pair: [Double]) -> Bool {
    pair.count == 2 && pair.allSatisfy(\.isFinite)
      && CLLocationCoordinate2DIsValid(
        CLLocationCoordinate2D(latitude: pair[0], longitude: pair[1]))
  }

  var playedCount: Int { scores.filter { $0.strokes > 0 }.count }
  var strokes: Int { scores.reduce(0) { $0 + $1.strokes } }
  var scheduledIndices: Range<Int> { roundLength.activeIndices(for: scores.count) }
  var isComplete: Bool { scheduledIndices.allSatisfy { scores[$0].strokes > 0 } }
  var hasContent: Bool { playedCount > 0 || !shots.isEmpty || !pending.isEmpty }

  func shots(on hole: Int) -> [LoggedShot] {
    shots.filter { $0.holeNumber == hole }.sorted {
      $0.timestamp == $1.timestamp
        ? $0.id.uuidString < $1.id.uuidString : $0.timestamp < $1.timestamp
    }
  }

  func distance(for shot: LoggedShot) -> Double? {
    let ordered = shots(on: shot.holeNumber)
    guard let index = ordered.firstIndex(where: { $0.id == shot.id }) else { return nil }
    if let marked = ordered[index].markedDistance { return marked }
    guard index + 1 < ordered.count else { return nil }
    return ordered[index].distance(to: ordered[index + 1])
  }

  func suggestion(for index: Int) -> HoleScore {
    let score = scores[index]
    guard score.strokes == 0 else { return score }
    let events = shots(on: holeNumbers[index])
    guard !events.isEmpty else {
      return HoleScore(strokes: pars[index], putts: min(2, pars[index]))
    }
    let strokes = events.reduce(0) { $0 + 1 + $1.penaltyStrokes }
    return HoleScore(strokes: strokes, putts: events.filter(\.isPutt).count)
  }

  fileprivate func validate() throws {
    guard !courseID.isEmpty, scores.indices.contains(currentIndex),
      scores.count == holeNumbers.count, pars.count == scores.count,
      greenCenters.map({ $0.count == scores.count && $0.allSatisfy(Self.validPoint) }) ?? true,
      pins?.allSatisfy({ holeNumbers.contains($0.key) && Self.validPoint($0.value) }) ?? true,
      Set(holeNumbers).count == holeNumbers.count,
      Set(shots.map(\.id)).count == shots.count,
      Set(pending.map(\.id)).count == pending.count,
      shots.allSatisfy({ holeNumbers.contains($0.holeNumber) }),
      pending.allSatisfy({ holeNumbers.contains($0.holeNumber) })
    else { throw RoundFileError.invalidRound }
  }
}

enum RoundFileError: LocalizedError {
  case invalidRound, unsupportedVersion, layoutChanged
  var errorDescription: String? {
    switch self {
    case .invalidRound:
      return "This round contains inconsistent data. Its original records are preserved."
    case .unsupportedVersion:
      return "This round uses a different data version. Update Yardage to read it."
    case .layoutChanged:
      return "Hole numbering changed on this course. The saved round is preserved."
    }
  }
}

struct RoundBackup: Codable {
  let version: Int
  let rounds: [SavedRound]
}

// A single small atomic replacement commits a candidate's removal and its
// confirmed shot together. No partial score/shot state or shared course keys.
struct RoundArchive {
  let directory: URL
  static var standardDirectory: URL {
    let base = URL.applicationSupportDirectory
    #if targetEnvironment(simulator)
      if CommandLine.arguments.contains("-demoListening")
        || CommandLine.arguments.contains("-demoSensorsOff")
      {
        let key = "simulator-round-suite"
        let suite = UserDefaults.standard.string(forKey: key) ?? UUID().uuidString
        UserDefaults.standard.set(suite, forKey: key)
        return base.appending(path: "SimulatorRounds").appending(path: suite)
      }
    #endif
    return base.appending(path: "Rounds")
  }

  private func url(_ id: UUID) -> URL {
    directory.appendingPathComponent(id.uuidString).appendingPathExtension("json")
  }

  func load() throws -> [SavedRound] {
    let files = FileManager.default
    guard files.fileExists(atPath: directory.path) else { return [] }
    var records = [SavedRound]()
    for path in try files.contentsOfDirectory(
      at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
    where path.pathExtension == "json" {
      let stored = try JSONDecoder().decode(RoundBackup.self, from: Data(contentsOf: path))
      guard stored.version == 1 else { throw RoundFileError.unsupportedVersion }
      guard stored.rounds.count == 1, let record = stored.rounds.first,
        url(record.id).lastPathComponent == path.lastPathComponent
      else { throw RoundFileError.invalidRound }
      try record.validate()
      records.append(record)
    }
    return records.sorted { $0.startedAt > $1.startedAt }
  }

  func save(_ round: SavedRound) throws {
    try round.validate()
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let data = try JSONEncoder().encode(RoundBackup(version: 1, rounds: [round]))
    try data.write(
      to: url(round.id), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
  }

  func backup(_ rounds: [SavedRound]) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    encoder.dateEncodingStrategy = .iso8601
    return try encoder.encode(RoundBackup(version: 1, rounds: rounds))
  }

  // Import once on the first visit to this course. The caller checks that
  // no rounds for the course exist in the archive. Keep old defaults intact.
  func legacy(_ fresh: SavedRound, defaults: UserDefaults) throws -> SavedRound? {
    var result = fresh
    let id = fresh.courseID
    let decoder = JSONDecoder()
    if let data = defaults.data(forKey: "scorecard.v2." + id) {
      result.scores = try decoder.decode([HoleScore].self, from: data)
    } else if let data = defaults.data(forKey: "scores." + id) {
      result.scores = try decoder.decode([Int].self, from: data).map {
        HoleScore(strokes: $0, putts: min($0, 2))
      }
    }
    if let data = defaults.data(forKey: "shots." + id) {
      result.shots = try decoder.decode([LoggedShot].self, from: data)
    }
    if let data = defaults.data(forKey: "pending." + id) {
      result.pending = try decoder.decode([PendingShot].self, from: data)
    }
    try result.validate()
    guard result.hasContent else { return nil }
    let times = result.shots.map(\.timestamp) + result.pending.map(\.detectedAt)
    result.startedAt = times.min() ?? Date()
    result.migrated = true
    // Legacy buckets may span multiple outings. Preserve existing session
    // boundaries, and never join an old shot to a newly recorded position.
    // The older preference belonged to the whole app. Another course may
    // have changed it since this round was played. Keep every recorded hole
    // accessible, including those with only a shot or pending review.
    let scheduled = result.scheduledIndices
    let numbers = Set(scheduled.map { result.holeNumbers[$0] })
    if result.scores.indices.contains(where: {
      !scheduled.contains($0) && result.scores[$0].strokes > 0
    })
      || result.shots.contains(where: { !numbers.contains($0.holeNumber) })
      || result.pending.contains(where: { !numbers.contains($0.holeNumber) })
    {
      result.roundLength = .eighteen
    }
    let last = "last." + id
    let index = defaults.integer(forKey: last)
    if defaults.object(forKey: last) != nil, result.scheduledIndices.contains(index) {
      result.currentIndex = index
    }
    return result
  }
}

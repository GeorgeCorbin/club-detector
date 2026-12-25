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
  var pickups: [Int: Date]?
  var revisions: [SavedRound]?
  var modifiedAt: Date?
  // Printed number survives a reorder of the layout and is independent of the cursor.
  var startingHole: Int?

  var playOrder: [Int] {
    let scheduled = Array(scheduledIndices)
    guard let number = startingHole, let start = holeNumbers.firstIndex(of: number),
      scheduledIndices.contains(start)
    else { return scheduled }
    return Array(start..<scheduledIndices.upperBound) + Array(scheduledIndices.lowerBound..<start)
  }
  func adjacent(to index: Int, offset: Int) -> Int? {
    let order = playOrder
    guard let position = order.firstIndex(of: index), order.indices.contains(position + offset)
    else { return nil }
    return order[position + offset]
  }

  var snapshot: SavedRound {
    var single = self
    single.revisions = nil
    return single
  }

  var pickupNumbers: String {
    (pickups ?? [:]).keys.sorted().map(String.init).joined(separator: ", ")
  }
  var unresolved: [LoggedShot] { shots.filter { $0.ballStatus == .provisional } }
  var canFinish: Bool { pending.isEmpty && unresolved.isEmpty }
  var relative: Int {
    strokes - scores.indices.filter { scores[$0].strokes > 0 }.map { pars[$0] }.reduce(0, +)
  }
  func tracked(_ index: Int) -> HoleScore? {
    let events = shots(on: holeNumbers[index])
    guard !events.isEmpty else { return nil }
    return HoleScore(
      strokes: events.reduce(0) { $0 + 1 + $1.penaltyStrokes }, putts: events.filter(\.isPutt).count
    )
  }

  struct Check: Identifiable {
    let id: Int
    let reason: String
    let tracked: HoleScore?
  }
  var checks: [Check] {
    scheduledIndices.compactMap { index in
      let n = holeNumbers[index]
      let score = scores[index]
      let log = tracked(index)
      var notes = [String]()
      if pending.contains(where: { $0.holeNumber == n }) { notes.append("Shot awaiting review") }
      if unresolved.contains(where: { $0.holeNumber == n }) { notes.append("Resolve provisional") }
      if pickups?[n] != nil {
        notes.append(score.strokes == 0 ? "Picked up · no score" : "Picked up · manual score")
      } else if score.strokes == 0 {
        notes.append(log == nil ? "Unplayed" : "Score missing")
      } else if let log {
        if log.strokes != score.strokes { notes.append("Strokes differ") }
        if log.putts != score.putts { notes.append("Check putts") }
      }
      return notes.isEmpty
        ? nil : Check(id: index, reason: notes.joined(separator: " · "), tracked: log)
    }
  }

  // Match by printed number, never by position in a newer course file.
  func aligned(to fresh: SavedRound) throws -> SavedRound {
    guard Set(holeNumbers) == Set(fresh.holeNumbers), courseID == fresh.courseID else {
      throw RoundFileError.layoutChanged
    }
    let order = fresh.holeNumbers.compactMap { holeNumbers.firstIndex(of: $0) }
    guard order.map({ pars[$0] }) == fresh.pars,
      Set(scheduledIndices.map { holeNumbers[$0] })
        == Set(roundLength.activeIndices(for: order.count).map { fresh.holeNumbers[$0] }),
      let current = order.firstIndex(of: currentIndex)
    else { throw RoundFileError.layoutChanged }
    var copy = self
    copy.currentIndex = current
    copy.scores = order.map { scores[$0] }
    copy.holeNumbers = fresh.holeNumbers
    copy.pars = fresh.pars
    copy.greenCenters = greenCenters.map { centers in order.map { centers[$0] } }
    return copy
  }

  static func validPoint(_ pair: [Double]) -> Bool {
    pair.count == 2 && pair.allSatisfy(\.isFinite)
      && CLLocationCoordinate2DIsValid(
        CLLocationCoordinate2D(latitude: pair[0], longitude: pair[1]))
  }

  var playedCount: Int { scores.filter { $0.strokes > 0 }.count }
  var strokes: Int { scores.reduce(0) { $0 + $1.strokes } }
  var scheduledIndices: Range<Int> { roundLength.activeIndices(for: scores.count) }
  var isComplete: Bool { scheduledIndices.allSatisfy { scores[$0].strokes > 0 } }
  var hasContent: Bool {
    playedCount > 0 || pickups?.isEmpty == false || !shots.isEmpty || !pending.isEmpty
  }

  func shots(on hole: Int) -> [LoggedShot] {
    shots.filter { $0.holeNumber == hole && $0.counts }.sorted {
      $0.timestamp == $1.timestamp
        ? $0.id.uuidString < $1.id.uuidString : $0.timestamp < $1.timestamp
    }
  }

  func distance(for shot: LoggedShot) -> Double? {
    let ordered = shots(on: shot.holeNumber)
    guard let index = ordered.firstIndex(where: { $0.id == shot.id }) else { return nil }
    if let marked = ordered[index].markedDistance { return marked }
    guard index + 1 < ordered.count, ordered[index + 1].afterDrop != true,
      ordered[index + 1].ballStatus != .used
    else { return nil }
    return ordered[index].distance(to: ordered[index + 1])
  }

  func suggestion(for index: Int) -> HoleScore {
    let score = scores[index]
    guard score.strokes == 0 else { return score }
    return tracked(index) ?? HoleScore(strokes: pars[index], putts: min(2, pars[index]))
  }

  func validate() throws {
    func validFix(_ lat: Double?, _ lon: Double?, _ accuracy: Double?) -> Bool {
      if let accuracy, !(0...100000).contains(accuracy) { return false }
      guard let lat, let lon else { return lat == nil && lon == nil }
      return Self.validPoint([lat, lon])
    }
    func plausible(_ date: Date?) -> Bool {
      guard let date else { return true }
      return (0...4_102_444_800).contains(date.timeIntervalSince1970)
    }
    let scheduled = Set(
      scheduledIndices.compactMap { holeNumbers.indices.contains($0) ? holeNumbers[$0] : nil })
    guard plausible(startedAt), plausible(finishedAt), plausible(modifiedAt),
      shots.allSatisfy({
        plausible($0.timestamp) && plausible($0.fixTimestamp) && plausible($0.endpoint?.timestamp)
      }),
      pending.allSatisfy({ plausible($0.detectedAt) && plausible($0.fixTimestamp) }),
      !courseID.isEmpty, !courseName.isEmpty, (1...18).contains(scores.count),
      scheduledIndices.contains(currentIndex), holeNumbers.allSatisfy({ (1...18).contains($0) }),
      pars.allSatisfy({ (1...9).contains($0) }),
      scores.enumerated().allSatisfy({ i, h in
        (0...99).contains(h.strokes) && (0...max(2, h.strokes)).contains(h.putts)
          && (h.strokes == 0 || (h.putts <= h.strokes && scheduledIndices.contains(i)))
      }),
      startingHole.map(scheduled.contains) ?? true,
      pickups?.keys.allSatisfy(scheduled.contains) ?? true,
      shots.count <= 5000, pending.count <= 5000,
      shots.allSatisfy({ shot in
        scheduled.contains(shot.holeNumber) && !shot.club.isEmpty
          && (0...99).contains(shot.penalties ?? 0) && validFix(shot.lat, shot.lon, shot.accuracy)
          && (shot.endpoint.map {
            validFix($0.lat, $0.lon, $0.accuracy) && $0.timestamp >= shot.timestamp
          } ?? true)
      }),
      pending.allSatisfy({
        scheduled.contains($0.holeNumber) && validFix($0.lat, $0.lon, $0.accuracy)
      }),
      Set(shots.map(\.id)).isDisjoint(with: pending.map(\.id)),
      finishedAt == nil || canFinish,
      scores.count == holeNumbers.count, pars.count == scores.count,
      greenCenters.map({ $0.count == scores.count && $0.allSatisfy(Self.validPoint) }) ?? true,
      pins?.allSatisfy({ holeNumbers.contains($0.key) && Self.validPoint($0.value) }) ?? true,
      Set(holeNumbers).count == holeNumbers.count,
      Set(shots.map(\.id)).count == shots.count,
      Set(pending.map(\.id)).count == pending.count,
      shots.allSatisfy({ holeNumbers.contains($0.holeNumber) }),
      pending.allSatisfy({ holeNumbers.contains($0.holeNumber) })
    else { throw RoundFileError.invalidRound }
    for version in revisions ?? [] {
      guard version.id == id, version.courseID == courseID, version.revisions == nil else {
        throw RoundFileError.invalidRound
      }
      try version.validate()
    }
  }
}

enum RoundFileError: LocalizedError {
  case invalidRound, unsupportedVersion, layoutChanged, stale, occupied, unavailable
  var errorDescription: String? {
    switch self {
    case .stale: return "The saved rounds changed. Review the backup again."
    case .occupied: return "Finish or discard the open round at this course first."
    case .unavailable: return "The archive is unavailable. Your files were left in place."
    case .invalidRound:
      return "This round contains inconsistent data. Its original records are preserved."
    case .unsupportedVersion:
      return "This round uses a different data version. Update Yardage to read it."
    case .layoutChanged:
      return "The layout or par changed on this course. The saved round is preserved."
    }
  }
}

struct RoundBackup: Codable {
  let version: Int
  let rounds: [SavedRound]
}

// A single small atomic replacement commits a candidate's removal and its
// confirmed shot together. No partial score/shot state or shared course keys.
final class RoundArchive {
  let directory: URL
  private var loadedIndex: [UUID: UUID]?
  private let writeIndex: (Data, URL) throws -> Void
  init(
    directory: URL,
    writeIndex: @escaping (Data, URL) throws -> Void = { data, destination in
      try data.write(
        to: destination, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
  ) {
    self.directory = directory
    self.writeIndex = writeIndex
  }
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

  // Immutable round files + one atomically replaced index give a multi-round
  // restore one commit point. Live GPS edits only rewrite the affected round.
  private struct Index: Codable {
    let version: Int
    let files: [UUID: UUID]
  }
  private var index: URL { directory.appending(path: "library.index") }
  private func url(_ token: UUID) -> URL {
    directory.appending(path: token.uuidString + ".record")
  }
  private let files = FileManager.default
  private func tokens() throws -> [UUID: UUID]? {
    guard files.fileExists(atPath: index.path) else { return nil }
    let list = try JSONDecoder().decode(Index.self, from: Data(contentsOf: index))
    guard list.version == 1 else { throw RoundFileError.unsupportedVersion }
    return list.files
  }
  private func legacyURLs() throws -> [URL] {
    try files.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
      .filter { $0.pathExtension == "json" }
  }
  static func validateAll(_ records: [SavedRound]) throws {
    guard Set(records.map(\.id)).count == records.count else { throw RoundFileError.invalidRound }
    let open = records.filter { $0.finishedAt == nil }
    guard Set(open.map(\.courseID)).count == open.count else { throw RoundFileError.occupied }
    for r in records { try r.validate() }
  }

  func load() throws -> [SavedRound] {
    guard files.fileExists(atPath: directory.path) else { return [] }
    var records = [SavedRound]()
    loadedIndex = try tokens()
    if let keys = loadedIndex {
      for (id, token) in keys {
        let record = try JSONDecoder().decode(SavedRound.self, from: Data(contentsOf: url(token)))
        guard record.id == id else { throw RoundFileError.invalidRound }
        records.append(record)
      }
    } else {
      if try files.contentsOfDirectory(atPath: directory.path).contains(where: {
        $0.hasSuffix(".record")
      }) {
        throw RoundFileError.unavailable
      }
      for path in try legacyURLs() {
        let stored = try JSONDecoder().decode(RoundBackup.self, from: Data(contentsOf: path))
        guard stored.version == 1 else { throw RoundFileError.unsupportedVersion }
        guard stored.rounds.count == 1, let record = stored.rounds.first,
          record.id.uuidString == path.deletingPathExtension().lastPathComponent
        else { throw RoundFileError.invalidRound }
        records.append(record)
      }
    }
    try Self.validateAll(records)
    return records.sorted { $0.startedAt > $1.startedAt }
  }

  func replace(_ records: [SavedRound], previous: [SavedRound]) throws {
    try files.createDirectory(at: directory, withIntermediateDirectories: true)
    let previousIndex = try tokens()
    let old = Dictionary(uniqueKeysWithValues: previous.map { ($0.id, $0) })
    guard previousIndex == loadedIndex, previousIndex.map({ Set($0.keys) == Set(old.keys) }) ?? true
    else { throw RoundFileError.stale }
    let legacy = previousIndex == nil ? try legacyURLs() : []
    try publish(records, previous: old, previousIndex: previousIndex, legacy: legacy)
  }

  private func publish(
    _ records: [SavedRound], previous old: [UUID: SavedRound],
    previousIndex: [UUID: UUID]?, legacy: [URL]
  ) throws {
    let encoder = JSONEncoder()
    var keys = [UUID: UUID]()
    var staged = [URL]()
    do {
      for r in records {
        if let key = previousIndex?[r.id], old[r.id] == r {
          keys[r.id] = key
          continue
        }
        try r.validate()
        let token = UUID()
        keys[r.id] = token
        let path = url(token)
        try encoder.encode(r).write(
          to: path, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        staged.append(path)
      }
      try writeIndex(encoder.encode(Index(version: 1, files: keys)), index)
      loadedIndex = keys
    } catch {
      for path in staged { try? files.removeItem(at: path) }
      throw error
    }
    for (id, key) in previousIndex ?? [:] where keys[id] != key {
      try? files.removeItem(at: url(key))
    }
    for path in legacy { try? files.removeItem(at: path) }
  }

  // A broken index cannot be trusted to identify current vs superseded files.
  // Keep the entire directory, including orphaned records, before any repair.
  func recover(from records: [SavedRound]) throws {
    guard !records.isEmpty else { throw RoundFileError.invalidRound }
    try Self.validateAll(records)
    let preservation = directory.deletingLastPathComponent().appending(
      path: "Unrecovered-" + directory.lastPathComponent + "-" + UUID().uuidString)
    try files.copyItem(at: directory, to: preservation)
    // Do not modify or remove any existing file. New names plus one index
    // replacement commit the recovery, even when the prior index cannot decode.
    try publish(records, previous: [:], previousIndex: nil, legacy: [])
  }

  func backup(_ rounds: [SavedRound]) throws -> Data {
    try Self.validateAll(rounds)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    // Version 2 keeps fractional seconds for event order and idempotent restore.
    return try encoder.encode(RoundBackup(version: 2, rounds: rounds))
  }

  static func decodeBackup(_ data: Data) throws -> [SavedRound] {
    struct Header: Decodable { let version: Int }
    guard data.count <= 64 * 1024 * 1024 else { throw RoundFileError.invalidRound }
    let decoder = JSONDecoder()
    switch try decoder.decode(Header.self, from: data).version {
    case 1: decoder.dateDecodingStrategy = .iso8601
    case 2: break
    default: throw RoundFileError.unsupportedVersion
    }
    let rounds = try decoder.decode(RoundBackup.self, from: data).rounds
    try validateAll(rounds)
    return rounds
  }

  // Import once on the first visit to this course. The caller checks that
  // no rounds for the course exist in the archive. Keep old defaults intact.
  func legacy(_ fresh: SavedRound, defaults: UserDefaults) throws -> SavedRound? {
    var result = fresh
    result.startingHole = nil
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
    try result.validate()
    return result
  }
}

struct RestorePlan: Identifiable {
  let id = UUID()
  enum Status: String {
    case add = "New round"
    case duplicate = "Already saved"
    case conflict = "Different version"
    case blocked = "Open round or course conflict"
  }
  struct Entry: Identifiable {
    let incoming: SavedRound
    let existing: SavedRound?
    let status: Status
    var id: UUID { incoming.id }
  }
  let recovery: Bool
  let previous: [SavedRound]
  let entries: [Entry]
  init(_ data: Data, current: [SavedRound], recovery: Bool = false) throws {
    self.recovery = recovery
    previous = current
    let saved = Dictionary(uniqueKeysWithValues: current.map { ($0.id, $0) })
    entries = try RoundArchive.decodeBackup(data).map { r in
      let old = saved[r.id]
      let busy =
        r.finishedAt == nil
        && current.contains {
          $0.finishedAt == nil && $0.courseID == r.courseID && $0.id != r.id
        }
      let status: Status
      if busy || (old != nil && old?.courseID != r.courseID) {
        status = .blocked
      } else if old == nil {
        status = .add
      } else if old == r {
        status = .duplicate
      } else {
        status = .conflict
      }
      return Entry(incoming: r, existing: old, status: status)
    }
  }
  func merged(replacing: Set<UUID>) throws -> [SavedRound] {
    var result = previous
    for entry in entries {
      var record = entry.incoming
      if entry.status == .add { result.append(record) }
      if entry.status == .conflict, replacing.contains(entry.id), let old = entry.existing {
        var versions = old.revisions ?? []
        for v in record.revisions ?? [] where !versions.contains(v) { versions.append(v) }
        versions.append(old.snapshot)
        record.revisions = versions
        record.modifiedAt = Date()
        result.removeAll { $0.id == entry.id }
        result.append(record)
      }
    }
    try RoundArchive.validateAll(result)
    return result.sorted { $0.startedAt > $1.startedAt }
  }
}

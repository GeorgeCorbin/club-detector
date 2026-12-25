import CoreLocation
import Foundation
import SwiftUI

struct ClubGroup: Identifiable {
  let title: String
  let clubs: [String]
  var id: String { title }
}

enum ClubCatalog {
  static let groups: [ClubGroup] = [
    ClubGroup(title: "Woods", clubs: ["Driver", "3 wood", "5 wood", "7 wood"]),
    ClubGroup(
      title: "Hybrids & irons",
      clubs: [
        "3 hybrid", "4 hybrid", "4 iron", "5 iron", "6 iron", "7 iron", "8 iron", "9 iron",
        "5 hybrid", "2 iron", "3 iron",
      ]
    ),
    ClubGroup(title: "Wedges", clubs: ["PW", "GW", "SW", "LW", "50°", "54°", "58°"]),
    ClubGroup(title: "Putter", clubs: ["Putter"]),
  ]

  static let all: [String] = groups.flatMap(\.clubs)
}

struct UnrecognisedBurst: Equatable {
  let detectedAt: Date
  let holeNumber: Int
  let lat: Double
  let lon: Double

  var location: CLLocation {
    CLLocation(latitude: lat, longitude: lon)
  }
}

struct ClubDistanceSummary: Identifiable, Equatable {
  let club: String
  let count: Int
  let averageMeters: Double
  let longestMeters: Double
  var id: String { club }
}

@MainActor
final class RoundStore: ObservableObject {
  private static let burstLockSeconds: TimeInterval = 12

  @Published var bag: [String: Signature] = [:] {
    didSet { persistBag() }
  }
  @Published var teeSet: TeeSet = .white {
    didSet { defaults.set(teeSet.rawValue, forKey: "selectedTeeSet") }
  }
  @Published var roundLength: RoundLength = .eighteen {
    didSet { defaults.set(roundLength.rawValue, forKey: "selectedRoundLength") }
  }
  @Published var meters: Bool = false {
    didSet { defaults.set(meters, forKey: "meters") }
  }
  @Published var autoListeningEnabled: Bool = true {
    didSet { defaults.set(autoListeningEnabled, forKey: "autoListeningEnabled") }
  }
  @Published var vibrationAlerts: Bool = true {
    didSet { defaults.set(vibrationAlerts, forKey: "vibrationAlerts") }
  }
  @Published private(set) var savedCourses = Set<String>()
  func toggleFavorite(_ id: String) {
    if !savedCourses.insert(id).inserted { savedCourses.remove(id) }
    defaults.set(savedCourses.sorted(), forKey: "savedCourses")
  }

  @Published var lastUsedClub: String? = nil

  private let archive: RoundArchive
  private let defaults: UserDefaults
  private var archiveUnavailable = false
  @Published private(set) var rounds: [SavedRound] = []
  @Published private(set) var activeRoundID: UUID?
  @Published private(set) var storageError: String?
  @Published private var undoStack: [SavedRound] = []
  var canUndo: Bool { !undoStack.isEmpty }

  var activeRound: SavedRound? {
    guard let activeRoundID else { return nil }
    return rounds.first { $0.id == activeRoundID }
  }
  var shotsByCourse: [String: [LoggedShot]] {
    guard let current = activeRound else { return [:] }
    return [current.courseID: current.shots]
  }
  var pendingShots: [PendingShot] { activeRound?.pending ?? [] }

  func openRound(for courseID: String) -> SavedRound? {
    rounds.first { $0.courseID == courseID && $0.finishedAt == nil }
  }

  @discardableResult
  func beginSession(_ course: Course, startingHole: Int? = nil) -> Bool {
    guard !archiveUnavailable, !course.holes.isEmpty else { return false }
    let schedule = roundLength.activeIndices(for: course.holes.count)
    let start =
      schedule.first(where: { course.holes[$0].number == startingHole }) ?? schedule.lowerBound
    let fresh = SavedRound(
      courseID: course.id, courseName: course.name,
      holeNumbers: course.holes.map(\.number), pars: course.holes.map(\.par),
      currentIndex: start, teeSet: teeSet, roundLength: roundLength,
      scores: Array(repeating: HoleScore(), count: course.holes.count),
      greenCenters: course.holes.map { hole in
        let point = hole.green.location.coordinate
        return [point.latitude, point.longitude]
      }, startingHole: course.holes[start].number)
    do {
      let record: SavedRound
      if let opened = openRound(for: course.id) {
        record = try opened.aligned(to: fresh)
        if record != opened && !commit(record) { return false }
      } else {
        if !defaults.bool(forKey: "migrated." + course.id),
          !rounds.contains(where: { $0.courseID == course.id }),
          let old = try archive.legacy(fresh, defaults: defaults)
        {
          record = old
        } else {
          record = fresh
        }
        try archive.replace([record] + rounds, previous: rounds)
        rounds.insert(record, at: 0)
        defaults.set(true, forKey: "migrated." + course.id)
      }
      storageError = nil
      pauseSession()
      activeRoundID = record.id
      teeSet = record.teeSet
      roundLength = record.roundLength
      lastUsedClub = record.shots.max(by: { $0.timestamp < $1.timestamp })?.club
      defaults.set(record.currentIndex, forKey: "last." + course.id)
      return true
    } catch {
      storageError = error.localizedDescription
      return false
    }
  }

  func pauseSession() {
    activeRoundID = nil
    activePendingShotID = nil
    unrecognisedBurst = nil
    savedToastClub = nil
    lastTriggerByClub.removeAll()
    undoStack = []
  }

  @discardableResult
  func finishSession() -> Bool {
    guard activeRound?.canFinish == true, change({ $0.finishedAt = Date() }, undoable: false) else {
      return false
    }
    pauseSession()
    return true
  }

  func setPin(_ coords: [Double]?, holeNumber: Int) {
    guard let current = activeRound, current.holeNumbers.contains(holeNumber),
      coords.map(SavedRound.validPoint) ?? true, current.pins?[holeNumber] != coords
    else { return }
    change { round in
      if round.pins == nil { round.pins = [:] }
      round.pins?[holeNumber] = coords
    }
  }

  func recordHole(_ index: Int) {
    guard let round = activeRound, round.scheduledIndices.contains(index),
      index != round.currentIndex
    else { return }
    if change({ $0.currentIndex = index }, undoable: false) {
      defaults.set(index, forKey: "last." + round.courseID)
    }
  }

  func setExcluded(_ excluded: Bool, roundID: UUID) {
    guard var record = rounds.first(where: { $0.id == roundID }) else { return }
    record.excluded = excluded
    _ = commit(record)
  }

  func backupData() throws -> Data {
    guard !archiveUnavailable else { throw RoundFileError.invalidRound }
    return try archive.backup(rounds)
  }

  func restorePlan(_ data: Data) throws -> RestorePlan {
    guard activeRoundID == nil else { throw RoundFileError.unavailable }
    return try RestorePlan(data, current: rounds, recovery: archiveUnavailable)
  }

  func restore(_ plan: RestorePlan, replacing: Set<UUID>) throws {
    guard plan.recovery == archiveUnavailable, activeRoundID == nil, plan.previous == rounds else {
      throw RoundFileError.stale
    }
    let merged = try plan.merged(replacing: replacing)
    if plan.recovery {
      try archive.recover(from: merged)
      archiveUnavailable = false
    } else {
      try archive.replace(merged, previous: rounds)
    }
    rounds = merged
    storageError = nil
  }

  func deleteRound(_ round: SavedRound) throws {
    guard !archiveUnavailable, activeRoundID == nil, rounds.contains(round) else {
      throw RoundFileError.stale
    }
    let kept = rounds.filter { $0.id != round.id }
    defaults.set(true, forKey: "migrated." + round.courseID)
    try archive.replace(kept, previous: rounds)
    rounds = kept
    storageError = nil
  }

  func reopen(_ round: SavedRound, revision: Int? = nil) throws {
    guard activeRoundID == nil, round.finishedAt != nil, rounds.contains(round) else {
      throw RoundFileError.stale
    }
    guard openRound(for: round.courseID) == nil else { throw RoundFileError.occupied }
    let versions = round.revisions ?? []
    var next = round.snapshot
    if let revision {
      guard versions.indices.contains(revision) else { throw RoundFileError.stale }
      next = versions[revision]
    }
    next.revisions = versions + [round.snapshot]
    next.finishedAt = nil
    next.modifiedAt = Date()
    let updated = rounds.map { $0.id == round.id ? next : $0 }
    try archive.replace(updated, previous: rounds)
    rounds = updated
    storageError = nil
  }

  func setPickup(_ pickedUp: Bool, hole: Int) {
    change { r in
      if r.pickups == nil { r.pickups = [:] }
      r.pickups?[hole] = pickedUp ? Date() : nil
    }
  }

  func resolve(_ shot: UUID, used: Bool) {
    change { r in
      guard let i = r.shots.firstIndex(where: { $0.id == shot && $0.ballStatus == .provisional })
      else { return }
      r.shots[i].ballStatus = used ? .used : .abandoned
    }
  }

  private func commit(_ record: SavedRound) -> Bool {
    var next = record
    next.modifiedAt = Date()
    guard let idx = rounds.firstIndex(where: { $0.id == next.id }) else { return false }
    do {
      var updated = rounds
      updated[idx] = next
      try archive.replace(updated, previous: rounds)
      storageError = nil
      rounds[idx] = next
      return true
    } catch {
      storageError = error.localizedDescription
      return false
    }
  }

  @discardableResult
  private func change(_ edit: (inout SavedRound) -> Void, undoable: Bool = true) -> Bool {
    guard let current = activeRound, current.finishedAt == nil else { return false }
    var next = current
    edit(&next)
    guard next != current, commit(next) else { return false }
    if undoable {
      savedToastClub = nil
      undoStack = Array(undoStack.suffix(11)) + [current]
    }
    return true
  }

  func undoLastEdit() {
    guard let previous = undoStack.last, previous.id == activeRoundID else { return }
    if change(
      { record in
        record.shots = previous.shots
        record.scores = previous.scores
        record.pending = previous.pending
        record.pins = previous.pins
        record.pickups = previous.pickups
      }, undoable: false)
    {
      lastUsedClub = previous.shots.max(by: { $0.timestamp < $1.timestamp })?.club
      undoStack.removeLast()
      activePendingShotID = nil
      lastTriggerByClub.removeAll()
      savedToastClub = nil
    }
  }
  @Published var activePendingShotID: UUID? = nil
  @Published var unrecognisedBurst: UnrecognisedBurst? = nil
  @Published var savedToastClub: String? = nil

  private var lastTriggerByClub: [String: Date] = [:]

  init(defaults: UserDefaults = .standard, directory: URL = RoundArchive.standardDirectory) {
    self.defaults = defaults
    savedCourses = Set(defaults.stringArray(forKey: "savedCourses") ?? [])
    archive = RoundArchive(directory: directory)
    do { rounds = try archive.load() } catch {
      storageError =
        "Can’t read the round archive. Use My game → Manage history → Restore Yardage rounds to recover from a backup."
      archiveUnavailable = true
    }
    if let data = defaults.data(forKey: "registeredTags"),
      let decoded = try? JSONDecoder().decode([String: Signature].self, from: data)
    {
      bag = decoded
    }
    if let rawTee = defaults.string(forKey: "selectedTeeSet"),
      let parsedTee = TeeSet(rawValue: rawTee)
    {
      teeSet = parsedTee
    }
    if let rawLen = defaults.string(forKey: "selectedRoundLength"),
      let parsedLen = RoundLength(rawValue: rawLen)
    {
      roundLength = parsedLen
    }
    meters = defaults.bool(forKey: "meters")
    if defaults.object(forKey: "autoListeningEnabled") != nil {
      autoListeningEnabled = defaults.bool(forKey: "autoListeningEnabled")
    }
    if defaults.object(forKey: "vibrationAlerts") != nil {
      vibrationAlerts = defaults.bool(forKey: "vibrationAlerts")
    }
  }

  private func persistBag() {
    if let encoded = try? JSONEncoder().encode(bag) {
      defaults.set(encoded, forKey: "registeredTags")
    }
  }

  var unitShort: String { meters ? "m" : "yd" }
  var unitSpoken: String { meters ? "metres" : "yards" }

  func formatDistance(_ distanceMeters: Double, approximate: Bool = false) -> String {
    let converted = Int((distanceMeters / (meters ? 1.0 : 0.9144)).rounded())
    return (approximate ? "~" : "") + String(converted)
  }

  func formatDistanceWithUnit(_ distanceMeters: Double, approximate: Bool = false) -> String {
    "\(formatDistance(distanceMeters, approximate: approximate)) \(unitShort)"
  }

  func holeLengthMeters(_ hole: Hole, layout: Layout?, tee: TeeSet? = nil) -> Double {
    let chosenTee = tee ?? teeSet
    if let points = layout?.lines[String(hole.number)], points.count >= 2 {
      var total = 0.0
      for i in 0..<(points.count - 1) {
        let a = CLLocation(latitude: points[i][0], longitude: points[i][1])
        let b = CLLocation(latitude: points[i + 1][0], longitude: points[i + 1][1])
        total += a.distance(from: b)
      }
      if total > 30 {
        return total * chosenTee.distanceScale
      }
    }
    return hole.tee.location.distance(from: hole.green.location) * chosenTee.distanceScale
  }

  func courseTotalMeters(_ course: Course, layout: Layout?, tee: TeeSet? = nil) -> Double {
    course.holes.reduce(0) { $0 + holeLengthMeters($1, layout: layout, tee: tee) }
  }

  func registerSensor(_ signature: Signature, for club: String) {
    bag[club] = signature
  }

  func removeSensor(for club: String) {
    bag[club] = nil
  }

  // MARK: - Shots

  func loadCourseStateIfNeeded(_ course: Course) {
    if activeRoundID == nil { beginSession(course) }
  }

  func shots(for course: Course, holeNumber: Int) -> [LoggedShot] {
    guard let current = activeRound, current.courseID == course.id else { return [] }
    return current.shots(on: holeNumber)
  }

  func measuredDistanceMeters(for shot: LoggedShot, in course: Course) -> Double? {
    guard let current = activeRound, current.courseID == course.id else { return nil }
    return current.distance(for: shot)
  }

  @discardableResult
  func logShot(
    course: Course,
    holeNumber: Int,
    club: String,
    location: CLLocation?,
    penalty: Bool = false,
    recovery: Bool = false,
    timestamp: Date = Date(),
    pending: PendingShot? = nil,
    penalties: Int? = nil, role: ShotRole? = nil, excludedFromDistance: Bool = false,
    startLie: String? = nil, afterDrop: Bool = false, ballStatus: BallStatus? = nil
  ) -> Bool {
    guard let current = activeRound, current.courseID == course.id,
      current.holeNumbers.contains(holeNumber)
    else { return false }
    if let pending, !current.pending.contains(pending) { return false }
    let count = max(0, penalties ?? (penalty ? 1 : 0))
    let entry = LoggedShot(
      holeNumber: holeNumber,
      club: club,
      lat: location?.coordinate.latitude,
      lon: location?.coordinate.longitude,
      timestamp: timestamp,
      penalty: count > 0,
      recovery: recovery,
      session: pending?.session ?? current.id,
      accuracy: pending?.accuracy
        ?? location.flatMap { $0.horizontalAccuracy >= 0 ? $0.horizontalAccuracy : nil },
      fixTimestamp: pending?.fixTimestamp ?? location?.timestamp,
      evidence: pending?.evidence, matchScore: pending?.matchScore, role: role,
      penalties: count, excludedFromDistance: excludedFromDistance, startLie: startLie,
      afterDrop: afterDrop, ballStatus: ballStatus
    )
    guard
      change({ record in
        if let pending { record.pending.removeAll { $0.id == pending.id } }
        record.shots.append(entry)
      })
    else { return false }
    if let pending, pending.id == activePendingShotID { activePendingShotID = nil }
    lastUsedClub = club
    if vibrationAlerts { Haptics.play(.shotSaved) }
    showSavedToast(club: club)
    return true
  }

  func updateShot(
    course: Course, shotID: UUID, newClub: String, penalty: Bool, recovery: Bool,
    penalties: Int? = nil, role: ShotRole? = nil, excludedFromDistance: Bool = false,
    startLie: String? = nil, afterDrop: Bool = false, ballStatus: BallStatus? = nil
  ) {
    guard activeRound?.courseID == course.id else { return }
    let count = max(0, penalties ?? (penalty ? 1 : 0))
    if change({ round in
      guard let idx = round.shots.firstIndex(where: { $0.id == shotID }) else { return }
      round.shots[idx].club = newClub
      round.shots[idx].penalty = count > 0
      round.shots[idx].penalties = count
      round.shots[idx].recovery = recovery
      round.shots[idx].role = role
      round.shots[idx].excludedFromDistance = excludedFromDistance
      round.shots[idx].startLie = startLie
      round.shots[idx].afterDrop = afterDrop
      round.shots[idx].ballStatus = ballStatus
    }) {
      lastUsedClub = newClub
    }
  }

  // Correct a position without changing event order, identity or penalty count.
  func moveShot(_ shotID: UUID, to fix: ShotFix) {
    change { record in
      guard let idx = record.shots.firstIndex(where: { $0.id == shotID }) else { return }
      record.shots[idx].lat = fix.lat
      record.shots[idx].lon = fix.lon
      record.shots[idx].accuracy = fix.accuracy
      record.shots[idx].fixTimestamp = fix.timestamp
    }
  }

  func setShotEndpoint(_ shotID: UUID, fix: ShotFix?) {
    change { record in
      guard let idx = record.shots.firstIndex(where: { $0.id == shotID }) else { return }
      if let fix, fix.timestamp < record.shots[idx].timestamp { return }
      record.shots[idx].endpoint = fix
    }
  }

  func deleteShot(course: Course, shotID: UUID) {
    guard activeRound?.courseID == course.id else { return }
    change { $0.shots.removeAll { $0.id == shotID } }
  }
  private var toastID = UUID()
  private func showSavedToast(club: String) {
    let id = UUID()
    toastID = id
    savedToastClub = club
    Task { @MainActor in
      try? await Task.sleep(nanoseconds: 4_000_000_000)
      if toastID == id {
        savedToastClub = nil
      }
    }
  }

  // MARK: - Acoustic detections & burst lock

  var activePendingShot: PendingShot? {
    guard let id = activePendingShotID else { return nil }
    return pendingShots.first { $0.id == id }
  }

  func receiveClassification(
    _ classification: AcousticClassification,
    holeNumber: Int,
    location: CLLocation,
    now: Date = Date(),
    presentImmediately: Bool = true
  ) -> PendingShot? {
    switch classification {
    case .highConfidence(let club, let score):
      if let prev = lastTriggerByClub[club], now.timeIntervalSince(prev) < Self.burstLockSeconds {
        return nil
      }
      lastTriggerByClub[club] = now
      let pending = PendingShot(
        holeNumber: holeNumber,
        detectedAt: now,
        lat: location.coordinate.latitude,
        lon: location.coordinate.longitude,
        match: .high(club: club, score: score)
      )
      guard enqueuePending(pending, presentImmediately: presentImmediately) else { return nil }
      Haptics.play(.shotHeardHigh)
      return pending

    case .uncertain(let first, let second):
      let lockKey = "\(first.club)|\(second.club)"
      if let prev = lastTriggerByClub[lockKey], now.timeIntervalSince(prev) < Self.burstLockSeconds
      {
        return nil
      }
      lastTriggerByClub[lockKey] = now
      let pending = PendingShot(
        holeNumber: holeNumber,
        detectedAt: now,
        lat: location.coordinate.latitude,
        lon: location.coordinate.longitude,
        match: .uncertain(first: first.club, second: second.club)
      )
      guard enqueuePending(pending, presentImmediately: presentImmediately) else { return nil }
      Haptics.play(.shotHeardUncertain)
      return pending

    case .unrecognised:
      if let existing = unrecognisedBurst,
        now.timeIntervalSince(existing.detectedAt) < Self.burstLockSeconds
      {
        return nil
      }
      unrecognisedBurst = UnrecognisedBurst(
        detectedAt: now,
        holeNumber: holeNumber,
        lat: location.coordinate.latitude,
        lon: location.coordinate.longitude
      )
      return nil
    }
  }

  func receiveDetection(
    _ event: Detection, at time: Date, hole: Hole, fix: CLLocation?, presentImmediately: Bool
  ) -> PendingShot? {
    let key = "\(hole.number):" + event.club
    if let prior = lastTriggerByClub[key], time.timeIntervalSince(prior) < Self.burstLockSeconds {
      return nil
    }
    lastTriggerByClub[key] = time
    let point = ShotFix(fix, at: time, near: hole.green.location)
    let kind: PendingShot.MatchKind =
      event.alternative.map { .uncertain(first: event.club, second: $0) }
      ?? .high(club: event.club, score: event.score)
    let pending = PendingShot(
      holeNumber: hole.number, detectedAt: time, lat: point?.lat, lon: point?.lon, match: kind,
      session: activeRoundID, accuracy: point?.accuracy, fixTimestamp: point?.timestamp,
      evidence: event.evidence, matchScore: event.score)
    guard enqueuePending(pending, presentImmediately: presentImmediately) else { return nil }
    if vibrationAlerts {
      Haptics.play(
        event.evidence == .hops && event.alternative == nil ? .shotHeardHigh : .shotHeardUncertain)
    }
    return pending
  }

  private func enqueuePending(_ shot: PendingShot, presentImmediately: Bool) -> Bool {
    guard change({ $0.pending.append(shot) }, undoable: false) else { return false }
    savedToastClub = nil
    // Undoing a previous edit must never discard a more recent detection.
    undoStack = []
    if presentImmediately, activePendingShotID == nil { activePendingShotID = shot.id }
    return true
  }

  func confirmPendingShot(
    _ pendingID: UUID,
    club: String,
    penalty: Bool = false,
    recovery: Bool = false,
    penalties: Int? = nil,
    role: ShotRole? = nil, excludedFromDistance: Bool = false, startLie: String? = nil,
    afterDrop: Bool = false, ballStatus: BallStatus? = nil,
    in course: Course
  ) {
    guard let pending = pendingShots.first(where: { $0.id == pendingID }) else { return }
    logShot(
      course: course, holeNumber: pending.holeNumber, club: club, location: pending.location,
      penalty: penalty, recovery: recovery, timestamp: pending.detectedAt, pending: pending,
      penalties: penalties, role: role, excludedFromDistance: excludedFromDistance,
      startLie: startLie, afterDrop: afterDrop, ballStatus: ballStatus)
  }

  func discardPendingShot(_ pendingID: UUID) {
    if change({ $0.pending.removeAll { $0.id == pendingID } }), activePendingShotID == pendingID {
      activePendingShotID = nil
    }
  }

  func deferActivePendingShot() {
    activePendingShotID = nil
  }

  func reviewNextPendingShot() {
    activePendingShotID = pendingShots.first?.id
  }

  // MARK: - Scorecard & Summary

  func scores(for course: Course) -> [HoleScore] {
    guard let current = activeRound, current.courseID == course.id else {
      return Array(repeating: HoleScore(), count: course.holes.count)
    }
    return current.scores
  }

  func defaultScoreSuggestion(for course: Course, holeIndex: Int) -> HoleScore {
    guard let current = activeRound, current.courseID == course.id,
      current.scores.indices.contains(holeIndex)
    else { return HoleScore() }
    return current.suggestion(for: holeIndex)
  }

  func setScore(for course: Course, holeIndex: Int, strokes: Int, putts: Int) {
    guard let record = activeRound, record.scores.indices.contains(holeIndex) else { return }
    var score = record.scores[holeIndex]
    score.strokes = strokes
    score.putts = putts
    setScore(for: course, holeIndex: holeIndex, score: score)
  }

  func setScore(for course: Course, holeIndex: Int, score: HoleScore) {
    guard activeRound?.courseID == course.id else { return }
    change { record in
      guard record.scheduledIndices.contains(holeIndex) else { return }
      var validated = score
      validated.putts = max(0, min(score.strokes, score.putts))
      record.scores[holeIndex] = score.strokes > 0 ? validated : HoleScore()
    }
  }

  func clearRound(for course: Course) {
    guard activeRound?.courseID == course.id else { return }
    if change({ round in
      round.shots = []
      round.scores = Array(repeating: HoleScore(), count: course.holes.count)
      round.pending = []
      round.pins = nil
      round.pickups = nil
    }) {
      activePendingShotID = nil
      unrecognisedBurst = nil
      lastTriggerByClub.removeAll()
      lastUsedClub = nil
    }
  }

  func clubDistanceSummaries(for course: Course) -> [ClubDistanceSummary] {
    guard let round = activeRound, round.courseID == course.id else { return [] }
    var distancesByClub: [String: [Double]] = [:]
    for shot in round.shots where shot.eligibleForDistance {
      if let distance = round.distance(for: shot), distance >= 10 {
        distancesByClub[shot.club, default: []].append(distance)
      }
    }
    return ClubCatalog.all.compactMap { club in
      guard let values = distancesByClub[club], values.count >= 2 else { return nil }
      let avg = values.reduce(0, +) / Double(values.count)
      let longest = values.max() ?? avg
      return ClubDistanceSummary(
        club: club,
        count: values.count,
        averageMeters: avg,
        longestMeters: longest
      )
    }
  }
}

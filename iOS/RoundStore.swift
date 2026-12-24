import CoreLocation
import Foundation
import SwiftUI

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
      ]
    ),
    ClubGroup(title: "Wedges", clubs: ["PW", "GW", "SW", "LW"]),
    ClubGroup(title: "Putter", clubs: ["Putter"]),
  ]

  static let all: [String] = groups.flatMap(\.clubs)
}

struct HoleScore: Codable, Equatable {
  var strokes: Int = 0
  var putts: Int = 2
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
    didSet { UserDefaults.standard.set(teeSet.rawValue, forKey: "selectedTeeSet") }
  }
  @Published var roundLength: RoundLength = .eighteen {
    didSet { UserDefaults.standard.set(roundLength.rawValue, forKey: "selectedRoundLength") }
  }
  @Published var meters: Bool = false {
    didSet { UserDefaults.standard.set(meters, forKey: "meters") }
  }
  @Published var autoListeningEnabled: Bool = true {
    didSet { UserDefaults.standard.set(autoListeningEnabled, forKey: "autoListeningEnabled") }
  }
  @Published var vibrationAlerts: Bool = true {
    didSet { UserDefaults.standard.set(vibrationAlerts, forKey: "vibrationAlerts") }
  }
  @Published var lastUsedClub: String? = nil

  @Published var shotsByCourse: [String: [LoggedShot]] = [:]
  @Published var scoresByCourse: [String: [HoleScore]] = [:]
  private var activeCourseID: String?
  private var session = UUID()
  @Published private(set) var pendingShots: [PendingShot] = [] {
    didSet {
      if let activeCourseID, let data = try? JSONEncoder().encode(pendingShots) {
        UserDefaults.standard.set(data, forKey: "pending." + activeCourseID)
      }
    }
  }

  func beginSession(_ course: Course) {
    activeCourseID = course.id
    session = UUID()
    lastTriggerByClub.removeAll()
    activePendingShotID = nil
    unrecognisedBurst = nil
    let saved = UserDefaults.standard.data(forKey: "pending." + course.id)
    pendingShots = saved.flatMap { try? JSONDecoder().decode([PendingShot].self, from: $0) } ?? []
  }
  @Published var activePendingShotID: UUID? = nil
  @Published var unrecognisedBurst: UnrecognisedBurst? = nil
  @Published var savedToastClub: String? = nil

  private var lastTriggerByClub: [String: Date] = [:]

  init() {
    let defaults = UserDefaults.standard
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
      UserDefaults.standard.set(encoded, forKey: "registeredTags")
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
    if shotsByCourse[course.id] == nil {
      if let data = UserDefaults.standard.data(forKey: "shots." + course.id),
        let decoded = try? JSONDecoder().decode([LoggedShot].self, from: data)
      {
        shotsByCourse[course.id] = decoded
      } else {
        shotsByCourse[course.id] = []
      }
    }
    if scoresByCourse[course.id] == nil {
      if let data = UserDefaults.standard.data(forKey: "scorecard.v2." + course.id),
        let decoded = try? JSONDecoder().decode([HoleScore].self, from: data),
        decoded.count == course.holes.count
      {
        scoresByCourse[course.id] = decoded
      } else if let legacyData = UserDefaults.standard.data(forKey: "scores." + course.id),
        let legacy = try? JSONDecoder().decode([Int].self, from: legacyData),
        legacy.count == course.holes.count
      {
        scoresByCourse[course.id] = legacy.map { HoleScore(strokes: $0, putts: 2) }
      } else {
        scoresByCourse[course.id] = Array(repeating: HoleScore(), count: course.holes.count)
      }
    }
  }

  private func persistShots(for courseID: String) {
    guard let list = shotsByCourse[courseID],
      let data = try? JSONEncoder().encode(list)
    else { return }
    UserDefaults.standard.set(data, forKey: "shots." + courseID)
  }

  private func persistScores(for courseID: String) {
    guard let list = scoresByCourse[courseID],
      let data = try? JSONEncoder().encode(list)
    else { return }
    UserDefaults.standard.set(data, forKey: "scorecard.v2." + courseID)
  }

  func shots(for course: Course, holeNumber: Int) -> [LoggedShot] {
    loadCourseStateIfNeeded(course)
    return (shotsByCourse[course.id] ?? [])
      .filter { $0.holeNumber == holeNumber }
      .sorted { $0.timestamp < $1.timestamp }
  }

  func measuredDistanceMeters(for shot: LoggedShot, in course: Course) -> Double? {
    let holeShots = shots(for: course, holeNumber: shot.holeNumber)
    guard let idx = holeShots.firstIndex(where: { $0.id == shot.id }),
      idx + 1 < holeShots.count
    else { return nil }
    return holeShots[idx].distance(to: holeShots[idx + 1])
  }

  func logShot(
    course: Course,
    holeNumber: Int,
    club: String,
    location: CLLocation?,
    penalty: Bool = false,
    recovery: Bool = false,
    timestamp: Date = Date(),
    pending: PendingShot? = nil
  ) {
    loadCourseStateIfNeeded(course)
    let entry = LoggedShot(
      holeNumber: holeNumber,
      club: club,
      lat: location?.coordinate.latitude,
      lon: location?.coordinate.longitude,
      timestamp: timestamp,
      penalty: penalty,
      recovery: recovery,
      session: pending?.session ?? session,
      accuracy: pending?.accuracy
        ?? location.flatMap { $0.horizontalAccuracy >= 0 ? $0.horizontalAccuracy : nil },
      fixTimestamp: pending?.fixTimestamp ?? location?.timestamp,
      evidence: pending?.evidence, matchScore: pending?.matchScore
    )
    shotsByCourse[course.id, default: []].append(entry)
    persistShots(for: course.id)
    lastUsedClub = club
    Haptics.play(.shotSaved)
    showSavedToast(club: club)
  }

  func updateShot(course: Course, shotID: UUID, newClub: String, penalty: Bool, recovery: Bool) {
    loadCourseStateIfNeeded(course)
    guard var list = shotsByCourse[course.id],
      let idx = list.firstIndex(where: { $0.id == shotID })
    else { return }
    list[idx].club = newClub
    list[idx].penalty = penalty
    list[idx].recovery = recovery
    shotsByCourse[course.id] = list
    persistShots(for: course.id)
    lastUsedClub = newClub
  }

  func deleteShot(course: Course, shotID: UUID) {
    loadCourseStateIfNeeded(course)
    shotsByCourse[course.id]?.removeAll { $0.id == shotID }
    persistShots(for: course.id)
  }

  private func showSavedToast(club: String) {
    savedToastClub = club
    Task { @MainActor in
      try? await Task.sleep(nanoseconds: 2_200_000_000)
      if savedToastClub == club {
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
      enqueuePending(pending, presentImmediately: presentImmediately)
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
      enqueuePending(pending, presentImmediately: presentImmediately)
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
      session: session, accuracy: point?.accuracy, fixTimestamp: point?.timestamp,
      evidence: event.evidence, matchScore: event.score)
    enqueuePending(pending, presentImmediately: presentImmediately)
    if vibrationAlerts {
      Haptics.play(
        event.evidence == .hops && event.alternative == nil ? .shotHeardHigh : .shotHeardUncertain)
    }
    return pending
  }

  private func enqueuePending(_ shot: PendingShot, presentImmediately: Bool) {
    // Never overwrite an earlier pending detection; append if from another burst.
    pendingShots.append(shot)
    if presentImmediately && activePendingShotID == nil {
      activePendingShotID = shot.id
    }
  }

  func confirmPendingShot(
    _ pendingID: UUID,
    club: String,
    penalty: Bool = false,
    recovery: Bool = false,
    in course: Course
  ) {
    guard activeCourseID == course.id,
      let idx = pendingShots.firstIndex(where: { $0.id == pendingID })
    else { return }
    let pending = pendingShots.remove(at: idx)
    if activePendingShotID == pendingID {
      activePendingShotID = nil
    }
    logShot(
      course: course,
      holeNumber: pending.holeNumber,
      club: club,
      location: pending.location,
      penalty: penalty,
      recovery: recovery,
      timestamp: pending.detectedAt, pending: pending
    )
  }

  func discardPendingShot(_ pendingID: UUID) {
    pendingShots.removeAll { $0.id == pendingID }
    if activePendingShotID == pendingID {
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
    loadCourseStateIfNeeded(course)
    return scoresByCourse[course.id] ?? Array(repeating: HoleScore(), count: course.holes.count)
  }

  func defaultScoreSuggestion(for course: Course, holeIndex: Int) -> HoleScore {
    let existing = scores(for: course)[holeIndex]
    if existing.strokes > 0 { return existing }
    let hole = course.holes[holeIndex]
    let holeShots = shots(for: course, holeNumber: hole.number)
    if holeShots.isEmpty {
      return HoleScore(strokes: hole.par, putts: 2)
    }
    let penalties = holeShots.filter(\.penalty).count
    let puttsLogged = holeShots.filter { $0.club == "Putter" }.count
    let putts = puttsLogged > 0 ? puttsLogged : 2
    let nonPuttShots = holeShots.filter { $0.club != "Putter" }.count
    return HoleScore(strokes: max(1, nonPuttShots + penalties + putts), putts: putts)
  }

  func setScore(for course: Course, holeIndex: Int, strokes: Int, putts: Int) {
    loadCourseStateIfNeeded(course)
    guard var list = scoresByCourse[course.id], list.indices.contains(holeIndex) else { return }
    list[holeIndex] = HoleScore(strokes: max(0, strokes), putts: max(0, putts))
    scoresByCourse[course.id] = list
    persistScores(for: course.id)
  }

  func clearRound(for course: Course) {
    shotsByCourse[course.id] = []
    scoresByCourse[course.id] = Array(repeating: HoleScore(), count: course.holes.count)
    pendingShots.removeAll()
    activePendingShotID = nil
    unrecognisedBurst = nil
    persistShots(for: course.id)
    persistScores(for: course.id)
  }

  func clubDistanceSummaries(for course: Course) -> [ClubDistanceSummary] {
    loadCourseStateIfNeeded(course)
    var distancesByClub: [String: [Double]] = [:]
    for hole in course.holes {
      let holeShots = shots(for: course, holeNumber: hole.number)
      guard holeShots.count >= 2 else { continue }
      for i in 0..<(holeShots.count - 1) {
        let shot = holeShots[i]
        guard !shot.penalty, !shot.recovery, shot.club != "Putter" else { continue }
        guard let dist = shot.distance(to: holeShots[i + 1]) else { continue }
        if dist >= 10 {
          distancesByClub[shot.club, default: []].append(dist)
        }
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

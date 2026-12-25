import CoreLocation
// Minimal stand-ins for UI types, so the real store can run on macOS.
import Foundation

struct Hole {
  struct Point { var location: CLLocation }
  let number: Int
  let par = 4
  let tee = Point(location: CLLocation(latitude: 1, longitude: 1))
  let green = Point(location: CLLocation(latitude: 1.002, longitude: 1))
}
struct Course {
  let name, id: String
  let holes: [Hole]
}
struct Layout { let lines: [String: [[Double]]] }
enum Haptics {
  enum Feedback { case shotSaved, shotHeardHigh, shotHeardUncertain }
  static func play(_ feedback: Feedback) {}
}

@main struct RoundTests {
  @MainActor static func main() throws {
    let suite = UUID().uuidString
    let prefs = UserDefaults(suiteName: suite)!
    let folder = URL.temporaryDirectory.appending(path: suite)
    defer {
      prefs.removePersistentDomain(forName: suite)
      try? FileManager.default.removeItem(at: folder)
    }
    let course = Course(name: "Example", id: "one", holes: (1...18).map(Hole.init))
    let nine = Course(name: "Other", id: "two", holes: (10...18).map(Hole.init))
    let first = RoundStore(defaults: prefs, directory: folder)
    first.teeSet = .blue
    first.roundLength = .backNine
    precondition(first.beginSession(course))
    let roundID = first.activeRoundID!
    precondition(first.activeRound?.currentIndex == 9)
    first.recordHole(11)
    first.setPin([1.001, 1], holeNumber: 12)
    first.setPin([95, 1], holeNumber: 12)
    first.setPin([1], holeNumber: 12)
    precondition(first.activeRound?.pins?[12] == [1.001, 1])
    let t = Date()
    let event = Detection(club: "Putter", evidence: .putt, tick: 300, score: 0.9, alternative: nil)
    let pending = first.receiveDetection(
      event, at: t, hole: course.holes[11], fix: nil, presentImmediately: false)!
    first.pauseSession()
    precondition(first.beginSession(nine))
    precondition(first.pendingShots.isEmpty)
    first.confirmPendingShot(pending.id, club: "7 iron", in: nine)
    precondition(first.activeRound!.shots.isEmpty)
    first.setScore(for: nine, holeIndex: 0, strokes: 6, putts: 1)
    precondition(first.finishSession())
    first.teeSet = .forward
    first.roundLength = .frontNine
    let resumed = RoundStore(defaults: prefs, directory: folder)
    precondition(resumed.beginSession(course))
    precondition(resumed.activeRoundID == roundID && resumed.activeRound?.currentIndex == 11)
    precondition(resumed.teeSet == .blue && resumed.roundLength == .backNine)
    precondition(
      resumed.activeRound?.pins?[12] == [1.001, 1]
        && resumed.activeRound?.greenCenters?[11] == [1.002, 1])
    resumed.setPin(nil, holeNumber: 12)
    precondition(resumed.activeRound?.pins?[12] == nil)
    resumed.undoLastEdit()
    precondition(resumed.activeRound?.pins?[12] == [1.001, 1])
    precondition(resumed.pendingShots.map(\.id) == [pending.id])
    resumed.confirmPendingShot(pending.id, club: "Putter", penalties: 2, role: .chip, in: course)
    resumed.confirmPendingShot(pending.id, club: "Putter", in: course)
    precondition(resumed.activeRound?.shots.count == 1 && resumed.pendingShots.isEmpty)
    let restored = RoundStore(defaults: prefs, directory: folder)
    precondition(restored.beginSession(course))
    precondition(restored.pendingShots.isEmpty)
    let chip = restored.shots(for: course, holeNumber: 12)[0]
    precondition(chip.penaltyStrokes == 2 && !chip.isPutt && !chip.eligibleForDistance)
    var fringe = chip
    fringe.role = nil
    fringe.startLie = "rough"
    precondition(fringe.isChip && !fringe.isPutt)
    fringe.startLie = "green"
    precondition(!fringe.isChip && fringe.isPutt)
    fringe.role = .chip
    precondition(fringe.isChip && !fringe.isPutt)
    precondition(
      restored.defaultScoreSuggestion(for: course, holeIndex: 11) == HoleScore(strokes: 3, putts: 0)
    )
    restored.logShot(course: course, holeNumber: 12, club: "Putter", location: nil)
    precondition(
      restored.defaultScoreSuggestion(for: course, holeIndex: 11) == HoleScore(strokes: 4, putts: 1)
    )
    let manual = HoleScore(
      strokes: 5, putts: 1, fairwayHit: false, greenInRegulation: true, upAndDown: nil)
    restored.setScore(for: course, holeIndex: 11, score: manual)
    let fix = CLLocation(
      coordinate: .init(latitude: 1.001, longitude: 1), altitude: 1, horizontalAccuracy: 4,
      verticalAccuracy: 10, timestamp: t.addingTimeInterval(20))
    restored.logShot(
      course: course, holeNumber: 13, club: "5 hybrid", location: course.holes[12].tee.location,
      timestamp: t)
    let end = ShotFix(fix, at: t.addingTimeInterval(20), near: course.holes[12].green.location)!
    let shot = restored.shots(for: course, holeNumber: 13)[0]
    restored.moveShot(chip.id, to: end)
    let corrected = restored.shots(for: course, holeNumber: 12)[0]
    precondition(
      corrected.timestamp == chip.timestamp && corrected.penaltyStrokes == 2
        && corrected.lat == end.lat)
    restored.undoLastEdit()
    precondition(restored.shots(for: course, holeNumber: 12)[0].location == nil)
    restored.setShotEndpoint(shot.id, fix: end)
    precondition((110...112).contains(restored.measuredDistanceMeters(for: shot, in: course)!))
    restored.deleteShot(course: course, shotID: chip.id)
    restored.undoLastEdit()
    precondition(restored.shots(for: course, holeNumber: 12).count == 2)
    precondition(restored.finishSession())
    restored.setExcluded(true, roundID: roundID)
    precondition(restored.beginSession(course))
    precondition(restored.activeRoundID != roundID && !restored.activeRound!.hasContent)
    restored.setScore(for: course, holeIndex: 2, strokes: 4, putts: 6)
    precondition(restored.activeRound!.scores[2].putts == 4)
    restored.clearRound(for: course)
    precondition(!restored.activeRound!.hasContent)
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let copy = try decoder.decode(RoundBackup.self, from: restored.backupData())
    let prior = copy.rounds.first { $0.id == roundID }!
    precondition(
      copy.rounds.count == 3 && prior.excluded && prior.scores[11] == manual
        && prior.shots.count == 3)
    precondition(copy.rounds.first { $0.courseID == nine.id }?.strokes == 6)
    let legacyCourse = Course(name: "Legacy", id: "three", holes: nine.holes)
    let encoder = JSONEncoder()
    let legacy = try encoder.encode([4] + Array(repeating: 0, count: 8))
    prefs.set(legacy, forKey: "scores.three")
    prefs.set(try encoder.encode([pending]), forKey: "pending.three")
    prefs.set(try encoder.encode([chip]), forKey: "shots.three")
    prefs.set(2, forKey: "last.three")
    precondition(restored.beginSession(legacyCourse))
    precondition(
      restored.activeRound!.migrated && restored.pendingShots.count == 1
        && restored.activeRound!.currentIndex == 2)
    precondition(restored.activeRound!.strokes == 4 && restored.activeRound!.shots.count == 1)
    restored.clearRound(for: legacyCourse)
    precondition(restored.finishSession() && restored.beginSession(legacyCourse))
    precondition(!restored.activeRound!.hasContent && prefs.data(forKey: "scores.three") == legacy)
    let brokenLayout = Course(name: legacyCourse.name, id: legacyCourse.id, holes: course.holes)
    precondition(!restored.beginSession(brokenLayout))
    precondition(restored.activeRound?.courseID == legacyCourse.id)
    // A legacy bucket can cover more holes than the last global nine-hole
    // preference. Scores, shots and pending events each require visibility.
    for id in ["score-only", "shot-only", "pending-only", "same-nine"] {
      let old = Course(name: id, id: id, holes: course.holes)
      restored.roundLength = .frontNine
      prefs.set(11, forKey: "last." + id)
      switch id {
      case "shot-only": prefs.set(try encoder.encode([chip]), forKey: "shots." + id)
      case "pending-only": prefs.set(try encoder.encode([pending]), forKey: "pending." + id)
      default:
        var scores = Array(repeating: 0, count: 18)
        scores[id == "score-only" ? 11 : 1] = 5
        prefs.set(try encoder.encode(scores), forKey: "scores." + id)
      }
      precondition(restored.beginSession(old))
      let record = restored.activeRound!
      precondition(record.roundLength == (id == "same-nine" ? .frontNine : .eighteen))
      precondition(record.currentIndex == (id == "same-nine" ? 0 : 11))
      precondition(record.scheduledIndices.contains(record.currentIndex))
      precondition(restored.finishSession())
    }
    let corrupt = Course(name: "Corrupt", id: "bad", holes: nine.holes)
    prefs.set(Data("bad data".utf8), forKey: "pending.bad")
    precondition(!restored.beginSession(corrupt) && restored.storageError != nil)
    precondition(prefs.data(forKey: "pending.bad") == Data("bad data".utf8))
    let badFile = folder.appending(path: UUID().uuidString + ".json")
    try Data("invalid".utf8).write(to: badFile)
    let blocked = RoundStore(defaults: prefs, directory: folder)
    precondition(blocked.storageError != nil && !blocked.beginSession(course))
    precondition((try? Data(contentsOf: badFile)) == Data("invalid".utf8))
    print(
      "Round persistence, relaunch, independent sessions, migration, scoring, editing and backup passed"
    )
  }
}

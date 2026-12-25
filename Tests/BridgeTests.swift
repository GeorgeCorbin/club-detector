import Foundation

@main struct BridgeTests {
  static func main() throws {
    let date = Date(timeIntervalSince1970: 1_700_000_000)
    let session = UUID()
    let events = (0..<6).map { i in
      LoggedShot(
        holeNumber: 10, club: "7 iron", lat: 0.001 * Double(i), lon: 0,
        timestamp: date.addingTimeInterval(Double(i * 60)), session: session, role: .full,
        startLie: i == 0 ? "tee" : "fairway")
    }
    let putter = LoggedShot(
      holeNumber: 11, club: "Putter", lat: nil, lon: nil, session: session, startLie: "rough")
    var saved = SavedRound(
      id: session, courseID: "abc", courseName: "Local", holeNumbers: [10, 11], pars: [4, 3],
      startedAt: date, currentIndex: 0, teeSet: .white, roundLength: .backNine,
      shots: events + [putter],
      scores: [HoleScore(strokes: 6, putts: 0), HoleScore()])
    precondition(saved.scored == nil && ClubGuide.local([saved]).isEmpty)
    saved.finishedAt = date.addingTimeInterval(3600)
    let scored = saved.scored!
    precondition(scored.score == 6 && scored.par == 4 && scored.holes.count == 1)
    precondition(saved.review.holes[1].shots[0].skill == .short)
    precondition(saved.review.shots[5].end == nil && saved.review.shots[5].yards == nil)
    precondition(
      saved.review.scoreText().contains("Hole 10") && !saved.review.scoreText().contains("Hole 11"))
    let local = ClubGuide.local([saved])
    precondition(local["7 iron"]?.count == 5)
    let advice = ClubGuide.suggestions([], local: local)
    precondition(advice.count == 1 && (110...112).contains(advice[0].medianMeters))
    let r = PlayerReport([scored])
    precondition(r.per18(r.gain) == nil && r.scoring == 108)
    saved.excluded = true
    precondition(ClubGuide.local([saved]).isEmpty && PlayerReport([saved.scored!]).holes.isEmpty)
    saved.excluded = false
    saved.shots[0].recovery = true
    precondition(ClubGuide.suggestions([], local: ClubGuide.local([saved])).isEmpty)
    if let arg = CommandLine.arguments.dropFirst().first {
      let source = try GolfHistory.read(Data(contentsOf: URL(fileURLWithPath: arg)))
      let profiles = source.profiles
      let clubs = ClubGuide.suggestions(profiles, local: [:])
      precondition(clubs.allSatisfy { $0.count >= 5 && $0.name != "Putter" })
      let baseline = PersonalBaseline(rounds: source.rounds)
      let samples = source.rounds.filter { !$0.excluded }.flatMap(\.holes).flatMap {
        baseline.comparison($0)
      }
      precondition(!samples.isEmpty && samples.allSatisfy { $0.gain.isFinite })
      print(
        "Verified \(clubs.count) eligible club guides and \(samples.count) measured transitions")
    }
    print("Round, reporting and strategy bridge checks passed")
  }
}

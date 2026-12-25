import Foundation

@main struct PerformanceTests {
  static let pin = [0.0, 0.0]
  static let active = iron("active", retired: false)
  static let old = iron("old", retired: true)

  static func iron(_ id: String, retired: Bool) -> Equipment {
    Equipment(
      id: id, name: "7 iron", make: nil, model: nil, retired: retired,
      smart: 132, low: 130, high: 140, longest: 150, sg: 0.03, sgCount: 10, bias: nil)
  }

  static func shot(
    _ number: Int, _ skill: Skill, _ sg: Double?, clubID: String? = nil, penalties: Int = 0,
    recovery: Bool = false, lie: String = "rough", included: Bool? = nil,
    start: [Double]? = nil
  ) -> PlayShot {
    PlayShot(
      number: number, clubID: clubID, club: clubID == nil ? "Putter" : "7 iron",
      penalties: penalties, recovery: recovery, skill: skill, subskill: nil, lie: lie,
      endLie: "green", yards: skill == .putting ? 2 : 100, start: start, end: nil,
      sg: sg, included: included, sampleSG: nil, sampleYards: included == nil ? nil : 141,
      toGreen: 125, remaining: nil)
  }

  static func hole(_ n: Int, _ shots: [PlayShot], par: Int = 4) -> PlayHole {
    PlayHole(
      number: n, par: par, score: shots.reduce(0) { $0 + 1 + $1.penalties },
      putts: shots.filter { $0.skill == .putting }.count, gir: par == 3,
      fairway: par == 3 ? nil : true, upDown: par == 3 ? nil : false,
      pin: pin, green: nil, shots: shots)
  }

  static func round(_ id: String, _ time: Double, _ holes: [PlayHole], excluded: Bool = false)
    -> PlayRound
  {
    PlayRound(
      id: id, courseID: "C", course: "Test course", time: time, excluded: excluded,
      score: holes.map(\.score).reduce(0, +), par: holes.map(\.par).reduce(0, +), holes: holes)
  }

  static func close(_ x: Double?, _ y: Double, line: UInt = #line) {
    guard let x, abs(x - y) < 0.00001 else {
      preconditionFailure("Unexpected value at line \(line)")
    }
  }

  static func invalid(_ history: GolfHistory) throws {
    let bytes = try JSONEncoder().encode(history)
    do {
      _ = try GolfHistory.read(bytes)
      preconditionFailure("Accepted invalid archive")
    } catch is GolfHistory.Invalid {}
  }

  static func validation() throws {
    let s = shot(1, .driving, 1)
    let h = hole(1, [s])
    let r = round("one", 1, [h])
    try invalid(.empty)
    try invalid(GolfHistory(version: 2, clubs: [], rounds: [r], windows: []))
    try invalid(GolfHistory(version: 1, clubs: [old, old], rounds: [r], windows: []))
    try invalid(GolfHistory(version: 1, clubs: [], rounds: [r, r], windows: []))
    try invalid(GolfHistory(version: 1, clubs: [], rounds: [round("dup", 1, [h, h])], windows: []))
    for bad in [
      hole(1, [s, s]), hole(1, [shot(1, .driving, 1, clubID: "absent")]),
      hole(1, [shot(1, .driving, 1, penalties: -1)]),
      hole(1, [shot(1, .driving, 1, start: [91, 0])]),
      hole(1, [shot(1, .driving, 1, start: [0])]),
      PlayHole(
        number: 1, par: 4, score: 2, putts: 0, gir: nil, fairway: nil, upDown: nil, pin: nil,
        green: nil, shots: [s]),
    ] {
      try invalid(
        GolfHistory(version: 1, clubs: [], rounds: [round("invalid", 1, [bad])], windows: []))
    }
  }

  static func scoring() throws {
    let full = round(
      "full", 1,
      (1...18).map { n in
        hole(
          n,
          [
            shot(1, .approach, 0.5, clubID: old.id, included: false),
            shot(2, .short, -0.125), shot(3, .putting, -0.375, lie: "green"),
          ], par: 3)
      })
    let nine = round(
      "nine", 2,
      (10...18).map { n in
        // The recovery costs two penalty strokes. The next actual shot is number five.
        let putts = (5...8).map { shot($0, .putting, -0.5, lie: "green") }
        return hole(
          n,
          [
            shot(1, .driving, 0.25, clubID: active.id, included: true),
            shot(2, .driving, -1.25, clubID: active.id, penalties: 2, recovery: true),
          ] + putts)
      })
    let ignored = round("ignored", 3, nine.holes, excluded: true)
    let window = PublishedWindow(
      count: 1, approachHits: 1, approachAttempts: 3, goal: nil, roundIDs: [nine.id])
    let snapshot = GolfHistory(
      version: 1, clubs: [old, active], rounds: [ignored, full, nine], windows: [window])
    let data = try GolfHistory.read(JSONEncoder().encode(snapshot))
    let report = PlayerReport(data.rounds, windows: data.windows)
    precondition(report.rounds.map(\.id) == ["nine", "full"] && report.published == nil)
    let latest = PlayerReport(data.rounds, limit: 1, windows: data.windows)
    precondition(latest.published?.approachHits == 1)
    precondition(PlayerReport([full], limit: 1, windows: data.windows).published == nil)
    close(report.equivalent, 1.5)
    close(report.scoring, 84)
    close(report.putting, 36)
    precondition(report.penalties == 18 && report.gross == 126 && report.putts == 54)
    precondition(report.threePutts == 9 && report.fairways.total == 9 && report.saves.total == 9)
    close(report.threePuttRate, 6)
    close(report.gir.percent, 100 * 18 / 27)
    precondition(
      report.shots.count == 108 && report.gainShots.count == 99 && report.recoveries.count == 9)
    close(nine.totalSG, -27)
    close(report.recoveryGain, -11.25)
    close(report.per18(report.gain), -10.5)
    close(latest.per18(latest.gain), -31.5)
    precondition(report.focus?.skill == .putting && report.streak == 18)
    precondition(report.best18?.id == full.id && report.courses.first?.byHole.last?.count == 2)
    precondition(report.samples(for: .short).allSatisfy { $0.shot.category == "Chip" && !$0.holed })
    precondition(shot(1, .short, 0, lie: "sand").category == "Sand")
    precondition(report.bands(for: .putting).first?.id == "6–<10")
    precondition(report.bands(for: .approach).first?.id == "125–<150")
    precondition(report.samples(for: .driving).count == 9)
    precondition(report.samples(for: .putting).filter(\.holed).count == 27)
    let profiles = data.profiles
    precondition(profiles.map(\.id) == [active.id, old.id])
    precondition(profiles[0].uses.count == 18 && profiles[1].uses.count == 18)
    precondition(profiles[0].measured?.count == 9 && profiles[1].measured == nil)
    close(profiles[0].measured?.median, 141)
    close(profiles[0].gainPerShot, -0.5)
    close(profiles[0].equipment.sg, 0.03)
    let local = round("local", 4, [hole(2, [shot(1, .short, nil)])])
    let mixed = PlayerReport([local, full, nine])
    precondition(mixed.sgHoles == 27 && mixed.gross == 127 && local.totalSG == nil)
    close(mixed.per18(mixed.gain), -10.5)
  }

  static func geometryAndBaseline() {
    let empty = PlayerReport([])
    precondition(empty.scoring == nil && empty.per18(0) == nil && empty.gir.percent == nil)
    precondition(empty.bands(for: .putting).isEmpty && empty.threePuttRate == nil)
    precondition(DistanceProfile([0, -1, .infinity, .nan]) == nil)
    close(DistanceProfile([42])?.median, 42)
    close(DistanceProfile([90, 50, 80, 40])?.low, 47.5)
    close(DistanceProfile([90, 50, 80, 40])?.median, 65)
    let latitude = 0.9144 / 111132
    let longitude = 0.9144 / 111320
    let north = Miss(
      start: [-100 * latitude, 0], target: pin, end: [-4 * latitude, 3 * longitude])
    close(north?.lateral, 3)
    close(north?.depth, -4)
    close(north?.proximity, 5)
    let east = Miss(start: [0, -100 * longitude], target: pin, end: [3 * latitude, 4 * longitude])
    close(east?.lateral, -3)
    close(east?.depth, 4)
    precondition(Miss(start: pin, target: pin, end: pin) == nil)
    precondition(Miss(start: [0.001, 0], target: pin, end: nil) == nil)
    precondition(PersonalBaseline.fitted([(1, 2), (2, 3)]).isEmpty)
    let identical = 121.5354330705829
    let repeated = PersonalBaseline.fitted(Array(repeating: (identical, 3.0), count: 15))
    precondition(repeated.first?.distance == identical)
    let pooled = PersonalBaseline.fitted(
      [(1, 4), (1, 4), (2, 2), (2, 2), (2, 2), (3, 5), (3, 5)], minCount: 2)
    precondition(pooled.count == 2 && pooled[0].count == 5)
    close(pooled[0].strokes, 2.8)
    close(pooled[0].distance, 1.6)
    let training = (1...24).map { n in
      let distance: Double = n <= 12 ? 10 : 20
      return hole(
        n, [shot(1, .short, nil, penalties: n <= 12 ? 1 : 3, start: [distance * latitude, 0])])
    }
    let baseline = PersonalBaseline(rounds: [
      round("a", 1, training), round("b", 2, training, excluded: true),
    ])
    let held = hole(1, [shot(1, .short, -7, penalties: 7, start: [15 * latitude, 0])])
    let all = [
      round("prior", 1, training), round("skip", 2, [held], excluded: true),
      round("same-day", 86401, [held]), round("last", 86501, [held]),
    ]
    let validation = ModelCheck(rounds: all, holdout: 1)!
    precondition(validation.testCount == 2 && validation.trainingCount == 1)
    precondition(validation.overall.predicted == 2 && validation.trainSamples["rough"] == 24)
    close(validation.overall.mae, 5)
    close(validation.overall.bias, -5)
    precondition(ModelCheck(rounds: Array(all.suffix(2)), holdout: 1) == nil)
    let walk = ModelCheck.walkForward(
      all, before: Date(timeIntervalSince1970: 2 * 86400), minimum: 1)
    precondition(walk.rounds == 2 && walk.days == 1)
    close(walk.error.mae, 5)
    precondition(baseline.curves["rough"]?.first?.count == 12)
    close(baseline.expected(lie: "rough", yards: 15), 3)
    close(baseline.gain(from: ("rough", 15), to: nil, penalties: 1), 1)
    close(baseline.gain(from: ("rough", 15), to: ("rough", 12.5), penalties: 0), -0.5)
    precondition(baseline.expected(lie: "sand", yards: 15) == nil)
    precondition(baseline.expected(lie: "rough", yards: 30) == nil)
    precondition(baseline.gain(from: ("rough", 15), to: ("sand", 2), penalties: 0) == nil)
    precondition(baseline.gain(from: ("rough", 15), to: nil, penalties: -1) == nil)
  }

  static func audit(_ history: GolfHistory) {
    let eligible = history.rounds.filter { !$0.excluded }
    let all = PlayerReport(history.rounds)
    precondition(all.gross == all.shots.count + all.penalties)
    precondition(
      all.shots.filter { $0.clubID != nil }.count
        == history.profiles.map { $0.uses.count }.reduce(0, +))
    precondition(all.putts == all.shots.filter { $0.skill == .putting }.count)
    for w in history.windows {
      let report = PlayerReport(history.rounds, limit: w.count, windows: history.windows)
      precondition(report.published?.roundIDs == w.roundIDs && report.rounds.count == w.count)
      if let ids = w.roundIDs { precondition(Set(ids) == Set(report.rounds.map(\.id))) }
      let complete = report.holes.filter {
        !$0.shots.isEmpty && $0.shots.allSatisfy { $0.sg != nil && $0.skill != nil }
      }
      let grossSG = complete.flatMap(\.shots).compactMap(\.sg).reduce(0, +)
      close(report.recoveryGain + report.gain, grossSG)
      for skill in Skill.allCases {
        let events = report.bands(for: skill).flatMap(\.samples)
        precondition(events.allSatisfy { !$0.shot.recovery && $0.shot.skill == skill })
      }
    }
    let baseline = PersonalBaseline(rounds: eligible)
    for curve in baseline.curves.values {
      for (a, b) in zip(curve, curve.dropFirst()) {
        precondition(a.distance < b.distance && a.strokes <= b.strokes)
      }
    }
    if let check = ModelCheck(rounds: history.rounds) {
      precondition(
        check.trainingCount + check.testCount == history.rounds.filter { !$0.excluded }.count)
      precondition(
        check.overall.predicted <= check.overall.total && check.overall.total <= check.testShots)
      print(
        "Held out", check.testCount, "trained", check.trainingCount, "test shots", check.testShots,
        check.firstTest, check.lastTest)
      print("lie / predicted / supported input / MAE / RMSE / bias / lie MAE / band MAE")
      for (label, e) in [("all", check.overall)]
        + check.lies.sorted(by: { $0.key < $1.key }).map({ ($0.key, $0.value) })
      {
        print(
          label, e.predicted, e.total,
          [e.mae, e.rmse, e.bias, e.byLie, e.byBand].map { String(format: "%.4f", $0 ?? -1) })
      }
      let walk = ModelCheck.walkForward(history.rounds, before: check.firstTest)
      let e = walk.error
      print(
        "Earlier walk-forward", walk.rounds, walk.days, walk.improved, e.predicted, e.total,
        [e.mae, e.rmse, e.bias, e.byLie, e.byBand].map { String(format: "%.4f", $0 ?? -1) })
      print(
        "Better than bands", check.roundsBetter, check.roundsCompared, "matched SG",
        check.matchedSG, check.correlation ?? 0)
    }
    print("Local archive reconciled")
  }

  static func main() throws {
    try validation()
    try scoring()
    let r1 = round(
      "earlier", 10,
      [hole(1, [shot(1, .approach, -1, clubID: "active", penalties: 1, included: true)])])
    let r2 = round(
      "new", 20, [hole(1, [shot(1, .approach, 0.3, clubID: "active", included: false)])])
    let excluded = round("skip", 21, r1.holes, excluded: true)
    let progress = GoalProgress(
      rounds: [r2, excluded, r1], since: Date(timeIntervalSince1970: 20), target: 70)
    close(progress.improvement, 18)
    close(progress.gap, -52)
    close(progress.gain(.approach, in: progress.after), 5.4)
    precondition(progress.gain(.putting, in: progress.before) == nil)
    let sorted = GolfHistory(version: 1, clubs: [active], rounds: [r1, excluded, r2], windows: [])
      .profiles[0]
    close(sorted.performance(last: 1).mean, 0.3)
    close(sorted.performance(last: 0).mean, -0.35)
    precondition(sorted.measured(last: 1)?.count == 1 && sorted.performance(last: 0).count == 2)
    precondition(
      GoalProgress(rounds: [r1], since: Date(timeIntervalSince1970: 20), target: 70).gap == nil)
    geometryAndBaseline()
    if let path = CommandLine.arguments.dropFirst().first {
      try audit(GolfHistory.read(Data(contentsOf: URL(fileURLWithPath: path))))
    }
    print("Passed performance, geometry, baseline and archive checks")
  }
}

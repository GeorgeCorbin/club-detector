import Foundation

extension SavedRound {
  var review: PlayRound {
    // A saved score is authoritative. Keep unscored holes available for replay
    // even when no strokes were entered, without manufacturing a zero score.
    var result = [PlayHole]()
    for i in scores.indices {
      let score = scores[i]
      let number = holeNumbers[i]
      let events = shots(on: number)
      guard score.strokes > 0 || !events.isEmpty || pickups?[number] != nil else { continue }
      var played = [PlayShot]()
      for (index, event) in events.enumerated() {
        let yards = distance(for: event).map { $0 / 0.9144 }
        let start = event.location.map { [$0.coordinate.latitude, $0.coordinate.longitude] }
        var end = event.endpoint.map { [$0.lat, $0.lon] }
        if end == nil, index + 1 < events.count, yards != nil {
          end = events[index + 1].location.map {
            [$0.coordinate.latitude, $0.coordinate.longitude]
          }
        }
        let skill: Skill? = event.isPutt ? .putting : (event.isChip ? .short : nil)
        played.append(
          PlayShot(
            number: index + 1, clubID: nil, club: event.club, penalties: event.penaltyStrokes,
            recovery: event.recovery, skill: skill, subskill: nil, lie: event.startLie, endLie: nil,
            yards: yards, start: start, end: end, sg: nil,
            included: nil, sampleSG: nil, sampleYards: nil, toGreen: nil, remaining: nil,
            time: event.timestamp.timeIntervalSince1970))
      }
      result.append(
        PlayHole(
          number: number, par: pars[i], score: score.strokes,
          putts: score.strokes > 0 ? score.putts : 0,
          gir: score.greenInRegulation, fairway: pars[i] > 3 ? score.fairwayHit : nil,
          upDown: score.upAndDown, pin: pickups?[number] == nil ? pins?[number] : nil,
          green: greenCenters?[i], shots: played))
    }
    return PlayRound(
      id: "local-" + id.uuidString, courseID: "local-" + courseID, course: courseName,
      time: startedAt.timeIntervalSince1970, excluded: excluded, score: strokes,
      par: result.filter { $0.score > 0 }.map(\.par).reduce(0, +), holes: result)
  }
  var scored: PlayRound? {
    guard finishedAt != nil, playedCount > 0 else { return nil }
    let r = review
    return PlayRound(
      id: r.id, courseID: r.courseID, course: r.course, time: r.time, excluded: r.excluded,
      score: r.score, par: r.par, holes: r.holes.filter { $0.score > 0 })
  }
}

enum ClubGuide {
  static func local(_ rounds: [SavedRound]) -> [String: DistanceProfile] {
    var use = [String: [Double]]()
    for r in rounds where r.finishedAt != nil && !r.excluded {
      for s in r.shots where s.eligibleForDistance {
        if let d = r.distance(for: s), d >= 10 { use[s.club, default: []].append(d / 0.9144) }
      }
    }
    return use.compactMapValues { DistanceProfile($0) }
  }
  static func suggestions(_ profiles: [ClubPerformance], local: [String: DistanceProfile])
    -> [StrategyClub]
  {
    var output = [StrategyClub]()
    func append(_ name: String, _ d: DistanceProfile) {
      guard d.count >= 5, name.lowercased() != "putter" else { return }
      output.append(
        StrategyClub(
          name: name, medianMeters: d.median * 0.9144, lowMeters: d.low * 0.9144,
          highMeters: d.high * 0.9144, count: d.count))
    }
    for c in profiles where !c.equipment.retired {
      if let d = c.measured { append(c.equipment.name, d) }
    }
    // Never pool retired clubs or silently equate a new sensor with an imported equipment ID.
    for (name, d) in local where d.count >= 5 {
      output.removeAll { $0.name.lowercased() == name.lowercased() }
      append(name, d)
    }
    return output.sorted { $0.medianMeters > $1.medianMeters }
  }
}

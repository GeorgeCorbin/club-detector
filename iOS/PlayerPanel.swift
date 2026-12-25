import Charts
import SwiftUI

struct PlayerPanel: View {
  let report: PlayerReport
  let meters: Bool
  var body: some View {
    let r = report
    VStack(alignment: .leading, spacing: 12) {
      Text("SCORING AVERAGE   /   18 HOLES").font(Theme.semiBold(13)).tracking(1).opacity(0.82)
      HStack(alignment: .bottom) {
        Text(strokeText(r.scoring)).font(Theme.condensedScaled(62)).lineLimit(1).minimumScaleFactor(
          0.6)
        Spacer()
        if r.rounds.count > 1 {
          Chart(Array(r.rounds.reversed().enumerated()), id: \.offset) { i, round in
            let score = Double(round.score) * 18 / Double(round.holes.count)
            LineMark(x: .value("Round", i), y: .value("Score per 18", score)).lineStyle(
              StrokeStyle(lineWidth: 2.4, lineJoin: .round))
            PointMark(x: .value("Round", i), y: .value("Score per 18", score)).symbolSize(15)
          }.chartXAxis(.hidden).chartYAxis(.hidden).chartYScale(
            domain: .automatic(includesZero: false)
          )
          .foregroundStyle(Color(0xBDF6BA)).frame(height: 46).padding(.bottom, 8)
        }
      }
      HStack {
        GameNumber("Rounds", String(r.rounds.count))
        GameNumber("Holes", String(r.holes.count))
        GameNumber("Putts / 18", strokeText(r.putting))
      }
      Text(r.rounds.count > 1 ? "Oldest to newest · lower is better" : "Scored holes only").font(
        Theme.regular(13)
      ).opacity(0.8)
    }.padding(18).foregroundStyle(Theme.paper).background(
      Theme.ink, in: RoundedRectangle(cornerRadius: 18)
    )
    .accessibilityIdentifier("playerOverview")
    if r.sgHoles > 0 {
      GameCard("Strokes gained per 18") {
        HStack {
          Text(strokeText(r.per18(r.gain), digits: 2, signed: true)).font(Theme.condensedScaled(40))
          Spacer()
          Text(
            "\(r.sgHoles) Arccos " + (r.sgHoles == 1 ? "hole" : "holes")
              + (r.published?.goal.map { " · Goal \(strokeText(-$0,digits:0))" } ?? "")
          ).font(Theme.regular(14)).foregroundStyle(Theme.muted)
        }
        ForEach(r.facets) { facet in
          NavigationLink {
            SkillPanel(report: r, facet: facet, meters: meters)
          } label: {
            HStack {
              Text(facet.skill.label).frame(width: 88, alignment: .leading)
              GeometryReader { g in
                let p = g.size.width / 2
                let span = r.facets.map { abs($0.gain) }.max() ?? 0
                let w = p * abs(facet.gain) / max(0.01, span)
                ZStack(alignment: .leading) {
                  Rectangle().fill(Theme.line).frame(width: 1, height: 20).offset(x: p)
                  RoundedRectangle(cornerRadius: 3).fill(facet.gain < 0 ? Theme.flag : Theme.green)
                    .frame(width: w, height: 10).offset(x: facet.gain < 0 ? p - w : p)
                }
              }.frame(height: 20)
              Text(strokeText(r.per18(facet.gain), signed: true)).monospacedDigit().frame(
                width: 56, alignment: .trailing)
              Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.muted)
            }.frame(minHeight: 44).contentShape(Rectangle())
          }.buttonStyle(.plain).accessibilityIdentifier("skill." + facet.skill.rawValue)
        }
        DisclosureGroup("How this compares with round detail") {
          VStack(spacing: 8) {
            GameLine("Player events", "\(r.gainShots.count)")
            GameLine("Recoveries omitted", "\(r.recoveries.count)")
            GameLine(
              "Recovery SG / 18", strokeText(r.per18(r.recoveryGain), digits: 2, signed: true))
            GameLine(
              "Including recoveries",
              strokeText(r.per18(r.gain + r.recoveryGain), digits: 2, signed: true))
            Text(
              "Scores keep every stroke. Player SG skips recoveries and weights rounds by holes. Yardage rounds without provider SG don’t change these bars."
            ).foregroundStyle(Theme.muted)
          }.padding(.top, 10)
        }.font(Theme.regular(14))
      }
      if let weak = r.focus {
        NavigationLink {
          SkillPanel(report: r, facet: weak, meters: meters)
        } label: {
          HStack {
            VStack(alignment: .leading, spacing: 5) {
              Text("Practice focus · " + weak.skill.label).font(Theme.semiBold(18))
              Text(
                "Your largest gap at \(strokeText(abs(r.per18(weak.gain) ?? 0))) strokes per 18. See the shots behind it."
              )
            }
            Spacer()
            Image(systemName: "arrow.up.right")
          }.padding(16).foregroundStyle(Theme.green).background(
            Theme.greenTint, in: RoundedRectangle(cornerRadius: 14))
        }.buttonStyle(.plain)
      }
    }
    GameCard("Scoring patterns") {
      HStack(spacing: 2) {
        ForEach(Array(r.distribution.enumerated()), id: \.offset) { i, count in
          VStack(spacing: 4) {
            Text("\(count)").font(Theme.semiBold(14))
            RoundedRectangle(cornerRadius: 3).fill(
              i < 3 ? Theme.green : i == 3 ? Theme.muted : Theme.flag
            )
            .frame(height: max(1, 58 * Double(count) / Double(max(1, r.distribution.max() ?? 1))))
            .frame(height: 60, alignment: .bottom)
            Text(["≤−2", "−1", "Par", "+1", "+2", "≥+3"][i]).font(Theme.regular(13))
          }.frame(maxWidth: .infinity)
        }
      }
      Divider()
      rate("Fairways", r.fairways)
      rate("Scorecard GIR", r.gir)
      if let pub = r.published {
        rate("Approach GIR", Rate(pub.approachHits, pub.approachAttempts))
      }
      rate("Up-and-down holes", r.saves)
      GameLine("Three or more putts", "\(r.threePutts) holes")
      GameLine("Logged penalties", "\(r.penalties)")
      if r.bouncedBack.total > 0 { rate("Bounce back", r.bouncedBack) }
      Text(
        "Bounce back counts bogey or better after double bogey or worse. Rates use known opportunities. Approach GIR uses the matching Arccos window."
      ).font(Theme.regular(13)).foregroundStyle(Theme.muted)
    }
    GameCard("Highlights") {
      if let best = r.best18 { GameLine("Best 18", "\(best.score) · \(best.course)") }
      GameLine("Par or better in a row", "\(r.streak)")
      if let putts = r.rounds.filter({ $0.holes.count == 18 }).map({
        $0.holes.map(\.putts).reduce(0, +)
      }).min() {
        GameLine("Fewest putts over 18", "\(putts)")
      }
      if let longest = r.shots.filter({ $0.skill == .driving && !$0.recovery && $0.penalties == 0 })
        .compactMap(\.yards).max()
      {
        GameLine("Longest drive", golfDistance(longest, meters: meters))
      }
    }
  }
  func rate(_ name: String, _ rate: Rate) -> some View {
    GameLine(name, rate.percent.map { "\(rate.hits)/\(rate.total) · \(strokeText($0))%" } ?? "—")
  }
}

struct SkillPanel: View {
  let report: PlayerReport
  let facet: FacetReport
  let meters: Bool
  var body: some View {
    let putting = facet.skill == .putting
    let bands = report.bands(for: facet.skill)
    let misses = report.samples(for: facet.skill).compactMap(\.miss)
    GamePage {
      GameCard(facet.skill.label) {
        HStack {
          GameNumber("Shots", String(facet.events.count))
          GameNumber("SG / 18", strokeText(report.per18(facet.gain), digits: 2, signed: true))
          GameNumber(
            "SG / shot", strokeText(facet.events.compactMap(\.sg).mean, digits: 2, signed: true))
        }
      }
      GameCard(
        putting
          ? "Starting distance · ft"
          : facet.skill == .approach
            ? "To green center · yd" : facet.skill == .short ? "Starting lie" : "Club"
      ) {
        ForEach(bands) { band in
          let rate = putting ? band.holed : band.green
          HStack {
            VStack(alignment: .leading, spacing: 3) {
              Text(band.id).font(Theme.semiBold(17))
              Text(
                "\(band.samples.count) shots"
                  + (facet.skill == .driving
                    ? ""
                    : rate.percent.map {
                      " · \(strokeText($0,digits:0))% " + (putting ? "holed" : "on green")
                    } ?? "")
              ).font(Theme.regular(14)).foregroundStyle(Theme.muted)
            }
            Spacer()
            Text(strokeText(band.gain, digits: 2, signed: true)).monospacedDigit().font(
              Theme.semiBold(17))
          }
          Divider()
        }
        Text(
          "Average SG per shot. A shot finishing on the green is separate from a hole’s regulation result."
        ).foregroundStyle(Theme.muted)
      }
      if facet.skill == .approach || facet.skill == .short {
        GameCard("Target dispersion") {
          let points = misses.filter { $0.proximity <= 60 }
          if !points.isEmpty {
            Chart {
              RuleMark(x: .value("Center", 0)).foregroundStyle(Theme.muted)
              RuleMark(y: .value("Target", 0)).foregroundStyle(Theme.muted)
              ForEach(Array(points.enumerated()), id: \.offset) { _, v in
                PointMark(x: .value("Right", v.lateral), y: .value("Long", v.depth)).symbolSize(25)
                  .foregroundStyle(Theme.green.opacity(0.6))
              }
            }.chartXScale(domain: -60...60).chartYScale(domain: -60...60).aspectRatio(
              1, contentMode: .fit)
          }
          Text(
            "\(points.count) of \(misses.count) measured endpoints within 60 yd of the pin or mapped center. Up is long. Right is right of the target line."
          ).foregroundStyle(Theme.muted)
          GameLine(
            "Mean miss · all measured", golfDistance(misses.map(\.proximity).mean, meters: meters))
        }
      }
      GameCard("By club type") {
        ForEach(facet.byClub.keys.sorted(), id: \.self) { name in
          let list = facet.byClub[name] ?? []
          GameLine(
            "\(name) · \(list.count)",
            strokeText(list.compactMap(\.sg).mean, digits: 2, signed: true) + " SG / shot")
        }
      }
    }.navigationTitle("Skill breakdown")
  }
}

struct ModelReport: View {
  let check: ModelCheck
  var body: some View {
    GamePage {
      let e = check.overall
      Text("How many strokes were left?").font(Theme.condensedScaled(34))
      Text(
        "Trained on \(check.trainingCount) earlier eligible Arccos rounds. Tested on the next \(check.testCount) from \(check.firstTest.formatted(date: .abbreviated,time: .omitted)) to \(check.lastTest.formatted(date: .abbreviated,time: .omitted)). This check uses the full import, regardless of dashboard filters."
      )
      GameCard("Average absolute error") {
        GameLine("Personal model", strokeText(e.mae, digits: 3))
        GameLine("Lie and distance bands", strokeText(e.byBand, digits: 3))
        GameLine("Lie only", strokeText(e.byLie, digits: 3))
        Text(
          "Lower is better. All three use the same \(e.predicted) positions. The model beat distance bands in \(check.roundsBetter) of \(check.roundsCompared) comparable rounds."
        ).font(Theme.regular(15))
      }
      GameCard("Coverage and bias") {
        GameLine("Predicted", "\(e.predicted) of \(check.testShots) shots")
        GameLine("Average bias", strokeText(e.bias, digits: 2, signed: true))
        Text(
          "Positive bias means the model expected more strokes than you took. Missing positions or lies and distances beyond the fitted range have no estimate."
        ).font(Theme.regular(15))
      }
      GameCard("Results by lie") {
        ForEach(check.lies.keys.sorted(), id: \.self) { key in
          if let row = check.lies[key] {
            GameLine(key.capitalized, strokeText(row.mae, digits: 2) + " avg. error")
            Text(
              "\(check.trainSamples[key] ?? 0) training samples · \(row.predicted)/\(row.total) tested"
                + (row.predicted < 30 ? " · Limited data" : "")
            )
            .font(Theme.regular(14)).foregroundStyle(Theme.muted)
            Divider()
          }
        }
      }
      if let corr = check.correlation {
        GameCard("Shot comparison") {
          GameLine("Correlation with Arccos SG", strokeText(corr, digits: 2))
          Text(
            "Across \(check.matchedSG) matched shots. Correlation measures how the values move together. Each uses a different benchmark, and both use the same shot locations."
          ).font(Theme.regular(15))
        }
      }
      Text(
        "This is a historical check. Live estimates use all eligible imported rounds. They do not predict carry or confirm sensor accuracy."
      ).foregroundStyle(Theme.muted)
    }.navigationTitle("Personal model").navigationBarTitleDisplayMode(.inline)
  }
}

struct PracticeGoalCard: View {
  let rounds: [PlayRound]
  let recommendation: Skill?
  let source: String
  @AppStorage("practiceSkill") private var skill = ""
  @AppStorage("practiceStart") private var start = 0.0
  @AppStorage("practiceTarget") private var target = 0
  @State private var editing = false
  @State private var selection = Skill.approach
  @State private var date = Date()
  @State private var goal = 90

  private var since: Date { Date(timeIntervalSince1970: start) }

  var body: some View {
    BacklogSurfaceCard(
      title: "Practice goal",
      subtitle: target == 0
        ? "Set a scoring target and focus your warm-up."
        : "Since " + since.formatted(date: .abbreviated, time: .omitted)
    ) {
      if target > 0, let focus = Skill(rawValue: skill) {
        let progress = GoalProgress(rounds: rounds, since: since, target: target)
        FocusBanner(label: "Locked focus · \(focus.label)")
        HStack {
          GameNumber("Goal / 18", "\(target)")
          GameNumber("Scoring / 18", strokeText(progress.after.scoring))
          GameNumber("To goal", strokeText(progress.gap, signed: true))
        }
        GameLine(
          "Before / now",
          strokeText(progress.before.scoring) + " / " + strokeText(progress.after.scoring))
        if let change = progress.improvement {
          GameLine("Strokes saved / 18", strokeText(change, signed: true))
        }
        let earlier = progress.gain(focus, in: progress.before)
        let now = progress.gain(focus, in: progress.after)
        if earlier != nil || now != nil {
          GameLine(
            focus.label + " SG / 18",
            strokeText(earlier, signed: true) + " / " + strokeText(now, signed: true))
        }
        Text(
          "\(source) · Latest five eligible rounds on each side of the start date. \(progress.before.rounds.count) before, \(progress.after.rounds.count) since. Lower scores and higher SG are better."
        ).font(Theme.regular(14)).foregroundStyle(Theme.muted)
      }
      Button(target == 0 ? "Set practice goal" : "Edit goal") {
        selection = Skill(rawValue: skill) ?? recommendation ?? .approach
        date = target > 0 ? since : Date()
        let scoring = PlayerReport(rounds, limit: 5).scoring ?? 91
        goal = target > 0 ? target : max(45, min(180, Int(scoring.rounded()) - 1))
        editing = true
      }.frame(minHeight: 44).font(Theme.semiBold(16)).accessibilityIdentifier("practiceGoal")
    }.sheet(isPresented: $editing) {
      NavigationStack {
        GamePage {
          Text("Choose a gross score per 18 holes. The selected skill gets extra warm-up time.")
            .foregroundStyle(Theme.muted)
          Stepper("Target score · \(goal)", value: $goal, in: 45...180)
          DatePicker("Start date", selection: $date, in: ...Date(), displayedComponents: .date)
          Picker("Focus", selection: $selection) {
            ForEach(Skill.allCases, id: \.self) { value in Text(value.label).tag(value) }
          }.pickerStyle(.inline)
          PrimaryButton(title: "Save goal") {
            target = goal
            skill = selection.rawValue
            start = Calendar.current.startOfDay(for: date).timeIntervalSince1970
            editing = false
          }.accessibilityIdentifier("saveGoal")
          if target > 0 {
            Button("Clear goal", role: .destructive) {
              target = 0
              skill = ""
              start = 0
              editing = false
            }.frame(minHeight: 44)
          }
        }.navigationTitle("Practice goal").navigationBarTitleDisplayMode(.inline)
          .toolbar { Button("Cancel") { editing = false } }
      }.tint(Theme.green)
    }
  }
}

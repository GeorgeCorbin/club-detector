import SwiftUI
import UIKit

// MARK: - 4. Club Bag Gapping, Specs, Archive & Field Strike Labeler

// The same chart renders the real bag and the gallery. Only the gallery
// constructs example equipment, and no sample profile enters the history.
struct ClubGappingChartCard: View {
  let profiles: [ClubPerformance]
  let meters: Bool
  var preview = false
  @State private var mode = 0
  @State private var limit = 0
  private struct Row: Identifiable {
    let source: ClubPerformance
    let typical, low, high, gain: Double?
    let count: Int?
    var id: String { source.id }
  }

  static func samplePreview() -> Self {
    let demo = [
      ("Driver", 264), ("3 wood", 235), ("5 iron", 191), ("7 iron", 166), ("8 iron", 153),
      ("PW", 134), ("GW", 110),
    ]
    let profiles = demo.enumerated().map { i, item in
      let y = Double(item.1)
      let club = Equipment(
        id: String(i), name: item.0, make: nil, model: "Example", retired: i == 6,
        smart: y, low: y - 11, high: y + 9, longest: nil, sg: nil, sgCount: nil, bias: nil)
      let shots = (1...26).map { n in
        PlayShot(
          number: n, clubID: club.id, club: club.name, penalties: 0, recovery: false,
          skill: .approach, subskill: nil, lie: nil, endLie: nil, yards: nil, start: nil, end: nil,
          sg: Double(n % 9 - i) / 20, included: true, sampleSG: nil,
          sampleYards: y + Double(n - 13),
          toGreen: nil, remaining: nil)
      }
      return ClubPerformance(equipment: club, uses: shots)
    }
    return Self(profiles: profiles, meters: false, preview: true)
  }

  private var rows: [Row] {
    profiles.map { profile -> Row in
      let c = profile.equipment
      let m = profile.measured(last: limit)
      let sg = profile.performance(last: limit)
      return Row(
        source: profile, typical: mode == 1 ? m?.median : c.smart,
        low: mode == 1 ? m?.low : c.low, high: mode == 1 ? m?.high : c.high,
        gain: sg.mean, count: mode == 2 ? sg.count : mode == 1 ? m?.count : nil)
    }.sorted {
      if $0.typical == $1.typical { return $0.id < $1.id }
      return ($0.typical ?? -1) > ($1.typical ?? -1)
    }
  }

  var body: some View {
    let data = rows
    let active = data.filter { !$0.source.equipment.retired }
    let retired = data.filter { $0.source.equipment.retired }
    let maximum = max(1, data.flatMap { [$0.high, $0.typical] }.compactMap { $0 }.max() ?? 1)
    BacklogSurfaceCard(
      title: preview ? "Club gapping, specs & archive" : "Club gapping",
      subtitle: "Arccos · \(active.count) active · \(retired.count) retired"
    ) {
      YardageSegmentedControl(
        label: "Club view",
        options: [("Smart", 0), ("Measured", 1), ("Performance", 2)], selection: $mode)
      if mode != 0 {
        FilterChipStrip(
          options: [("Last 10", 10), ("Last 25", 25), ("All shots", 0)], selection: $limit)
      }
      Text(
        [
          "Smart Distance and range. Gaps compare each club with the one above it.",
          "Median total and middle 50% per club. Gaps need five included shots for both clubs.",
          "Mean strokes gained per recorded shot in eligible rounds. Open a club for published stats.",
        ][mode]
      ).font(Theme.regular(14)).foregroundStyle(Theme.muted)
      ForEach(Array(active.enumerated()), id: \.element.id) { i, row in
        link(row, above: i > 0 ? active[i - 1] : nil, maximum: maximum)
        Divider()
      }
      if !retired.isEmpty {
        DisclosureGroup("Retired equipment · \(retired.count)") {
          ForEach(retired) { row in link(row, above: nil, maximum: maximum) }
        }.font(Theme.semiBold(16))
      }
    }
  }

  @ViewBuilder private func link(_ row: Row, above: Row?, maximum: Double) -> some View {
    if preview {
      label(row, above: above, maximum: maximum)
    } else {
      NavigationLink {
        EquipmentReview(profile: row.source, meters: meters)
      } label: {
        label(row, above: above, maximum: maximum)
      }.buttonStyle(.plain).accessibilityIdentifier("equipment." + row.id)
    }
  }

  private func label(_ row: Row, above: Row?, maximum: Double) -> some View {
    let c = row.source.equipment
    let unit = meters ? "m" : "yd"
    let conversion = meters ? 0.9144 : 1.0
    return VStack(alignment: .leading, spacing: 6) {
      HStack(alignment: .firstTextBaseline, spacing: 7) {
        Text(c.name).font(Theme.semiBold(18)).lineLimit(1)
        Spacer(minLength: 0)
        if mode != 2, let a = above, let longer = a.typical, let y = row.typical,
          mode == 0 || ((a.count ?? 0) >= 5 && (row.count ?? 0) >= 5)
        {
          Text("\(strokeText((longer-y)*conversion,digits: 0)) \(unit) gap")
            .font(Theme.semiBold(13)).padding(.horizontal, 8).padding(.vertical, 4)
            .foregroundStyle(Theme.green).background(Theme.greenTint, in: Capsule())
        }
        Text(
          mode == 2
            ? strokeText(row.gain, digits: 3, signed: true)
            : golfDistance(row.typical, meters: meters)
        )
        .font(Theme.condensedScaled(25)).monospacedDigit()
        .foregroundStyle(mode == 2 && (row.gain ?? 0) < 0 ? Theme.flag : Theme.ink)
        if !preview { Image(systemName: "chevron.right").font(.caption) }
      }
      if mode != 2, let typical = row.typical {
        GeometryReader { g in
          let axis = max(0, g.size.width - 12) / maximum
          ZStack(alignment: .leading) {
            Capsule().fill(Theme.line.opacity(0.65)).frame(height: 7)
            if let low = row.low, let high = row.high, low <= high {
              Capsule().fill(Theme.greenTint).overlay(
                Capsule().strokeBorder(Theme.green, lineWidth: 1.5)
              )
              .frame(width: max(2, (high - low) * axis), height: 12).offset(x: 6 + low * axis)
            }
            Circle().fill(Theme.ink).frame(width: 12, height: 12).offset(x: typical * axis)
          }
        }.frame(height: 12)
      }
      HStack {
        Text(c.model ?? c.make ?? "Equipment " + c.id).lineLimit(1)
        Spacer()
        if let count = row.count { Text(count == 1 ? "1 shot" : "\(count) shots") }
        if mode != 2, let low = row.low, let high = row.high {
          Text("\(strokeText(low*conversion,digits:0))–\(golfDistance(high, meters:meters))")
        }
      }.font(Theme.regular(14)).foregroundStyle(Theme.muted)
    }.frame(minHeight: 48).contentShape(Rectangle())
  }
}

struct StrikeFieldLabelerCard: View {
  enum PocketLocation: String, CaseIterable {
    case frontLeft = "Front L"
    case frontRight = "Front R"
    case back = "Back"
    case bag = "On bag"
  }

  enum TrialEvent: String, CaseIterable {
    case ballStrike = "Ball strike"
    case practiceSwing = "Practice swing"
    case palmTap = "Palm tap"
    case turfContact = "Turf contact"
    case bagChatter = "Bag chatter"
  }

  @State private var pocket: PocketLocation = .frontLeft
  @State private var counts: [TrialEvent: Int] = [
    .ballStrike: 18, .practiceSwing: 12, .palmTap: 6, .turfContact: 5, .bagChatter: 9,
  ]

  var body: some View {
    let total = counts.values.reduce(0, +)
    BacklogSurfaceCard(
      title: "Pocket strike labeler & confusion summary",
      subtitle: "One-tap ground-truth tagging for strike separation and full-bag bench audits",
      badge: "\(total) labeled"
    ) {
      YardageSegmentedControl(
        label: "Phone placement",
        options: PocketLocation.allCases.map { ($0.rawValue, $0) },
        selection: $pocket
      )

      LazyVGrid(
        columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)],
        spacing: 8
      ) {
        ForEach(TrialEvent.allCases, id: \.self) { kind in
          let count = counts[kind, default: 0]
          Button {
            counts[kind, default: 0] += 1
            Haptics.play(.sampleAccepted)
          } label: {
            HStack {
              Text(kind.rawValue)
                .font(Theme.semiBold(15, relativeTo: .subheadline))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
              Spacer(minLength: 4)
              Text("\(count)")
                .font(Theme.condensedScaled(22, relativeTo: .headline))
                .monospacedDigit()
                .foregroundStyle(Theme.green)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 48)
            .background(Theme.paper, in: RoundedRectangle(cornerRadius: 10))
            .overlay(
              RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Theme.ink, lineWidth: 1.5)
            )
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("labelTrial.\(kind.rawValue)")
        }
      }

      HStack(spacing: 10) {
        benchStat(label: "True ID", value: "93%")
        benchStat(label: "Uncertain", value: "5%")
        benchStat(label: "Abstained", value: "2%")
        benchStat(label: "Latency", value: "0.9 s")
      }
    }
  }

  private func benchStat(label: String, value: String) -> some View {
    VStack(spacing: 2) {
      Text(value)
        .font(Theme.condensedScaled(24, relativeTo: .headline))
        .monospacedDigit()
        .foregroundStyle(Theme.ink)
      Text(label)
        .font(Theme.regular(12, relativeTo: .caption))
        .foregroundStyle(Theme.muted)
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 8)
    .background(Theme.greenTint, in: RoundedRectangle(cornerRadius: 10))
  }
}

// MARK: - 5. Player Dashboard, Strokes Gained, Dispersion & Hole Replay

struct PlayerDashboardCard: View {
  private let recentRounds: [(label: String, score: Int)] = [
    ("R1", 79), ("R2", 77), ("R3", 78), ("R4", 75), ("R5", 76), ("R6", 74),
  ]

  private let sgFacets: [(name: String, value: Double)] = [
    ("Driving", 0.4),
    ("Approach", -1.1),
    ("Short game", 0.2),
    ("Putting", 0.6),
  ]

  var body: some View {
    BacklogSurfaceCard(
      title: "Player goal & strokes gained",
      subtitle: "Rolling scoring average, distribution, facet breakdown, and locked focus",
      badge: "Goal · 75.0"
    ) {
      HStack(alignment: .lastTextBaseline) {
        VStack(alignment: .leading, spacing: 2) {
          Text("Scoring average (last 6)")
            .font(Theme.regular(14, relativeTo: .caption))
            .foregroundStyle(Theme.muted)
          Text("76.5")
            .font(Theme.condensedScaled(64, relativeTo: .largeTitle))
            .monospacedDigit()
            .foregroundStyle(Theme.ink)
        }
        Spacer()
        HStack(alignment: .bottom, spacing: 8) {
          ForEach(recentRounds, id: \.label) { r in
            VStack(spacing: 3) {
              Text("\(r.score)")
                .font(Theme.condensed(14))
                .foregroundStyle(Theme.ink)
              RoundedRectangle(cornerRadius: 4)
                .fill(r.score <= 75 ? Theme.green : Theme.ink.opacity(0.75))
                .frame(width: 18, height: CGFloat(max(14, (84 - r.score) * 4)))
              Text(r.label)
                .font(Theme.regular(11, relativeTo: .caption2))
                .foregroundStyle(Theme.muted)
            }
          }
        }
      }

      // Scoring distribution bar with color swatches
      VStack(alignment: .leading, spacing: 6) {
        HStack {
          legendSwatch(color: Theme.green, label: "Birdie+ 12%")
          Spacer()
          legendSwatch(color: Theme.mapGreen, label: "Par 54%")
          Spacer()
          legendSwatch(color: Theme.mapSand, label: "Bogey 26%")
          Spacer()
          legendSwatch(color: Theme.flag, label: "2+ 8%")
        }

        GeometryReader { geo in
          HStack(spacing: 2) {
            Rectangle().fill(Theme.green).frame(width: geo.size.width * 0.12)
            Rectangle().fill(Theme.mapGreen).frame(width: geo.size.width * 0.54)
            Rectangle().fill(Theme.mapSand).frame(width: geo.size.width * 0.26)
            Rectangle().fill(Theme.flag).frame(maxWidth: .infinity)
          }
          .clipShape(Capsule())
        }
        .frame(height: 10)
      }

      Divider().overlay(Theme.line)

      // Diverging strokes gained bars
      VStack(spacing: 8) {
        ForEach(sgFacets, id: \.name) { facet in
          HStack(spacing: 10) {
            Text(facet.name)
              .font(Theme.semiBold(15, relativeTo: .subheadline))
              .foregroundStyle(Theme.ink)
              .frame(width: 88, alignment: .leading)

            GeometryReader { geo in
              let mid = geo.size.width / 2
              let mag = min(mid - 4, CGFloat(abs(facet.value) / 2.0) * mid)
              ZStack(alignment: .leading) {
                Capsule().fill(Theme.line.opacity(0.6)).frame(height: 8)
                UnevenRoundedRectangle(
                  topLeadingRadius: facet.value >= 0 ? 0 : 5,
                  bottomLeadingRadius: facet.value >= 0 ? 0 : 5,
                  bottomTrailingRadius: facet.value >= 0 ? 5 : 0,
                  topTrailingRadius: facet.value >= 0 ? 5 : 0
                )
                .fill(facet.value >= 0 ? Theme.green : Theme.flag)
                .frame(width: max(8, mag), height: 10)
                .offset(x: facet.value >= 0 ? mid : mid - max(8, mag))
                Rectangle()
                  .fill(Theme.ink)
                  .frame(width: 2, height: 16)
                  .offset(x: mid - 1)
              }
            }
            .frame(height: 16)

            Text(String(format: "%+.1f", facet.value))
              .font(Theme.condensedScaled(22, relativeTo: .headline))
              .monospacedDigit()
              .foregroundStyle(facet.value >= 0 ? Theme.green : Theme.flag)
              .frame(width: 44, alignment: .trailing)
          }
        }
      }

      FocusBanner(label: "Practice focus · Approaches from 125–150 yd")
    }
  }

  private func legendSwatch(color: Color, label: String) -> some View {
    HStack(spacing: 4) {
      Circle()
        .fill(color)
        .frame(width: 8, height: 8)
        .overlay(Circle().strokeBorder(Theme.ink.opacity(0.25), lineWidth: 0.8))
      Text(label)
        .font(Theme.regular(12, relativeTo: .caption))
        .foregroundStyle(Theme.muted)
    }
  }
}

struct DispersionAndReplayCard: View {
  @State private var replayStep: Double = 2
  @State private var playing: Bool = false
  @State private var doubleSpeed: Bool = false

  private let scatterPoints: [CGPoint] = [
    CGPoint(x: 0.56, y: 0.44),
    CGPoint(x: 0.62, y: 0.53),
    CGPoint(x: 0.48, y: 0.39),
    CGPoint(x: 0.59, y: 0.58),
    CGPoint(x: 0.44, y: 0.51),
    CGPoint(x: 0.65, y: 0.47),
  ]

  private let holeShots: [(num: Int, club: String, lie: String, dist: String, prox: String)] = [
    (1, "Driver", "Tee", "261 yd", "134 yd"),
    (2, "8 iron", "Fairway", "128 yd", "18 ft"),
    (3, "Putter", "Green", "17 ft", "1 ft"),
    (4, "Putter", "Green", "1 ft", "Holed"),
  ]

  var body: some View {
    let activeShotIndex = min(holeShots.count - 1, max(0, Int(replayStep.rounded()) - 1))
    let current = holeShots[activeShotIndex]

    BacklogSurfaceCard(
      title: "Approach dispersion & hole replay",
      subtitle: "Lateral/depth miss pattern, shot proximity table, and animated timeline scrubber",
      badge: "7 iron · ±11 yd"
    ) {
      // 2D Dispersion plot
      Canvas { ctx, size in
        let rect = CGRect(origin: .zero, size: size)
        ctx.fill(Path(roundedRect: rect, cornerRadius: 12), with: .color(Theme.mapRough))
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let greenOval = CGRect(
          x: center.x - 62, y: center.y - 46, width: 124, height: 92
        )
        ctx.fill(Path(ellipseIn: greenOval), with: .color(Theme.mapGreen.opacity(0.65)))

        for r: CGFloat in [24, 52] {
          let ring = Path(
            ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
          )
          ctx.stroke(
            ring,
            with: .color(Theme.ink.opacity(0.28)),
            style: StrokeStyle(lineWidth: 1, dash: [4, 4])
          )
        }

        var axes = Path()
        axes.move(to: CGPoint(x: center.x, y: 10))
        axes.addLine(to: CGPoint(x: center.x, y: size.height - 10))
        axes.move(to: CGPoint(x: 16, y: center.y))
        axes.addLine(to: CGPoint(x: size.width - 16, y: center.y))
        ctx.stroke(axes, with: .color(Theme.ink.opacity(0.2)), lineWidth: 1)

        // Pin at origin
        let pinCircle = Path(
          ellipseIn: CGRect(x: center.x - 4, y: center.y - 4, width: 8, height: 8)
        )
        ctx.fill(pinCircle, with: .color(Theme.flag))

        for pt in scatterPoints {
          let p = CGPoint(x: pt.x * size.width, y: pt.y * size.height)
          let dot = Path(ellipseIn: CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10))
          ctx.fill(dot, with: .color(Theme.ink))
          ctx.stroke(dot, with: .color(Theme.paper), lineWidth: 1.8)
        }
      }
      .frame(height: 132)
      .overlay(
        RoundedRectangle(cornerRadius: 12)
          .strokeBorder(Theme.line, lineWidth: 1)
      )

      // Numbered shot table
      VStack(spacing: 0) {
        HStack {
          Text("#").frame(width: 22, alignment: .leading)
          Text("Club")
          Spacer()
          Text("Total (GPS)").frame(width: 78, alignment: .trailing)
          Text("To pin").frame(width: 62, alignment: .trailing)
        }
        .font(Theme.regular(13, relativeTo: .caption))
        .foregroundStyle(Theme.muted)
        .padding(.bottom, 4)

        Rectangle().fill(Theme.line).frame(height: 1)

        ForEach(holeShots, id: \.num) { s in
          let highlighted = s.num <= Int(replayStep.rounded())
          HStack {
            Text("\(s.num)")
              .font(Theme.condensed(18))
              .frame(width: 22, alignment: .leading)
            Text("\(s.club) · \(s.lie)")
              .font(Theme.semiBold(15, relativeTo: .subheadline))
            Spacer()
            Text(s.dist)
              .font(Theme.condensed(20))
              .frame(width: 78, alignment: .trailing)
            Text(s.prox)
              .font(Theme.regular(14, relativeTo: .caption))
              .foregroundStyle(Theme.muted)
              .frame(width: 62, alignment: .trailing)
          }
          .foregroundStyle(highlighted ? Theme.ink : Theme.muted.opacity(0.55))
          .frame(minHeight: 40)
          Rectangle().fill(Theme.line).frame(height: 1)
        }
      }

      // Hole replay scrubber
      VStack(spacing: 8) {
        HStack {
          Button {
            playing.toggle()
            if playing && replayStep >= 4 { replayStep = 1 }
          } label: {
            HStack(spacing: 6) {
              Image(systemName: playing ? "pause.fill" : "play.fill")
              Text(playing ? "Pause" : "Replay")
            }
            .font(Theme.semiBold(15, relativeTo: .subheadline))
            .foregroundStyle(Theme.paper)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Theme.ink, in: RoundedRectangle(cornerRadius: 10))
          }
          .buttonStyle(.plain)

          Text("Shot \(current.num): \(current.club) (\(current.dist))")
            .font(Theme.semiBold(14, relativeTo: .caption))
            .foregroundStyle(Theme.ink)
            .lineLimit(1)

          Spacer()

          ReplaySpeedButton(doubleSpeed: $doubleSpeed)
        }

        // High-contrast discrete shot step pills for outdoor thumb scrubbing
        HStack(spacing: 6) {
          ForEach(holeShots, id: \.num) { s in
            let selected = Int(replayStep.rounded()) == s.num
            Button {
              replayStep = Double(s.num)
            } label: {
              Text("S\(s.num)")
                .font(Theme.condensedScaled(18, relativeTo: .subheadline))
                .foregroundStyle(selected ? Theme.paper : Theme.ink)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(
                  selected ? Theme.ink : Theme.paper,
                  in: RoundedRectangle(cornerRadius: 8)
                )
                .overlay(
                  RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Theme.ink, lineWidth: selected ? 0 : 1.5)
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Jump to shot \(s.num)")
          }
        }
      }
    }
  }
}

// MARK: - 6. 18Birdies Scorecard Transfer, Offline Export & Listening Health

struct EighteenBirdiesTransferCard: View {
  let courseName: String
  let teeSet: TeeSet
  let roundLength: RoundLength
  let pars: [Int]
  let scores: [HoleScore]

  let numbers: [Int]
  let firstHole: Int
  let date: Date
  @State private var copiedConfirmation: Bool = false
  private var scheduled: [Int] { Array(roundLength.activeIndices(for: scores.count)) }

  init(
    courseName: String,
    teeSet: TeeSet,
    roundLength: RoundLength,
    pars: [Int],
    scores: [HoleScore], numbers: [Int]? = nil, date: Date = Date(), firstHole: Int? = nil
  ) {
    self.courseName = courseName
    self.teeSet = teeSet
    self.roundLength = roundLength
    self.pars = pars
    self.scores = scores
    self.numbers = numbers ?? scores.indices.map { $0 + 1 }
    self.firstHole = firstHole ?? self.numbers[roundLength.startingIndex(for: scores.count)]
    self.date = date
  }

  static func samplePreview() -> EighteenBirdiesTransferCard {
    let samplePars = [4, 4, 3, 5, 4, 4, 3, 5, 4, 4, 3, 4, 5, 4, 4, 3, 5, 4]
    let sampleScores: [HoleScore] =
      [
        HoleScore(strokes: 4, putts: 2),
        HoleScore(strokes: 5, putts: 2),
        HoleScore(strokes: 3, putts: 1),
        HoleScore(strokes: 5, putts: 2),
        HoleScore(strokes: 4, putts: 2),
        HoleScore(strokes: 4, putts: 2),
        HoleScore(strokes: 4, putts: 2),
        HoleScore(strokes: 5, putts: 2),
        HoleScore(strokes: 4, putts: 1),
      ] + Array(repeating: HoleScore(strokes: 0, putts: 2), count: 9)
    return EighteenBirdiesTransferCard(
      courseName: "Alfred “Tup” Holmes",
      teeSet: .white,
      roundLength: .eighteen,
      pars: samplePars,
      scores: sampleScores
    )
  }

  private var playedCount: Int {
    scheduled.filter { scores[$0].strokes > 0 }.count
  }

  private var grossTotal: Int {
    scheduled.map { scores[$0] }.reduce(0) { $0 + ($1.strokes > 0 ? $1.strokes : 0) }
  }

  private var puttsTotal: Int {
    scheduled.map { scores[$0] }.reduce(0) { $0 + ($1.strokes > 0 ? $1.putts : 0) }
  }

  var exportPayloadText: String {
    var lines = [
      "Yardage -> 18Birdies Past Round Companion",
      "Course: \(courseName) · Tees: \(teeSet.rawValue) · Format: \(roundLength.rawValue) · Start: \(firstHole)",
      "Date: \(date.formatted(date: .abbreviated, time: .omitted)) · Played: \(playedCount)/\(scheduled.count) · Gross: \(playedCount > 0 ? "\(grossTotal)" : "—") · Putts: \(playedCount > 0 ? "\(puttsTotal)" : "—")",
    ]
    for back in [false, true] {
      let list = scheduled.filter { (numbers[$0] > 9) == back }
      guard !list.isEmpty else { continue }
      let text = list.map { i in
        let s = scores[i]
        let value = s.strokes > 0 ? "\(s.strokes)(\(s.putts)p)" : "—"
        return "H\(numbers[i]):\(value)"
      }.joined(separator: " ")
      lines.append((back ? "Back 9  " : "Front 9  ") + text)
    }
    return lines.joined(separator: "\n")
  }

  var body: some View {
    BacklogSurfaceCard(
      title: "18Birdies scorecard",
      subtitle:
        "Copy or share scores for manual entry.",
      badge: "Manual"
    ) {
      HStack {
        VStack(alignment: .leading, spacing: 2) {
          Text(courseName)
            .font(Theme.semiBold(17))
            .foregroundStyle(Theme.ink)
          Text(
            "\(teeSet.rawValue) tees · Start Hole \(firstHole) · \(playedCount)/\(scheduled.count) holes"
          )
          .font(Theme.regular(14, relativeTo: .caption))
          .foregroundStyle(Theme.muted)
        }
        Spacer()
      }
      let front = scheduled.filter { numbers[$0] <= 9 }
      let back = scheduled.filter { numbers[$0] > 9 }
      if !front.isEmpty { nineGrid(title: "Front 9", indices: front) }
      if !back.isEmpty { nineGrid(title: "Back 9", indices: back) }

      HStack(spacing: 10) {
        SecondaryButton(title: copiedConfirmation ? "Copied grid" : "Copy grid") {
          UIPasteboard.general.string = exportPayloadText
          copiedConfirmation = true
          Haptics.play(.shotSaved)
        }
        .accessibilityIdentifier(copiedConfirmation ? "Copied grid" : "copy18BirdiesButton")

        ShareLink(item: exportPayloadText) {
          Text("Share round")
            .font(Theme.semiBold(17))
            .foregroundStyle(Theme.paper)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Theme.ink, in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("export18BirdiesShareButton")
      }
    }
  }

  private func nineGrid(title: String, indices: [Int]) -> some View {
    let list = Array(indices)
    let subStrokes = list.reduce(0) { $0 + (scores[$1].strokes > 0 ? scores[$1].strokes : 0) }
    let subPlayed = list.contains { scores[$0].strokes > 0 }

    return VStack(alignment: .leading, spacing: 4) {
      HStack {
        Text(title)
          .font(Theme.semiBold(14, relativeTo: .caption))
          .foregroundStyle(Theme.muted)
        Spacer()
        Text(subPlayed ? "Gross \(subStrokes)" : "Unplayed")
          .font(Theme.semiBold(14, relativeTo: .caption))
          .foregroundStyle(Theme.ink)
      }

      HStack(spacing: 4) {
        ForEach(list, id: \.self) { i in
          let s = scores[i].strokes
          let p = pars.indices.contains(i) ? pars[i] : 4
          VStack(spacing: 2) {
            Text("\(numbers[i])")
              .font(Theme.regular(11, relativeTo: .caption2))
              .foregroundStyle(Theme.muted)
            Text(s > 0 ? "\(s)" : "—")
              .font(Theme.condensed(20))
              .foregroundStyle(s > 0 && s < p ? Theme.green : (s > 0 ? Theme.ink : Theme.muted))
            Text(s > 0 ? "\(scores[i].putts)p" : " ")
              .font(Theme.regular(11, relativeTo: .caption2))
              .foregroundStyle(Theme.muted)
          }
          .frame(maxWidth: .infinity, minHeight: 52)
          .background(
            s > 0 ? Theme.greenTint.opacity(0.55) : Theme.paper,
            in: RoundedRectangle(cornerRadius: 8)
          )
          .overlay(
            RoundedRectangle(cornerRadius: 8)
              .strokeBorder(Theme.line, lineWidth: 1)
          )
        }
      }
    }
  }
}

struct ListeningHealthCard: View {
  let status: String
  let input: String?
  let rate: String?
  let thermal: String
  let note: String?

  var body: some View {
    BacklogSurfaceCard(
      title: "Listening status", subtitle: input ?? "No active microphone", badge: status
    ) {
      HStack(spacing: 12) {
        healthMetric(title: "Input rate", value: rate ?? "—")
        healthMetric(title: "Thermal", value: thermal)
      }
      if let note {
        Text(note).font(Theme.regular(14)).foregroundStyle(Theme.muted)
      }
    }
  }

  private func healthMetric(title: String, value: String) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(value)
        .font(Theme.condensedScaled(24, relativeTo: .headline))
        .foregroundStyle(Theme.ink)
      Text(title)
        .font(Theme.regular(12, relativeTo: .caption))
        .foregroundStyle(Theme.muted)
    }
    .padding(10)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Theme.greenTint.opacity(0.55), in: RoundedRectangle(cornerRadius: 10))
  }
}

struct ReplaySpeedButton: View {
  @Binding var doubleSpeed: Bool
  var body: some View {
    Button(doubleSpeed ? "2×" : "1×") {
      doubleSpeed.toggle()
    }
    .font(Theme.condensedScaled(20, relativeTo: .headline))
    .foregroundStyle(Theme.ink)
    .frame(width: 44, height: 44)
    .background(
      RoundedRectangle(cornerRadius: 10)
        .strokeBorder(Theme.ink, lineWidth: 1.5)
    )
    .buttonStyle(.plain)
    .accessibilityLabel("Replay speed \(doubleSpeed ? "2x" : "1x")")
  }
}

struct FocusBanner: View {
  let label: String
  var body: some View {
    HStack(spacing: 8) {
      Image(systemName: "scope").foregroundStyle(Theme.green)
      Text(label).font(Theme.semiBold(15)).foregroundStyle(Theme.ink)
    }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
      .background(Theme.greenTint, in: RoundedRectangle(cornerRadius: 10))
  }
}

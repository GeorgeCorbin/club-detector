import SwiftUI
import UIKit

// MARK: - 4. Club Bag Gapping, Specs, Archive & Field Strike Labeler

struct ClubGappingChartCard: View {
  enum MetricMode: String, CaseIterable {
    case distance = "Distance"
    case performance = "Performance"
  }

  enum SampleWindow: String, CaseIterable {
    case last10 = "Last 10"
    case last25 = "Last 25"
    case all = "All shots"
  }

  @State private var mode: MetricMode = .distance
  @State private var window: SampleWindow = .last25
  @State private var showArchived: Bool = false

  private struct ClubSpecProfile: Identifiable {
    let id: String
    let club: String
    let spec: String
    let shots: Int
    let minYd: Int
    let typicalYd: Int
    let maxYd: Int
    let strokesGained: String
    let missBias: String
  }

  private let profiles: [ClubSpecProfile] = [
    ClubSpecProfile(
      id: "dr", club: "Driver", spec: "TSR3 · 9.0°", shots: 28,
      minYd: 242, typicalYd: 264, maxYd: 281, strokesGained: "+0.22", missBias: "6 yd R"
    ),
    ClubSpecProfile(
      id: "3w", club: "3 wood", spec: "TSR2 · 15.0°", shots: 14,
      minYd: 221, typicalYd: 235, maxYd: 246, strokesGained: "+0.08", missBias: "3 yd L"
    ),
    ClubSpecProfile(
      id: "5i", club: "5 iron", spec: "T150 · 25.0°", shots: 19,
      minYd: 181, typicalYd: 191, maxYd: 199, strokesGained: "-0.11", missBias: "4 yd R"
    ),
    ClubSpecProfile(
      id: "7i", club: "7 iron", spec: "T150 · 32.0°", shots: 34,
      minYd: 158, typicalYd: 166, maxYd: 173, strokesGained: "+0.31", missBias: "2 yd L"
    ),
    ClubSpecProfile(
      id: "8i", club: "8 iron", spec: "T150 · 36.0°", shots: 31,
      minYd: 145, typicalYd: 153, maxYd: 160, strokesGained: "+0.19", missBias: "1 yd R"
    ),
    ClubSpecProfile(
      id: "pw", club: "PW", spec: "Vokey · 46.0°", shots: 29,
      minYd: 121, typicalYd: 128, maxYd: 134, strokesGained: "+0.25", missBias: "Center"
    ),
  ]

  var body: some View {
    BacklogSurfaceCard(
      title: "Club gapping, specs & archive",
      subtitle: "Total (GPS) range bars, loft metadata, side-by-side gap check, and retired clubs",
      badge: "7i / 8i · 13 yd gap"
    ) {
      YardageSegmentedControl(
        label: "Club view mode",
        options: MetricMode.allCases.map { ($0.rawValue, $0) },
        selection: $mode
      )

      HStack(spacing: 8) {
        ForEach(SampleWindow.allCases, id: \.self) { tab in
          let active = window == tab
          Button {
            window = tab
          } label: {
            Text(tab.rawValue)
              .font(Theme.semiBold(14, relativeTo: .caption))
              .foregroundStyle(active ? Theme.paper : Theme.ink)
              .frame(maxWidth: .infinity, minHeight: 40)
              .background(
                active ? Theme.ink : Theme.paper,
                in: RoundedRectangle(cornerRadius: 9)
              )
              .overlay(
                RoundedRectangle(cornerRadius: 9)
                  .strokeBorder(Theme.ink, lineWidth: active ? 0 : 1.5)
              )
          }
          .buttonStyle(.plain)
        }
      }

      VStack(spacing: 10) {
        ForEach(profiles) { item in
          VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
              Text(item.club)
                .font(Theme.semiBold(17))
                .foregroundStyle(Theme.ink)
              Text("· \(item.spec) · \(item.shots) shots")
                .font(Theme.regular(13, relativeTo: .caption))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
              Spacer()
              if mode == .distance {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                  Text("\(item.minYd)–\(item.maxYd)")
                    .font(Theme.regular(12, relativeTo: .caption2))
                    .foregroundStyle(Theme.muted)
                    .monospacedDigit()
                  Text("\(item.typicalYd) yd")
                    .font(Theme.condensedScaled(26, relativeTo: .title3))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                }
              } else {
                Text("\(item.strokesGained) SG · \(item.missBias)")
                  .font(Theme.semiBold(14, relativeTo: .caption))
                  .foregroundStyle(
                    item.strokesGained.hasPrefix("+") ? Theme.green : Theme.flag
                  )
              }
            }

            if mode == .distance {
              GeometryReader { geo in
                let axisMin = 105.0
                let axisSpan = 185.0
                let startX =
                  CGFloat(max(0, Double(item.minYd) - axisMin) / axisSpan) * geo.size.width
                let endX =
                  CGFloat(min(1, max(0, Double(item.maxYd) - axisMin) / axisSpan)) * geo.size.width
                let typX =
                  CGFloat(min(1, max(0, Double(item.typicalYd) - axisMin) / axisSpan))
                  * geo.size.width

                ZStack(alignment: .leading) {
                  Capsule()
                    .fill(Theme.line.opacity(0.65))
                    .frame(height: 8)
                  Capsule()
                    .fill(Theme.greenTint)
                    .overlay(Capsule().strokeBorder(Theme.green, lineWidth: 1.5))
                    .frame(width: max(22, endX - startX), height: 12)
                    .offset(x: startX)
                  Circle()
                    .fill(Theme.ink)
                    .frame(width: 10, height: 10)
                    .offset(x: max(0, typX - 5))
                }
              }
              .frame(height: 14)
            }
          }
          .padding(.vertical, 3)
          Rectangle().fill(Theme.line).frame(height: 1)
        }
      }

      Button {
        showArchived.toggle()
      } label: {
        HStack {
          Text("Archived clubs (2 preserved)")
            .font(Theme.semiBold(15, relativeTo: .subheadline))
            .foregroundStyle(Theme.ink)
          Spacer()
          Image(systemName: showArchived ? "chevron.up" : "chevron.down")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Theme.muted)
        }
        .frame(minHeight: 44)
      }
      .buttonStyle(.plain)

      if showArchived {
        VStack(alignment: .leading, spacing: 6) {
          Text("3 hybrid · G425 19° · Archived Nov 2026 · 41 shots preserved")
          Text("GW · SM9 50° · Archived Oct 2026 · 63 shots preserved")
        }
        .font(Theme.regular(13, relativeTo: .caption))
        .foregroundStyle(Theme.muted)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.greenTint.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
      }
    }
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

      HStack(spacing: 8) {
        Image(systemName: "scope")
          .foregroundStyle(Theme.green)
        Text("Locked focus: Approaches 125–150 yd · Est. +1.1 strokes/round")
          .font(Theme.semiBold(14, relativeTo: .caption))
          .foregroundStyle(Theme.ink)
      }
      .padding(10)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Theme.greenTint, in: RoundedRectangle(cornerRadius: 10))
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

  @State private var accountConnected: Bool = false
  @State private var copiedConfirmation: Bool = false
  @State private var transferStatusNote: String? = nil

  init(
    courseName: String,
    teeSet: TeeSet,
    roundLength: RoundLength,
    pars: [Int],
    scores: [HoleScore]
  ) {
    self.courseName = courseName
    self.teeSet = teeSet
    self.roundLength = roundLength
    self.pars = pars
    self.scores = scores
  }

  static func samplePreview() -> EighteenBirdiesTransferCard {
    let samplePars = [4, 4, 3, 5, 4, 4, 3, 5, 4, 4, 3, 4, 5, 4, 4, 3, 5, 4]
    let sampleScores: [HoleScore] = [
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
    scores.filter { $0.strokes > 0 }.count
  }

  private var grossTotal: Int {
    scores.reduce(0) { $0 + ($1.strokes > 0 ? $1.strokes : 0) }
  }

  private var puttsTotal: Int {
    scores.reduce(0) { $0 + ($1.strokes > 0 ? $1.putts : 0) }
  }

  var exportPayloadText: String {
    var lines = [
      "Yardage -> 18Birdies Past Round Companion",
      "Course: \(courseName) · Tees: \(teeSet.rawValue) · Format: \(roundLength.rawValue)",
      "Date: \(Date().formatted(date: .abbreviated, time: .omitted)) · Played: \(playedCount)/\(scores.count) · Gross: \(playedCount > 0 ? "\(grossTotal)" : "—") · Putts: \(playedCount > 0 ? "\(puttsTotal)" : "—")",
    ]
    let frontRange = 0..<min(9, scores.count)
    let frontText = frontRange.map { i in
      let s = scores[i].strokes
      return "H\(i + 1):\(s > 0 ? "\(s)(\(scores[i].putts)p)" : "—")"
    }.joined(separator: " ")
    lines.append("Front 9: " + frontText)
    if scores.count > 9 {
      let backRange = 9..<min(18, scores.count)
      let backText = backRange.map { i in
        let s = scores[i].strokes
        return "H\(i + 1):\(s > 0 ? "\(s)(\(scores[i].putts)p)" : "—")"
      }.joined(separator: " ")
      lines.append("Back 9:  " + backText)
    }
    return lines.joined(separator: "\n")
  }

  var body: some View {
    BacklogSurfaceCard(
      title: "Send to 18Birdies & round export",
      subtitle:
        "Preserves Front/Back 9 numbering, separates unplayed holes from zero, and avoids retyping",
      badge: accountConnected ? "18Birdies linked" : "Manual companion"
    ) {
      HStack {
        VStack(alignment: .leading, spacing: 2) {
          Text(courseName)
            .font(Theme.semiBold(17))
            .foregroundStyle(Theme.ink)
          Text(
            "\(teeSet.rawValue) tees · Start Hole \(roundLength == .backNine ? 10 : 1) · \(playedCount)/\(scores.count) holes"
          )
          .font(Theme.regular(14, relativeTo: .caption))
          .foregroundStyle(Theme.muted)
        }
        Spacer()
        Button(accountConnected ? "Disconnect" : "Connect") {
          accountConnected.toggle()
          transferStatusNote =
            accountConnected
            ? "Account staged locally. Direct 18Birdies write API remains unconfirmed; manual entry strip is ready."
            : nil
        }
        .font(Theme.semiBold(14, relativeTo: .caption))
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(
          RoundedRectangle(cornerRadius: 8)
            .strokeBorder(Theme.ink, lineWidth: 1.5)
        )
        .buttonStyle(.plain)
      }

      nineGrid(title: "Front 9", indices: 0..<min(9, scores.count))
      if scores.count > 9 {
        nineGrid(title: "Back 9", indices: 9..<min(18, scores.count))
      }

      if let note = transferStatusNote {
        Text(note)
          .font(Theme.regular(13, relativeTo: .caption))
          .foregroundStyle(Theme.green)
          .padding(10)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(Theme.greenTint, in: RoundedRectangle(cornerRadius: 10))
      }

      HStack(spacing: 10) {
        SecondaryButton(title: copiedConfirmation ? "Copied grid" : "Copy grid") {
          UIPasteboard.general.string = exportPayloadText
          copiedConfirmation = true
          Haptics.play(.shotSaved)
        }
        .accessibilityIdentifier("copy18BirdiesButton")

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

  private func nineGrid(title: String, indices: Range<Int>) -> some View {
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
            Text("\(i + 1)")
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
  @State private var pauseOnGreen: Bool = true
  @State private var autoResumeAfterCall: Bool = true

  var body: some View {
    BacklogSurfaceCard(
      title: "4-hour round health & audio route",
      subtitle: "On-device 48 kHz monitoring, route-change recovery, and battery guardrails",
      badge: "48 kHz · Ready"
    ) {
      HStack(spacing: 12) {
        healthMetric(title: "Input route", value: "Bottom mic")
        healthMetric(title: "4h est. drain", value: "~18%")
        healthMetric(title: "Thermal", value: "Nominal")
      }

      Toggle(isOn: $pauseOnGreen) {
        VStack(alignment: .leading, spacing: 2) {
          Text("Pause ultrasonic FFT on the green")
            .font(Theme.semiBold(16))
            .foregroundStyle(Theme.ink)
          Text("Saves battery inside 25 yd of the cup while keeping putts editable")
            .font(Theme.regular(13, relativeTo: .caption))
            .foregroundStyle(Theme.muted)
        }
      }
      .tint(Theme.green)

      Toggle(isOn: $autoResumeAfterCall) {
        VStack(alignment: .leading, spacing: 2) {
          Text("Prompt to resume after calls or route changes")
            .font(Theme.semiBold(16))
            .foregroundStyle(Theme.ink)
          Text("Flags AirPods/Bluetooth disconnects when 48 kHz input drops")
            .font(Theme.regular(13, relativeTo: .caption))
            .foregroundStyle(Theme.muted)
        }
      }
      .tint(Theme.green)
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

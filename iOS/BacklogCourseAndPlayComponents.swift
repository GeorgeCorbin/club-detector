import SwiftUI

// MARK: - Shared Outdoor Card Chrome

struct BacklogSurfaceCard<Content: View>: View {
  let title: String
  var subtitle: String? = nil
  var badge: String? = nil
  var badgeTone: Color = Theme.green
  @ViewBuilder let content: () -> Content

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .top, spacing: 10) {
        VStack(alignment: .leading, spacing: 2) {
          Text(title)
            .font(Theme.semiBold(18))
            .foregroundStyle(Theme.ink)
          if let subtitle {
            Text(subtitle)
              .font(Theme.regular(14, relativeTo: .subheadline))
              .foregroundStyle(Theme.muted)
          }
        }
        Spacer(minLength: 8)
        if let badge {
          Text(badge)
            .font(Theme.semiBold(13, relativeTo: .caption))
            .foregroundStyle(badgeTone)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
              badgeTone == Theme.flag ? Theme.flagTint : Theme.greenTint,
              in: Capsule()
            )
            .overlay(
              Capsule().strokeBorder(badgeTone.opacity(0.35), lineWidth: 1)
            )
        }
      }

      content()
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Theme.paper, in: RoundedRectangle(cornerRadius: 14))
    .overlay(
      RoundedRectangle(cornerRadius: 14)
        .strokeBorder(Theme.line, lineWidth: 1.5)
    )
  }
}

struct FilterChipStrip<Value: Hashable>: View {
  let options: [(title: String, value: Value)]
  @Binding var selection: Value

  var body: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 8) {
        ForEach(Array(options.enumerated()), id: \.offset) { _, item in
          let active = selection == item.value
          Button {
            selection = item.value
          } label: {
            Text(item.title)
              .font(Theme.semiBold(15, relativeTo: .subheadline))
              .foregroundStyle(active ? Theme.paper : Theme.ink)
              .padding(.horizontal, 14)
              .frame(minHeight: 44)
              .background(
                active ? Theme.ink : Theme.paper,
                in: RoundedRectangle(cornerRadius: 10)
              )
              .overlay(
                RoundedRectangle(cornerRadius: 10)
                  .strokeBorder(Theme.ink, lineWidth: active ? 0 : 1.5)
              )
              .contentShape(RoundedRectangle(cornerRadius: 10))
          }
          .buttonStyle(.plain)
          .accessibilityAddTraits(active ? .isSelected : [])
        }
      }
      .padding(.horizontal, 2)
      .padding(.vertical, 3)
    }
  }
}

// MARK: - 1. Pre-Round Discovery, Resume & Warm-Up Components

struct ActiveRoundResumeCard: View {
  let courseName: String
  let currentHole: Int
  let grossStrokes: Int
  let relationToPar: Int
  let holesScored: Int
  let totalHoles: Int
  let onResume: () -> Void
  var onFinish: (() -> Void)? = nil
  var pendingCount: Int = 0
  var useStickyResume = false
  let onDiscard: () -> Void

  @State private var confirmingDiscard = false

  private var relationText: String {
    if holesScored == 0 || relationToPar == 0 { return "E" }
    return relationToPar > 0 ? "+\(relationToPar)" : "\(relationToPar)"
  }

  var body: some View {
    BacklogSurfaceCard(
      title: "Round in progress",
      subtitle: "\(courseName) · \(holesScored) of \(totalHoles) scored",
      badge: "Hole \(currentHole)"
    ) {
      HStack(alignment: .lastTextBaseline) {
        VStack(alignment: .leading, spacing: 2) {
          Text("Current gross")
            .font(Theme.regular(14, relativeTo: .caption))
            .foregroundStyle(Theme.muted)
          HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(holesScored == 0 ? "—" : "\(grossStrokes)")
              .font(Theme.condensedScaled(44, relativeTo: .largeTitle))
              .monospacedDigit()
              .foregroundStyle(Theme.ink)
            Text(holesScored == 0 ? "" : "(\(relationText))")
              .font(Theme.condensedScaled(28, relativeTo: .title2))
              .foregroundStyle(relationToPar < 0 ? Theme.green : Theme.muted)
          }
        }
        Spacer()
        VStack(alignment: .trailing, spacing: 2) {
          Text("Pending shots")
            .font(Theme.regular(14, relativeTo: .caption))
            .foregroundStyle(Theme.muted)
          Text("\(pendingCount) to review")
            .font(Theme.semiBold(15, relativeTo: .subheadline))
            .foregroundStyle(Theme.green)
        }
      }

      if let onFinish {
        PrimaryButton(title: "Resume Hole \(currentHole)", action: onResume)
        HStack(spacing: 10) {
          SecondaryButton(title: "Finish round", action: onFinish)
          SecondaryButton(title: "Discard", roleColor: Theme.flag) { confirmingDiscard = true }
        }
      } else {
        HStack {
          if !useStickyResume {
            PrimaryButton(title: "Resume Hole \(currentHole)", action: onResume)
          } else {
            Text("Ready to resume").font(Theme.semiBold(15)).foregroundStyle(Theme.green)
            Spacer()
          }
          Menu {
            Button("Discard round", role: .destructive) { confirmingDiscard = true }
          } label: {
            Image(systemName: "ellipsis.circle").font(.title2).frame(width: 48, height: 48)
          }.accessibilityLabel("Round options")
        }
      }
    }
    .confirmationDialog(
      "Permanently discard the round at \(courseName) and all its revisions?",
      isPresented: $confirmingDiscard,
      titleVisibility: .visible
    ) {
      Button("Discard round", role: .destructive, action: onDiscard)
      Button("Keep round", role: .cancel) {}
    }
  }
}

struct CourseFacilityCard: View {
  enum ListFilter: String, CaseIterable {
    case nearby = "Nearby"
    case recent = "Recent"
    case saved = "Saved"
    case nineHole = "9H"
    case verified = "Maps"
  }

  @State private var filter: ListFilter = .nearby
  @State private var favoriteIDs: Set<String> = ["w34772857"]
  @State private var selectedLayout: String = "18 holes"
  @State private var showPlacementGuide = true

  private struct SampleFacility: Identifiable {
    let id: String
    let name: String
    let city: String
    let distanceMiles: String
    let par: Int
    let hasGreenPolygons: Bool
    let layouts: [String]
  }

  private let facilities: [SampleFacility] = [
    SampleFacility(
      id: "w34772857",
      name: "Alfred “Tup” Holmes",
      city: "Atlanta, GA",
      distanceMiles: "2.4 mi",
      par: 72,
      hasGreenPolygons: true,
      layouts: ["18 holes", "Front 9", "Back 9"]
    ),
    SampleFacility(
      id: "w34772909",
      name: "Chastain Park",
      city: "Atlanta, GA",
      distanceMiles: "6.1 mi",
      par: 71,
      hasGreenPolygons: true,
      layouts: ["18 holes", "North 9"]
    ),
    SampleFacility(
      id: "candler9",
      name: "Candler Park",
      city: "Atlanta, GA",
      distanceMiles: "4.0 mi",
      par: 31,
      hasGreenPolygons: false,
      layouts: ["9 holes"]
    ),
  ]

  private var filteredFacilities: [SampleFacility] {
    switch filter {
    case .nearby, .recent: return facilities
    case .saved: return facilities.filter { favoriteIDs.contains($0.id) }
    case .nineHole: return facilities.filter { $0.layouts.contains("9 holes") }
    case .verified: return facilities.filter(\.hasGreenPolygons)
    }
  }

  var body: some View {
    BacklogSurfaceCard(
      title: "Course discovery & pocket readiness",
      subtitle: "Favorites, green-map badges, multi-layout picker, and off-course advisory",
      badge: "Offline pack"
    ) {
      HStack(spacing: 6) {
        ForEach(ListFilter.allCases, id: \.self) { tab in
          let active = filter == tab
          Button {
            filter = tab
          } label: {
            Text(tab.rawValue)
              .font(Theme.semiBold(14, relativeTo: .caption))
              .lineLimit(1)
              .minimumScaleFactor(0.75)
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

      VStack(spacing: 0) {
        ForEach(filteredFacilities) { item in
          let saved = favoriteIDs.contains(item.id)
          VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
              VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                  .font(Theme.semiBold(17))
                  .foregroundStyle(Theme.ink)
                Text(
                  "\(item.city) · \(item.distanceMiles) · "
                    + (item.hasGreenPolygons ? "Green & hazard map" : "Green centers only")
                )
                .font(Theme.regular(14, relativeTo: .subheadline))
                .foregroundStyle(item.hasGreenPolygons ? Theme.green : Theme.muted)
              }
              Spacer()
              Text("Par \(item.par)")
                .font(Theme.condensedScaled(26, relativeTo: .title3))
                .foregroundStyle(Theme.ink)

              CourseHeart(name: item.name, saved: saved) {
                if saved { favoriteIDs.remove(item.id) } else { favoriteIDs.insert(item.id) }
              }
            }

            if item.id == "w34772857" {
              YardageSegmentedControl(
                label: "Course layout",
                options: item.layouts.map { ($0, $0) },
                selection: $selectedLayout
              )
            }
          }
          .padding(.vertical, 10)
          Rectangle().fill(Theme.line).frame(height: 1)
        }
      }

      if showPlacementGuide {
        HStack(alignment: .top, spacing: 10) {
          Image(systemName: "iphone.gen3.radiowaves.left.and.right")
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(Theme.green)
            .padding(.top, 2)
          VStack(alignment: .leading, spacing: 3) {
            Text("Away from course · Pocket tip")
              .font(Theme.semiBold(15, relativeTo: .subheadline))
              .foregroundStyle(Theme.ink)
            Text(
              "Keep your iPhone in your front lead pocket with the bottom microphone unobstructed for best tag recognition."
            )
            .font(Theme.regular(14, relativeTo: .caption))
            .foregroundStyle(Theme.muted)
          }
          Spacer()
          Button("Got it") {
            showPlacementGuide = false
          }
          .font(Theme.semiBold(14, relativeTo: .caption))
          .foregroundStyle(Theme.green)
          .frame(minWidth: 44, minHeight: 44)
          .buttonStyle(.plain)
        }
        .padding(12)
        .background(Theme.greenTint, in: RoundedRectangle(cornerRadius: 10))
      }
    }
  }
}

struct PreRoundWarmupCard: View {
  @State private var startingHole: Int = 1
  @State private var tournamentMode: Bool = false
  var body: some View {
    BacklogSurfaceCard(
      title: "Extended round setup & warm-up",
      subtitle: "Starting hole, rules mode, equipment tags, and pre-round range plan",
      badge: tournamentMode ? "Tournament" : "Casual"
    ) {
      StepperRow(
        title: "Starting hole",
        detail: "Shotgun or back-nine start",
        valueText: "\(startingHole)",
        canDecrement: startingHole > 1,
        decrement: { startingHole = max(1, startingHole - 1) },
        increment: { startingHole = min(18, startingHole + 1) }
      )

      YardageSegmentedControl(
        label: "Round format",
        options: [("Casual (Plays-like on)", false), ("Tournament (Raw only)", true)],
        selection: $tournamentMode
      )

      HStack(spacing: 8) {
        equipmentChip(icon: "waveform", text: "Phone mic · 14 tags")
        equipmentChip(icon: "circle.dotted", text: "Pro V1")
      }

      Divider().overlay(Theme.line)

      WarmupPlan(focus: .approach, tagCount: 14, preview: true)
    }
  }

  private func equipmentChip(icon: String, text: String) -> some View {
    HStack(spacing: 6) {
      Image(systemName: icon)
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(Theme.green)
      Text(text)
        .font(Theme.semiBold(14, relativeTo: .caption))
        .foregroundStyle(Theme.ink)
        .lineLimit(1)
    }
    .padding(.horizontal, 12)
    .frame(maxWidth: .infinity, minHeight: 40)
    .background(Theme.greenTint, in: RoundedRectangle(cornerRadius: 8))
  }
}

// MARK: - 2. On-Course Plays-Like Yardage, Hazard Carries & Green Calibration

struct PlaysLikeYardageCard: View {
  @State private var showAdjusted: Bool = true

  var body: some View {
    BacklogSurfaceCard(
      title: "Plays-like yardage & club suggestion",
      subtitle: "Keeps raw GPS distances distinct from slope, wind, and air-density adjustments",
      badge: "Recommend · 6 iron"
    ) {
      YardageSegmentedControl(
        label: "Yardage mode",
        options: [("Plays like", true), ("Raw GPS", false)],
        selection: $showAdjusted
      )

      HStack(alignment: .lastTextBaseline, spacing: 8) {
        yardageCol(
          label: "Front",
          primary: showAdjusted ? 151 : 142,
          secondary: showAdjusted ? "Raw 142" : "Plays 151",
          large: false
        )
        yardageCol(
          label: "Center",
          primary: showAdjusted ? 165 : 156,
          secondary: showAdjusted ? "Raw 156 · Gust 170" : "Plays 165",
          large: true
        )
        yardageCol(
          label: "Back",
          primary: showAdjusted ? 178 : 169,
          secondary: showAdjusted ? "Raw 169" : "Plays 178",
          large: false
        )
      }

      HStack(spacing: 8) {
        factorPill(title: "Wind", delta: "+6 yd", detail: "11 mph head")
        factorPill(title: "Slope", delta: "+4 yd", detail: "+12 ft up")
        factorPill(title: "Air", delta: "-1 yd", detail: "78°F · 980 ft")
      }
    }
  }

  private func yardageCol(label: String, primary: Int, secondary: String, large: Bool) -> some View
  {
    VStack(spacing: 2) {
      Text("\(primary)")
        .font(Theme.condensedScaled(large ? 64 : 34, relativeTo: .largeTitle))
        .monospacedDigit()
        .foregroundStyle(Theme.ink)
      Text(label)
        .font(Theme.semiBold(14, relativeTo: .caption))
        .foregroundStyle(Theme.ink)
      Text(secondary)
        .font(Theme.regular(12, relativeTo: .caption2))
        .foregroundStyle(Theme.muted)
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }
    .frame(maxWidth: .infinity)
  }

  private func factorPill(title: String, delta: String, detail: String) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      HStack(spacing: 4) {
        Text(title)
          .font(Theme.regular(13, relativeTo: .caption))
          .foregroundStyle(Theme.muted)
        Spacer(minLength: 2)
        Text(delta)
          .font(Theme.condensedScaled(18, relativeTo: .subheadline))
          .foregroundStyle(Theme.ink)
      }
      Text(detail)
        .font(Theme.regular(12, relativeTo: .caption2))
        .foregroundStyle(Theme.muted)
        .lineLimit(1)
    }
    .padding(10)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Theme.paper, in: RoundedRectangle(cornerRadius: 10))
    .overlay(
      RoundedRectangle(cornerRadius: 10)
        .strokeBorder(Theme.line, lineWidth: 1)
    )
  }
}

struct HazardCarryStrip: View {
  let hits: [HazardCrossing]
  let layup: Double?
  let buffer: Double
  let meters: Bool
  private func distance(_ value: Double, rounding: FloatingPointRoundingRule) -> String {
    let n = Int((value / (meters ? 1 : 0.9144)).rounded(rounding))
    return "\(n) \(meters ? "m" : "yd")"
  }

  var body: some View {
    BacklogSurfaceCard(title: "On your line", subtitle: "Mapped edges · Straight-line distances") {
      ForEach(hits.indices, id: \.self) { index in
        let hit = hits[index]
        HStack(spacing: 9) {
          Circle().fill(hit.kind == .bunker ? Theme.mapSand : Theme.mapWater)
            .frame(width: 14, height: 14).overlay(Circle().strokeBorder(Theme.ink.opacity(0.3)))
          VStack(alignment: .leading, spacing: 3) {
            Text(hit.kind.rawValue).font(Theme.semiBold(17))
            Text(hit.exit == nil ? "Centerline only" : "Near / far edge").font(Theme.regular(14))
              .foregroundStyle(Theme.muted)
          }
          Spacer(minLength: 0)
          HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(
              hit.entry == 0
                ? (hit.exit == nil ? "Here" : "Inside") : distance(hit.entry, rounding: .down)
            )
            .font(Theme.condensedScaled(23)).foregroundStyle(Theme.muted)
            if let exit = hit.exit {
              Text("/").font(Theme.regular(15)).foregroundStyle(Theme.muted)
              Text(distance(exit, rounding: .up)).font(Theme.condensedScaled(27))
            }
          }.monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
        }.frame(minHeight: 46)
        if index + 1 < hits.count { Divider() }
      }
      if let layup {
        GameLine("Lay up by", distance(layup, rounding: .down))
        Text("Leaves a \(distance(buffer, rounding: .down)) buffer before the first hazard.")
          .font(Theme.regular(14)).foregroundStyle(Theme.muted)
      }
      if hits.contains(where: { $0.exit == nil }) {
        Text("Stream width is unknown.").font(Theme.regular(14)).foregroundStyle(Theme.flag)
      }
    }
  }
}

struct GreenTargetCalibrationCard: View {
  enum TargetEndpoint: String, CaseIterable {
    case front = "Front"
    case center = "Center"
    case back = "Back"
  }

  @State private var selectedEndpoint: TargetEndpoint = .front
  @State private var overrides: [TargetEndpoint: String] = [:]

  var body: some View {
    let hasOverride = overrides[selectedEndpoint] != nil
    BacklogSurfaceCard(
      title: "Field green-target verification",
      subtitle: "Private on-course GPS overrides with provenance, uncertainty, and undo",
      badge: hasOverride ? "Local GPS fix" : "OSM b73680e"
    ) {
      YardageSegmentedControl(
        label: "Green endpoint",
        options: TargetEndpoint.allCases.map { ($0.rawValue, $0) },
        selection: $selectedEndpoint
      )

      VStack(alignment: .leading, spacing: 4) {
        HStack {
          Text("\(selectedEndpoint.rawValue) target source")
            .font(Theme.semiBold(16))
            .foregroundStyle(Theme.ink)
          Spacer()
          Text(hasOverride ? "High confidence · ±3 m" : "Unverified OSM line")
            .font(Theme.semiBold(14, relativeTo: .caption))
            .foregroundStyle(hasOverride ? Theme.green : Theme.muted)
        }
        Text(
          overrides[selectedEndpoint]
            ?? "Derived from approach way endpoint · Dec 24, 2026 snapshot"
        )
        .font(Theme.regular(14, relativeTo: .caption))
        .foregroundStyle(Theme.muted)
      }
      .padding(12)
      .background(
        hasOverride ? Theme.greenTint : Theme.paper,
        in: RoundedRectangle(cornerRadius: 10)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 10)
          .strokeBorder(hasOverride ? Theme.green : Theme.line, lineWidth: 1)
      )

      HStack(spacing: 10) {
        SecondaryButton(title: "Save GPS \(selectedEndpoint.rawValue)") {
          overrides[selectedEndpoint] = "Saved from field GPS (±3 m) · Original OSM point preserved"
          Haptics.play(.shotSaved)
        }
        .accessibilityIdentifier("captureGreenOverrideButton")

        if hasOverride {
          SecondaryButton(title: "Undo", roleColor: Theme.flag) {
            overrides[selectedEndpoint] = nil
          }
          .frame(width: 96)
          .accessibilityIdentifier("undoGreenOverrideButton")
        }
      }
    }
  }
}

// MARK: - 3. Shot Rules, Lies, Hole-Out Finish & Relative-to-Par Quick Entry

struct ShotRuleAndLieCard: View {
  enum RuleTag: String, CaseIterable {
    case penalty = "Penalty (+1)"
    case recovery = "Chip / recovery"
    case drop = "Drop"
    case provisional = "Provisional"
    case pickup = "Pickup"
  }

  @State private var selectedLie: String? = "fairway"
  @State private var activeTags: Set<RuleTag> = []
  @State private var holeFinished: Bool = false
  @State private var undoMessage: String? = nil

  var body: some View {
    BacklogSurfaceCard(
      title: "Shot lie, rule tags & hole-out finish",
      subtitle: "Labels GPS displacement strictly as Total (GPS) and requires an explicit finish",
      badge: holeFinished ? "Hole finished" : "In play"
    ) {
      VStack(alignment: .leading, spacing: 6) {
        Text("Lie")
          .font(Theme.regular(14, relativeTo: .caption))
          .foregroundStyle(Theme.muted)
        LieSelector(selectedLie: $selectedLie)
      }

      VStack(alignment: .leading, spacing: 8) {
        Text("Rule & shot tags")
          .font(Theme.regular(14, relativeTo: .caption))
          .foregroundStyle(Theme.muted)
        LazyVGrid(
          columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)],
          spacing: 8
        ) {
          ForEach(RuleTag.allCases, id: \.self) { tag in
            let on = activeTags.contains(tag)
            Button {
              if on {
                activeTags.remove(tag)
              } else {
                activeTags.insert(tag)
                undoMessage = "Added \(tag.rawValue)"
              }
            } label: {
              HStack(spacing: 8) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                  .font(.system(size: 14, weight: .semibold))
                Text(tag.rawValue)
                  .font(Theme.semiBold(15, relativeTo: .subheadline))
                  .lineLimit(1)
                  .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
              }
              .foregroundStyle(on ? Theme.paper : Theme.ink)
              .padding(.horizontal, 12)
              .frame(maxWidth: .infinity, minHeight: 44)
              .background(
                on ? Theme.ink : Theme.paper,
                in: RoundedRectangle(cornerRadius: 10)
              )
              .overlay(
                RoundedRectangle(cornerRadius: 10)
                  .strokeBorder(Theme.line, lineWidth: on ? 0 : 1.5)
              )
            }
            .buttonStyle(.plain)
          }
        }
      }

      HStack {
        VStack(alignment: .leading, spacing: 2) {
          Text("Last approach · 7 iron")
            .font(Theme.semiBold(16))
            .foregroundStyle(Theme.ink)
          Text(
            holeFinished
              ? "Total (GPS): 154 yd to marked cup · Not carry"
              : "Endpoint pending · Mark hole out at the cup"
          )
          .font(Theme.regular(14, relativeTo: .caption))
          .foregroundStyle(holeFinished ? Theme.green : Theme.muted)
        }
        Spacer()
        Button(holeFinished ? "Reopen" : "Mark hole out") {
          holeFinished.toggle()
          undoMessage = holeFinished ? "Hole out marked at pin" : nil
          Haptics.play(.shotSaved)
        }
        .font(Theme.semiBold(15, relativeTo: .subheadline))
        .foregroundStyle(holeFinished ? Theme.ink : Theme.paper)
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
        .background(
          holeFinished ? Theme.paper : Theme.green,
          in: RoundedRectangle(cornerRadius: 10)
        )
        .overlay(
          RoundedRectangle(cornerRadius: 10)
            .strokeBorder(Theme.ink, lineWidth: holeFinished ? 1.5 : 0)
        )
        .buttonStyle(.plain)
        .accessibilityIdentifier("markHoleOutButton")
      }
      .padding(12)
      .background(Theme.greenTint, in: RoundedRectangle(cornerRadius: 10))

      if let msg = undoMessage {
        UndoActionBanner(message: msg) {
          holeFinished = false
          activeTags.removeAll()
          undoMessage = nil
        }
      }
    }
  }
}

struct UndoActionBanner: View {
  let message: String
  let onUndo: () -> Void

  var body: some View {
    HStack(spacing: 12) {
      Text(message)
        .font(Theme.semiBold(15, relativeTo: .subheadline))
        .foregroundStyle(Theme.paper)
      Spacer()
      Button("Undo", action: onUndo)
        .font(Theme.semiBold(15, relativeTo: .subheadline))
        .foregroundStyle(Theme.paper)
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(Theme.paper.opacity(0.18), in: RoundedRectangle(cornerRadius: 8))
        .buttonStyle(.plain)
        .accessibilityIdentifier("undoActionButton")
    }
    .padding(.horizontal, 14)
    .frame(minHeight: 48)
    .background(Theme.ink, in: RoundedRectangle(cornerRadius: 10))
  }
}

struct RelativeScoreQuickCard: View {
  enum FairwayOutcome: String, CaseIterable {
    case left = "Miss L"
    case hit = "Fairway"
    case right = "Miss R"
  }

  let holePar: Int = 4
  @State private var delta: Int = 0
  @State private var fairway: FairwayOutcome = .hit
  @State private var girHit: Bool = true
  @State private var activePlayer: String = "George"

  var body: some View {
    BacklogSurfaceCard(
      title: "Quick relative-to-par & hole stats",
      subtitle: "One-thumb score grid, fairway direction, GIR, and playing group strip",
      badge: "Gross \(holePar + delta)"
    ) {
      // Playing group strip
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 8) {
          ForEach(["George · E", "Alex · +3", "+ Player"], id: \.self) { pill in
            let name = pill.components(separatedBy: " · ").first ?? pill
            let selected = activePlayer == name
            Button {
              if pill != "+ Player" { activePlayer = name }
            } label: {
              Text(pill)
                .font(Theme.semiBold(14, relativeTo: .caption))
                .foregroundStyle(selected ? Theme.paper : Theme.ink)
                .padding(.horizontal, 12)
                .frame(minHeight: 40)
                .background(
                  selected ? Theme.ink : Theme.paper,
                  in: Capsule()
                )
                .overlay(Capsule().strokeBorder(Theme.line, lineWidth: selected ? 0 : 1.5))
            }
            .buttonStyle(.plain)
          }
        }
      }

      QuickScoreGrid(holePar: holePar, delta: $delta)
      HStack(spacing: 10) {
        YardageSegmentedControl(
          label: "Tee shot fairway",
          options: FairwayOutcome.allCases.map { ($0.rawValue, $0) },
          selection: $fairway
        )
        Button {
          girHit.toggle()
        } label: {
          Text(girHit ? "GIR · Hit" : "GIR · Miss")
            .font(Theme.semiBold(15, relativeTo: .subheadline))
            .foregroundStyle(girHit ? Theme.green : Theme.muted)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(
              girHit ? Theme.greenTint : Theme.paper,
              in: RoundedRectangle(cornerRadius: 10)
            )
            .overlay(
              RoundedRectangle(cornerRadius: 10)
                .strokeBorder(girHit ? Theme.green : Theme.line, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
      }
    }
  }
}

struct QuickScoreGrid: View {
  let holePar: Int
  @Binding var delta: Int
  private let options: [(label: String, delta: Int)] = [
    ("Eagle", -2), ("Birdie", -1), ("Par", 0),
    ("Bogey", 1), ("Double", 2), ("+3", 3),
  ]

  var body: some View {
    LazyVGrid(
      columns: [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
      ],
      spacing: 8
    ) {
      ForEach(options, id: \.delta) { opt in
        let selected = delta == opt.delta
        Button {
          delta = opt.delta
        } label: {
          VStack(spacing: 2) {
            Text("\(holePar + opt.delta)")
              .font(Theme.condensedScaled(28, relativeTo: .title2))
            Text(opt.label)
              .font(Theme.regular(13, relativeTo: .caption))
              .foregroundStyle(selected ? Theme.paper.opacity(0.85) : Theme.muted)
          }
          .foregroundStyle(selected ? Theme.paper : Theme.ink)
          .frame(maxWidth: .infinity, minHeight: 58)
          .background(
            selected ? Theme.ink : Theme.paper,
            in: RoundedRectangle(cornerRadius: 10)
          )
          .overlay(
            RoundedRectangle(cornerRadius: 10)
              .strokeBorder(Theme.ink, lineWidth: selected ? 0 : 1.5)
          )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("quickScore.\(opt.delta)")
      }
    }

  }
}

struct CourseHeart: View {
  let name: String
  let saved: Bool
  let toggle: () -> Void
  var body: some View {
    Button(action: toggle) {
      Image(systemName: saved ? "heart.fill" : "heart")
        .font(.system(size: 18, weight: .semibold))
        .foregroundStyle(saved ? Theme.flag : Theme.muted)
        .frame(width: 44, height: 44).contentShape(Rectangle())
    }.buttonStyle(.plain)
      .accessibilityLabel(saved ? "Remove \(name) from saved" : "Save \(name)")
      .accessibilityAddTraits(saved ? .isSelected : [])
  }
}

struct WarmupPlan: View {
  let focus: Skill?
  let tagCount: Int
  var preview = false
  @AppStorage("warmupMinutes") private var savedMinutes = 30
  @State private var previewMinutes = 30
  var body: some View {
    let duration = preview ? $previewMinutes : $savedMinutes
    let minutes = duration.wrappedValue
    let skills = Skill.allCases
    let base = minutes / (focus == nil ? 4 : 5)
    BacklogSurfaceCard(
      title: "Range warm-up",
      subtitle: focus.map { "Extra time for \($0.label.lowercased())" } ?? "A balanced session"
    ) {
      YardageSegmentedControl(
        label: "Warm-up duration", options: [("15 min", 15), ("30 min", 30), ("60 min", 60)],
        selection: duration)
      ForEach(skills.indices.reversed(), id: \.self) { i in
        let skill = skills[i]
        let value =
          focus == skill ? minutes - 3 * base : base + (focus == nil && i < minutes % 4 ? 1 : 0)
        HStack {
          Text(skill.label).font(Theme.semiBold(16)).frame(width: 88, alignment: .leading)
          GeometryReader { g in
            Capsule().fill(focus == skill ? Theme.green : Theme.line)
              .frame(width: g.size.width * Double(value) / Double(minutes) * 2)
          }.frame(height: 10)
          Text("\(value) min").font(Theme.semiBold(16)).monospacedDigit().frame(
            width: 60, alignment: .trailing)
        }
      }
      Text(
        "\(tagCount) registered sensors · Keep the phone’s microphone clear in your front pocket during play."
      ).font(Theme.regular(14)).foregroundStyle(Theme.muted)
    }
  }
}

struct LieSelector: View {
  enum Lie: String, CaseIterable {
    case tee = "Tee"
    case fairway = "Fairway"
    case rough = "Rough"
    case sand = "Sand"
    case green = "Green"
  }

  @Binding var selectedLie: String?
  var body: some View {
    HStack(spacing: 6) {
      ForEach(Lie.allCases, id: \.self) { item in
        let active = selectedLie == item.rawValue.lowercased()
        Button {
          selectedLie = active ? nil : item.rawValue.lowercased()
        } label: {
          Text(item.rawValue)
            .font(Theme.semiBold(14, relativeTo: .caption))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .foregroundStyle(active ? Theme.paper : Theme.ink)
            .frame(maxWidth: .infinity, minHeight: 44)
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
        .accessibilityLabel(item.rawValue + " lie")
        .accessibilityIdentifier("lie." + item.rawValue.lowercased())
        .accessibilityAddTraits(active ? .isSelected : [])
      }
    }
  }
}

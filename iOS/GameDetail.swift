import SwiftUI

struct RoundReview: View {
  let round: PlayRound
  @ObservedObject var store: RoundStore
  @EnvironmentObject private var library: HistoryLibrary
  @State private var selected: Int?
  @Environment(\.dismiss) private var dismiss
  @State private var action: RoundAction?
  @State private var issue: String?
  private enum RoundAction {
    case reopen(Int?)
    case delete
  }
  @State private var transfer = false
  private var saved: SavedRound? { store.rounds.first { round.id == "local-" + $0.id.uuidString } }
  private var current: PlayHole? {
    round.holes.first { $0.number == selected } ?? round.holes.first
  }
  var body: some View {
    GamePage {
      Text(round.course).font(Theme.condensedScaled(33))
      Text(
        round.date.formatted(date: .long, time: .omitted)
          + (saved == nil ? " · Arccos" : " · Yardage")
      ).foregroundStyle(Theme.muted)
      HStack {
        GameNumber("Gross", round.score > 0 ? String(round.score) : "—")
        GameNumber("vs par", round.score > 0 ? roundDelta(round.relative) : "—")
        GameNumber("Putts", "\(round.holes.map(\.putts).reduce(0,+))")
        GameNumber("Penalties", "\(round.shots.map(\.penalties).reduce(0,+))")
      }.padding(14).foregroundStyle(Theme.paper).background(
        Theme.ink, in: RoundedRectangle(cornerRadius: 14))
      if let saved {
        Toggle(
          "Include in player stats",
          isOn: Binding(
            get: { !saved.excluded }, set: { store.setExcluded(!$0, roundID: saved.id) }))
        if !saved.pickupNumbers.isEmpty {
          Text("Picked up · Holes " + saved.pickupNumbers).foregroundStyle(Theme.muted)
        }
        Button("18Birdies scorecard") { transfer = true }.frame(minHeight: 44)
          .sheet(isPresented: $transfer) { EighteenBirdiesTransferSheet(round: saved) }
        if saved.migrated {
          Text("Recovered from an earlier scorecard. The date may reflect migration.")
            .foregroundStyle(Theme.muted)
        }
      } else if round.excluded {
        Text("Excluded from player stats in Arccos").foregroundStyle(Theme.flag)
      }
      if let total = round.totalSG {
        DisclosureGroup("Round SG   " + strokeText(total, digits: 2, signed: true)) {
          VStack(spacing: 10) {
            ForEach(Skill.allCases, id: \.self) { skill in
              GameLine(
                skill.label,
                strokeText(
                  round.shots.filter { $0.skill == skill }.compactMap(\.sg).reduce(0, +), digits: 2,
                  signed: true))
            }
            Text("Includes recoveries. Player stats omit them.").foregroundStyle(Theme.muted)
          }.padding(.vertical, 10)
        }
      }
      if let current {
        VStack(alignment: .leading, spacing: 8) {
          Text("Select a hole").font(Theme.semiBold(18))
          ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
              ForEach(round.holes) { h in
                let active = h.number == current.number
                Button {
                  selected = h.number
                } label: {
                  VStack(spacing: 4) {
                    Text("H\(h.number)").font(Theme.semiBold(14))
                    Text(h.score > 0 ? String(h.score) : "—").font(Theme.condensedScaled(26))
                    Text(h.score > 0 ? roundDelta(h.relative) : "–").font(Theme.regular(13))
                  }.frame(width: 46, height: 88).foregroundStyle(active ? Theme.paper : Theme.ink)
                    .background(
                      active ? Theme.green : Theme.greenTint, in: RoundedRectangle(cornerRadius: 10)
                    )
                }.buttonStyle(.plain).accessibilityIdentifier("reviewHole.\(h.number)")
              }
            }
          }
        }
        HStack {
          Text("Hole \(current.number) · Par \(current.par)").font(Theme.semiBold(19))
          Spacer()
          if current.score > 0 { Text("\(current.score) strokes · \(current.putts) putts") }
        }
        HoleReview(hole: current, meters: store.meters)
        if saved != nil && !library.history.rounds.isEmpty {
          let results = library.baseline.comparison(current)
          GameCard("Against your history") {
            ForEach(results, id: \.number) { item in
              GameLine(
                "Shot \(item.number)", strokeText(item.gain, digits: 2, signed: true) + " strokes")
            }
            Text(
              results.isEmpty
                ? "Set a pin, record lies, mark the finish and reconcile every stroke. Estimates need enough past shots from comparable lies and distances."
                : "Estimated from your own eligible rounds by lie and distance. Positive means better than usual. GPS uncertainty can dominate short shots. These estimates stay separate from Arccos SG."
            ).foregroundStyle(Theme.muted)
          }
        }
      }
      if round.score > 0 {
        DisclosureGroup("Scorecard for manual entry") {
          let text = round.scoreText(tee: saved?.teeSet.rawValue)
          Text(text).font(Theme.regular(15)).frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled).padding(.vertical, 10)
          ShareLink(item: text) { Label("Share scorecard", systemImage: "square.and.arrow.up") }
            .frame(minHeight: 44)
          Text(
            "For manual entry in 18Birdies or another scorecard. Only scored holes are included."
          ).foregroundStyle(Theme.muted)
        }
      }
      if let saved {
        GameCard("Manage round") {
          if let versions = saved.revisions, !versions.isEmpty {
            DisclosureGroup("Revision history · \(versions.count)") {
              ForEach(versions.indices.reversed(), id: \.self) { i in
                let v = versions[i]
                VStack(alignment: .leading, spacing: 6) {
                  Text(
                    "Version \(i+1) · " + (v.modifiedAt ?? v.finishedAt ?? v.startedAt).formatted())
                  Text(v.review.scoreText(tee: v.teeSet.rawValue)).font(Theme.regular(14))
                  Button("Reopen version \(i+1)") { action = .reopen(i) }.frame(minHeight: 44)
                }.padding(.vertical, 8)
              }
            }
          }
          Button("Reopen for corrections") { action = .reopen(nil) }
            .frame(minHeight: 44).accessibilityIdentifier("reopenRound")
          Button("Delete round", role: .destructive) { action = .delete }.frame(minHeight: 44)
          if let issue { Text(issue).foregroundStyle(Theme.flag) }
        }
        .confirmationDialog(
          "Manage this round?",
          isPresented: Binding(get: { action != nil }, set: { if !$0 { action = nil } }),
          presenting: action
        ) { choice in
          switch choice {
          case .delete:
            Button("Delete round and revisions", role: .destructive) {
              do {
                try store.deleteRound(saved)
                dismiss()
              } catch { issue = error.localizedDescription }
            }
          case .reopen(let revision):
            Button("Reopen round") {
              do {
                try store.reopen(saved, revision: revision)
                dismiss()
              } catch { issue = error.localizedDescription }
            }
          }
        } message: { choice in
          switch choice {
          case .delete:
            Text(
              "This permanently removes the card, shot history and all its revisions from this phone."
            )
          case .reopen:
            Text(
              "The current card will be saved as a revision. Use Resume on the start screen to edit it. Stats will update when you finish."
            )
          }
        }
      }
    }.navigationTitle("Round review")
  }
}

struct ClubPanel: View {
  let profiles: [ClubPerformance]
  let local: [String: DistanceProfile]
  let meters: Bool
  @State private var mode = 0
  var body: some View {
    let active = profiles.filter { !$0.equipment.retired }
    let retired = profiles.filter { $0.equipment.retired }
    if !active.isEmpty {
      YardageSegmentedControl(
        label: "Club view", options: [("Smart", 0), ("Measured", 1), ("SG / shot", 2)],
        selection: $mode)
      Text(
        [
          "Published Arccos distances and ranges. Select a club for the different samples.",
          "Median total distance and middle 50% of included shots. At least five are required for course suggestions.",
          "Published Arccos gain per shot. Each club has its own sample.",
        ][mode]
      ).foregroundStyle(Theme.muted)
      ForEach(active) { profile in link(profile) }
      if !retired.isEmpty {
        DisclosureGroup("Retired equipment · \(retired.count)") {
          ForEach(retired) { profile in link(profile) }
        }.font(Theme.semiBold(18))
      }
    }
    if !local.isEmpty {
      GameCard("Yardage totals") {
        ForEach(local.keys.sorted(), id: \.self) { name in
          if let item = local[name] {
            GameLine(name + " · \(item.count) shots", golfDistance(item.median, meters: meters))
          }
        }
        Text(
          "Five eligible Yardage measurements replace an imported suggestion with the same club name."
        ).foregroundStyle(Theme.muted)
      }
    } else if active.isEmpty {
      ContentUnavailableView(
        "No club data", systemImage: "figure.golf",
        description: Text("Import your Arccos snapshot or finish a round with measured full shots.")
      )
    }
  }

  private func link(_ profile: ClubPerformance) -> some View {
    let club = profile.equipment
    let measure = profile.measured
    let typical = mode == 0 ? club.smart : measure?.median
    let low = mode == 0 ? club.low : measure?.low
    let high = mode == 0 ? club.high : measure?.high
    let count = mode == 2 ? club.sgCount : measure?.count
    return NavigationLink {
      EquipmentReview(profile: profile, meters: meters)
    } label: {
      VStack(alignment: .leading, spacing: 6) {
        HStack {
          Text(club.name).font(Theme.semiBold(18))
          Spacer()
          Text(
            mode == 2
              ? strokeText(club.sg, digits: 3, signed: true) : golfDistance(typical, meters: meters)
          ).font(Theme.condensedScaled(24))
          Image(systemName: "chevron.right").font(.caption)
        }
        if mode != 2, let typical {
          GeometryReader { geo in
            let scale = geo.size.width / max(300, high ?? typical)
            ZStack(alignment: .leading) {
              Capsule().fill(Theme.line).frame(height: 6)
              Capsule().fill(Theme.green.opacity(0.36)).frame(width: typical * scale, height: 6)
              if let low, let high {
                Capsule().fill(Theme.green).frame(width: max(2, (high - low) * scale), height: 10)
                  .offset(x: low * scale)
              }
              Circle().fill(Theme.ink).frame(width: 12, height: 12).offset(
                x: max(0, typical * scale - 6))
            }
          }.frame(height: 12)
        }
        HStack {
          Text(club.model ?? club.make ?? "Equipment \(club.id)").lineLimit(1)
          Spacer()
          if mode != 2, let low, let high {
            Text(golfDistance(low, meters: meters) + " – " + golfDistance(high, meters: meters))
          } else if let count {
            Text("\(count) shots")
          }
        }.font(Theme.regular(14)).foregroundStyle(Theme.muted)
      }.padding(.vertical, 4).contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityIdentifier("equipment." + club.id)
  }
}
struct EquipmentReview: View {
  let profile: ClubPerformance
  let meters: Bool
  private func distance(_ value: Double?) -> String { golfDistance(value, meters: meters) }
  var body: some View {
    let c = profile.equipment
    GamePage {
      Text([c.make, c.model].compactMap { $0 }.joined(separator: " ")).font(
        Theme.condensedScaled(29))
      Text((c.retired ? "Retired" : "Active") + " · Equipment \(c.id)").foregroundStyle(Theme.muted)
      GameCard("Arccos profile") {
        if c.smart != nil {
          GameLine("Smart Distance", distance(c.smart))
          GameLine("Smart Range", distance(c.low) + " – " + distance(c.high))
          GameLine("Longest", distance(c.longest))
        }
        GameLine("SG per shot", strokeText(c.sg, digits: 3, signed: true))
        GameLine("SG sample", c.sgCount.map(String.init) ?? "—")
        if let bias = c.bias {
          GameLine(
            "Reported bias",
            strokeText(bias * (meters ? 0.9144 : 1), signed: true) + (meters ? " m" : " yd"))
        }
      }
      GameCard("Eligible rounds") {
        GameLine("Recorded uses", "\(profile.uses.count)")
        GameLine("Mean SG per use", strokeText(profile.gainPerShot, digits: 3, signed: true))
        if let d = profile.measured {
          GameLine(
            "Distance samples", "\(d.count) of \(profile.uses.filter{$0.included != nil}.count)")
          GameLine("Median total", distance(d.median))
          GameLine("Middle 50%", distance(d.low) + " – " + distance(d.high))
        }
        Divider()
        let grouped = Dictionary(grouping: profile.uses, by: { $0.category ?? "Unknown" })
        ForEach(grouped.keys.sorted(), id: \.self) { key in
          let shots = grouped[key] ?? []
          GameLine(
            "\(key) · \(shots.count)",
            strokeText(shots.compactMap(\.sg).mean, digits: 2, signed: true) + " SG / shot")
        }
        Text(
          "Use counts include recoveries. Distance samples only use included rows. Published profile statistics use their own samples."
        ).foregroundStyle(Theme.muted)
      }
    }.navigationTitle(c.name)
  }
}

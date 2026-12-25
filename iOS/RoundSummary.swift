import AVFAudio
import SwiftUI

struct RoundSummaryView: View {
  let course: Course
  let layout: Layout
  @ObservedObject var store: RoundStore
  @ObservedObject var monitor: AcousticMonitor
  let onOpenClubs: () -> Void
  @ObservedObject var gps: GPS
  let hole: Hole
  let onPause: () -> Void
  let onEndRound: () -> Void

  @Environment(\.dismiss) private var dismiss
  @State private var reviewing = false
  @State private var confirmingEarlyEnd = false
  @State private var editing: ClubPickerSheet.Purpose?
  @State private var showingDiagnostics = false
  @State private var showing18Birdies = false
  @State private var showingBacklogGallery = false

  private var scheduledIndices: Range<Int> {
    store.roundLength.activeIndices(for: course.holes.count)
  }

  private var summaryStats: (strokes: Int, diff: Int, putts: Int, completed: Int, scheduled: Int) {
    let scores = store.scores(for: course)
    var strokes = 0
    var par = 0
    var putts = 0
    var completed = 0
    for idx in scheduledIndices where scores[idx].strokes > 0 {
      strokes += scores[idx].strokes
      par += course.holes[idx].par
      putts += scores[idx].putts
      completed += 1
    }
    return (strokes, strokes - par, putts, completed, scheduledIndices.count)
  }

  private var listeningStatus: some View {
    let audio = AVAudioSession.sharedInstance()
    let live = monitor.mode == .roundListening && !monitor.roundPaused && store.autoListeningEnabled
    let input = live ? audio.currentRoute.inputs.first?.portName : nil
    let hz = input == nil ? 0 : audio.sampleRate
    let thermal: String
    switch ProcessInfo.processInfo.thermalState {
    case .nominal: thermal = "Nominal"
    case .fair: thermal = "Fair"
    case .serious: thermal = "Serious"
    case .critical: thermal = "Critical"
    @unknown default: thermal = "Unknown"
    }
    let status =
      !store.autoListeningEnabled
      ? "Manual" : (monitor.roundPaused ? "Paused" : (input == nil ? "Off" : "Active"))
    return ListeningHealthCard(
      status: status, input: input,
      rate: hz > 0 ? hz.formatted(.number.grouping(.never)) + " Hz" : nil, thermal: thermal,
      note: monitor.statusNote
        ?? (hz > 0 && hz != 48000 ? "Club detection needs a 48 kHz microphone input." : nil))
  }

  private var headlineScoreText: String {
    let stats = summaryStats
    guard stats.completed > 0 else { return "—" }
    let rel = stats.diff == 0 ? "E" : (stats.diff > 0 ? "+\(stats.diff)" : "\(stats.diff)")
    return "\(stats.strokes) (\(rel))"
  }

  var body: some View {
    let stats = summaryStats
    let clubStats = store.clubDistanceSummaries(for: course)

    VStack(spacing: 0) {
      HStack(alignment: .firstTextBaseline) {
        Text("Round summary")
          .font(Theme.condensedScaled(44, relativeTo: .largeTitle))
          .foregroundStyle(Theme.ink)
        Spacer()
        Button("Close") {
          dismiss()
        }
        .font(Theme.semiBold(17))
        .foregroundStyle(Theme.ink)
        .frame(minWidth: 44, minHeight: 44)
        .buttonStyle(.plain)
      }
      .padding(.horizontal, 20)
      .padding(.top, 14)
      .padding(.bottom, 8)

      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          // Score headline (76 pt Condensed 700)
          VStack(alignment: .leading, spacing: 6) {
            Text(course.name)
              .font(Theme.semiBold(18))
              .foregroundStyle(Theme.muted)
            Text(headlineScoreText)
              .font(Theme.condensedScaled(76, relativeTo: .largeTitle))
              .monospacedDigit()
              .foregroundStyle(Theme.ink)
              .lineLimit(1)
              .minimumScaleFactor(0.6)
            Text(
              "\(stats.completed) of \(stats.scheduled) holes completed · \(stats.putts) putts"
            )
            .font(Theme.regular(16))
            .foregroundStyle(Theme.muted)
          }

          Divider().overlay(Theme.line)

          if let error = store.storageError { Text(error).foregroundStyle(Theme.flag) }
          if let current = store.activeRound {
            VStack(alignment: .leading, spacing: 10) {
              Toggle(
                "Include in player stats",
                isOn: Binding(
                  get: { !current.excluded }, set: { store.setExcluded(!$0, roundID: current.id) })
              ).tint(Theme.green)
              Toggle(
                "Picked up on Hole \(hole.number)",
                isOn: Binding(
                  get: { current.pickups?[hole.number] != nil },
                  set: { store.setPickup($0, hole: hole.number) })
              ).tint(Theme.green)
              if current.pickups?[hole.number] != nil {
                Text("No score is assigned automatically. Confirm any manual score on the card.")
                  .font(Theme.regular(14))
              }
              if !current.checks.isEmpty {
                Button("Review scorecard · \(current.checks.count) holes") { reviewing = true }
                  .frame(minHeight: 44).accessibilityIdentifier("reviewChecks")
              }
              if let last = current.shots(on: hole.number).last, last.location != nil {
                let fix = ShotFix(gps.fix, at: Date(), near: hole.green.location)
                Button(
                  last.endpoint == nil
                    ? "Mark \(last.club) finish here" : "Remove \(last.club) finish"
                ) {
                  if last.endpoint != nil {
                    store.setShotEndpoint(last.id, fix: nil)
                  } else if let point = ShotFix(gps.fix, at: Date(), near: hole.green.location) {
                    store.setShotEndpoint(last.id, fix: point)
                  }
                }.disabled(
                  last.endpoint == nil && ((fix?.timestamp ?? .distantPast) < last.timestamp)
                ).frame(minHeight: 44)
                Text(
                  last.endpoint != nil
                    ? "GPS finish saved for hole \(hole.number)."
                    : "Stand at the ball or cup. A fresh on-course GPS fix is required."
                ).font(Theme.regular(14)).foregroundStyle(Theme.muted)
              }
              if store.canUndo {
                Button("Undo last edit") { store.undoLastEdit() }.frame(minHeight: 44)
              }
            }.font(Theme.semiBold(16)).tint(Theme.green)
          }
          // Logged club distances table (average and longest once >= 2 full-swing shots exist)
          VStack(alignment: .leading, spacing: 8) {
            Text("Club distances")
              .font(Theme.semiBold(18))
              .foregroundStyle(Theme.ink)

            if clubStats.isEmpty {
              Text(
                "Average and longest distances appear once a club has at least two measured full-swing shots."
              )
              .font(Theme.regular(15))
              .foregroundStyle(Theme.muted)
            } else {
              HStack {
                Text("Club")
                Spacer()
                Text("Avg").frame(width: 72, alignment: .trailing)
                Text("Long").frame(width: 72, alignment: .trailing)
              }
              .font(Theme.regular(14, relativeTo: .caption))
              .foregroundStyle(Theme.muted)

              Rectangle().fill(Theme.line).frame(height: 1)

              ForEach(clubStats) { item in
                HStack {
                  VStack(alignment: .leading, spacing: 2) {
                    Text(item.club)
                      .font(Theme.semiBold(17))
                      .foregroundStyle(Theme.ink)
                    Text("\(item.count) shots")
                      .font(Theme.regular(14, relativeTo: .caption))
                      .foregroundStyle(Theme.muted)
                  }
                  Spacer()
                  Text(store.formatDistanceWithUnit(item.averageMeters))
                    .font(Theme.condensedScaled(26, relativeTo: .title3))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                    .frame(width: 72, alignment: .trailing)
                  Text(store.formatDistanceWithUnit(item.longestMeters))
                    .font(Theme.condensedScaled(26, relativeTo: .title3))
                    .monospacedDigit()
                    .foregroundStyle(Theme.muted)
                    .frame(width: 72, alignment: .trailing)
                }
                .frame(minHeight: 52)
                Rectangle().fill(Theme.line).frame(height: 1)
              }
            }
          }

          if let shots = store.shotsByCourse[course.id], !shots.isEmpty {
            DisclosureGroup("Shot history · \(shots.count)") {
              ForEach(shots.sorted { $0.timestamp > $1.timestamp }) { shot in
                Menu {
                  Button("Change club") { editing = .editExisting(shot) }
                  if shot.holeNumber == hole.number {
                    Button("Move start to my location") {
                      if let fix = ShotFix(gps.fix, at: Date(), near: hole.green.location) {
                        store.moveShot(shot.id, to: fix)
                      }
                    }.disabled(ShotFix(gps.fix, at: Date(), near: hole.green.location) == nil)
                  }
                  Button("Delete shot", role: .destructive) {
                    store.deleteShot(course: course, shotID: shot.id)
                  }
                } label: {
                  VStack(alignment: .leading, spacing: 3) {
                    Text(
                      "Hole \(shot.holeNumber) · \(shot.club) · "
                        + shot.timestamp.formatted(date: .abbreviated, time: .standard))
                    Text(
                      (shot.ballStatus?.rawValue
                        ?? (shot.afterDrop == true
                          ? "After drop" : shot.evidence?.rawValue ?? "Manual"))
                        + " · "
                        + (shot.accuracy.map { "GPS ±\(Int($0.rounded())) m" } ?? "No GPS")
                    )
                    .font(Theme.regular(14)).foregroundStyle(Theme.muted)
                  }.frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                }
              }
            }.font(Theme.semiBold(16)).tint(Theme.green)
          }

          // Settings section
          VStack(alignment: .leading, spacing: 14) {
            Text("Settings")
              .font(Theme.semiBold(18))
              .foregroundStyle(Theme.ink)

            VStack(alignment: .leading, spacing: 6) {
              Text("Distance units")
                .font(Theme.regular(14, relativeTo: .subheadline))
                .foregroundStyle(Theme.muted)
              YardageSegmentedControl(
                label: "Distance units",
                options: [("Yards", false), ("Metres", true)],
                selection: $store.meters
              )
            }

            VStack(alignment: .leading, spacing: 6) {
              Text("Acoustic listening")
                .font(Theme.regular(14, relativeTo: .subheadline))
                .foregroundStyle(Theme.muted)
              YardageSegmentedControl(
                label: "Acoustic listening",
                options: [("Active during round", true), ("Manual only", false)],
                selection: $store.autoListeningEnabled
              )
            }

            DisclosureGroup("Microphone and device") {
              TimelineView(.periodic(from: .now, by: 5)) { _ in listeningStatus }
            }.font(Theme.semiBold(16)).tint(Theme.green)
            VStack(alignment: .leading, spacing: 6) {
              Text("Vibration alerts")
                .font(Theme.regular(14, relativeTo: .subheadline))
                .foregroundStyle(Theme.muted)
              YardageSegmentedControl(
                label: "Vibration alerts",
                options: [("On", true), ("Off", false)],
                selection: $store.vibrationAlerts
              )
            }

            Divider().overlay(Theme.line)

            Button {
              onOpenClubs()
            } label: {
              HStack {
                VStack(alignment: .leading, spacing: 2) {
                  Text("Clubs and sensors")
                    .font(Theme.semiBold(17))
                    .foregroundStyle(Theme.ink)
                  Text(
                    store.bag.isEmpty
                      ? "No sensors registered"
                      : "\(store.bag.count) \(store.bag.count == 1 ? "sensor" : "sensors") registered"
                  )
                  .font(Theme.regular(14, relativeTo: .subheadline))
                  .foregroundStyle(Theme.muted)
                }
                Spacer()
                Image(systemName: "chevron.right")
                  .font(.system(size: 14, weight: .semibold))
                  .foregroundStyle(Theme.muted)
              }
              .frame(minHeight: 52)
              .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("openClubsAndSensorsButton")

            Rectangle().fill(Theme.line).frame(height: 1)

            Button {
              showing18Birdies = true
            } label: {
              HStack {
                VStack(alignment: .leading, spacing: 2) {
                  Text("18Birdies scorecard")
                    .font(Theme.semiBold(17))
                    .foregroundStyle(Theme.ink)
                  Text("Copy or share scores for manual entry")
                    .font(Theme.regular(14, relativeTo: .subheadline))
                    .foregroundStyle(Theme.muted)
                }
                Spacer()
                Image(systemName: "chevron.right")
                  .font(.system(size: 14, weight: .semibold))
                  .foregroundStyle(Theme.muted)
              }
              .frame(minHeight: 52)
              .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("open18BirdiesTransferButton")

            Rectangle().fill(Theme.line).frame(height: 1)

            Button {
              showingBacklogGallery = true
            } label: {
              HStack {
                Text("Backlog UI components")
                  .font(Theme.regular(15, relativeTo: .subheadline))
                  .foregroundStyle(Theme.muted)
                Spacer()
                Image(systemName: "chevron.right")
                  .font(.system(size: 13, weight: .semibold))
                  .foregroundStyle(Theme.muted)
              }
              .frame(minHeight: 48)
              .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("openSummaryBacklogGalleryButton")

            Rectangle().fill(Theme.line).frame(height: 1)

            // Discreet Sensor diagnostics link at bottom
            Button {
              showingDiagnostics = true
            } label: {
              HStack {
                Text("Sensor diagnostics")
                  .font(Theme.regular(15, relativeTo: .subheadline))
                  .foregroundStyle(Theme.muted)
                Spacer()
                Image(systemName: "chevron.right")
                  .font(.system(size: 13, weight: .semibold))
                  .foregroundStyle(Theme.muted)
              }
              .frame(minHeight: 48)
              .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("sensorDiagnosticsButton")
          }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
      }

      VStack(spacing: 8) {
        Divider().overlay(Theme.line)
        if !store.pendingShots.isEmpty {
          Text("Review pending shots on the hole screen before finishing.").font(Theme.regular(14))
            .foregroundStyle(Theme.flag)
        }
        HStack(spacing: 12) {
          SecondaryButton(title: "Save & exit") { onPause() }.accessibilityIdentifier("pauseRound")
          PrimaryButton(title: "End round", disabled: !store.pendingShots.isEmpty) {
            if let current = store.activeRound, current.hasContent && !current.checks.isEmpty {
              reviewing = true
            } else if stats.completed < stats.scheduled {
              confirmingEarlyEnd = true
            } else {
              onEndRound()
            }
          }
          .accessibilityIdentifier("endRoundButton")
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 16)
      }
      .background(Theme.paper)
    }
    .background(Theme.paper.ignoresSafeArea())
    .preferredColorScheme(.light)
    .confirmationDialog(
      "Holes remain in this round. End round anyway?",
      isPresented: $confirmingEarlyEnd,
      titleVisibility: .visible
    ) {
      Button("End round", role: .destructive) {
        onEndRound()
      }
      Button("Keep playing", role: .cancel) {}
    }
    .sheet(item: $editing) { purpose in
      ClubPickerSheet(course: course, purpose: purpose, store: store)
    }
    .sheet(isPresented: $showingDiagnostics) {
      SensorDiagnosticsView(store: store, monitor: monitor)
    }
    .sheet(isPresented: $showing18Birdies) {
      if let current = store.activeRound { EighteenBirdiesTransferSheet(round: current) }
    }
    .sheet(isPresented: $reviewing) {
      ScoreReviewSheet(course: course, store: store) {
        reviewing = false
        onEndRound()
      }
    }
    .sheet(isPresented: $showingBacklogGallery) {
      BacklogComponentGalleryView()
    }
  }
}

private struct ScoreReviewSheet: View {
  let course: Course
  @ObservedObject var store: RoundStore
  let finish: () -> Void
  @Environment(\.dismiss) var dismiss
  @State private var confirm = false
  private func scoreText(_ s: HoleScore) -> String {
    "\(s.strokes) \(s.strokes == 1 ? "stroke" : "strokes") · \(s.putts) \(s.putts == 1 ? "putt" : "putts")"
  }
  @State private var editor: Int?
  var body: some View {
    NavigationStack {
      if let r = store.activeRound {
        GamePage {
          Text(
            "Your card sets the score. Check logged strokes and putts, or keep the card as entered. Blank holes stay unscored."
          ).foregroundStyle(Theme.muted)
          if let error = store.storageError { Text(error).foregroundStyle(Theme.flag) }
          ForEach(r.unresolved) { s in
            BacklogSurfaceCard(
              title: "Hole \(s.holeNumber) · \(s.club)",
              subtitle: "Provisional ball. Enter any penalties separately."
            ) {
              HStack {
                Button("Count shot") { store.resolve(s.id, used: true) }
                Spacer()
                Button("Abandon ball") { store.resolve(s.id, used: false) }
              }.frame(minHeight: 44)
            }
          }
          ForEach(r.checks) { check in
            let i = check.id
            let score = r.scores[i]
            let hole = r.holeNumbers[i]
            BacklogSurfaceCard(title: "Hole \(hole) · Par \(r.pars[i])", subtitle: check.reason) {
              if score.strokes > 0 { GameLine("Card", scoreText(score)) }
              if let log = check.tracked {
                GameLine("Logged", scoreText(log))
              }
              HStack {
                Button("Edit score") { editor = i }.accessibilityIdentifier("reviewScore.\(hole)")
                Spacer()
                if let log = check.tracked, r.pickups?[hole] == nil, r.canFinish {
                  Button("Use logged") {
                    store.setScore(
                      for: course, holeIndex: i, strokes: log.strokes, putts: log.putts)
                  }.accessibilityIdentifier("acceptLog.\(hole)")
                }
              }.frame(minHeight: 44)
            }
          }
          if r.checks.isEmpty { Text("All scheduled holes reviewed.") }
        }.navigationTitle("Check scorecard").navigationBarTitleDisplayMode(.inline)
          .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Back") { dismiss() } } }
          .safeAreaInset(edge: .bottom) {
            VStack {
              if !r.canFinish {
                Text("Resolve pending shots and provisionals first.").foregroundStyle(Theme.flag)
              }
              PrimaryButton(title: "Finish with this card", disabled: !r.canFinish) {
                confirm = true
              }
              .accessibilityIdentifier("finishReviewed")
            }.padding().background(Theme.paper)
          }
          .confirmationDialog(
            "Save \(r.playedCount) scored holes and \(r.strokes) strokes? Unscored holes stay blank.",
            isPresented: $confirm, titleVisibility: .visible
          ) {
            Button("Finish round") { if store.activeRound?.canFinish == true { finish() } }
          }
          .sheet(isPresented: Binding(get: { editor != nil }, set: { if !$0 { editor = nil } })) {
            if let i = editor {
              HoleScoreEditorSheet(
                course: course, holeIndex: i, isCurrentHole: true, store: store, onJumpToHole: {})
            }
          }
      }
    }.tint(Theme.green)
  }
}

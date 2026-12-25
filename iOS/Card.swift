import SwiftUI

struct Scorecard: View {
  let course: Course
  @Binding var index: Int
  @ObservedObject var store: RoundStore
  @Environment(\.dismiss) private var dismiss

  @State private var showingBackNine: Bool = false
  @State private var editingHoleIndex: Int? = nil
  @State private var confirmingClear = false

  private var allScores: [HoleScore] {
    store.scores(for: course)
  }

  private var visibleIndices: Range<Int> {
    if store.roundLength != .eighteen || course.holes.count <= 9 {
      return store.roundLength.activeIndices(for: course.holes.count)
    }
    return showingBackNine ? 9..<min(18, course.holes.count) : 0..<9
  }

  private var summaryMetrics: (strokes: Int, diff: Int, putts: Int, played: Int) {
    let scores = allScores
    var totalStrokes = 0
    var totalPar = 0
    var totalPutts = 0
    var playedCount = 0
    for i in scores.indices where scores[i].strokes > 0 {
      totalStrokes += scores[i].strokes
      totalPar += course.holes[i].par
      totalPutts += scores[i].putts
      playedCount += 1
    }
    return (totalStrokes, totalStrokes - totalPar, totalPutts, playedCount)
  }

  private func relationText(_ diff: Int, played: Int) -> String {
    guard played > 0 else { return "Even" }
    if diff == 0 { return "E" }
    return diff > 0 ? "+\(diff)" : "\(diff)"
  }

  var body: some View {
    let scores = allScores
    let metrics = summaryMetrics

    VStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 12) {
        HStack(alignment: .firstTextBaseline) {
          Text("Scorecard")
            .font(Theme.condensedScaled(44, relativeTo: .largeTitle))
            .foregroundStyle(Theme.ink)
          Spacer()
          if store.canUndo {
            Button {
              store.undoLastEdit()
            } label: {
              Image(systemName: "arrow.uturn.backward").frame(width: 44, height: 44)
            }.accessibilityLabel("Undo last change").foregroundStyle(Theme.green)
          }
          if store.activeRound?.hasContent == true {
            Button("Clear") {
              confirmingClear = true
            }
            .font(Theme.semiBold(15, relativeTo: .subheadline))
            .foregroundStyle(Theme.flag)
            .frame(minWidth: 44, minHeight: 44)
            .buttonStyle(.plain)
          }
        }

        // Totals strip
        HStack(alignment: .lastTextBaseline, spacing: 16) {
          VStack(alignment: .leading, spacing: 2) {
            Text(course.name)
              .font(Theme.semiBold(17))
              .foregroundStyle(Theme.ink)
              .lineLimit(1)
            Text(
              metrics.played == 0
                ? "Tap any hole to enter strokes and putts"
                : "\(metrics.played) of \(store.roundLength.activeIndices(for:course.holes.count).count) holes · \(metrics.putts) putts"
            )
            .font(Theme.regular(14, relativeTo: .subheadline))
            .foregroundStyle(Theme.muted)
          }
          Spacer()
          HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(metrics.played == 0 ? "—" : "\(metrics.strokes)")
              .font(Theme.condensedScaled(36, relativeTo: .title))
              .monospacedDigit()
              .foregroundStyle(Theme.ink)
            Text("(\(relationText(metrics.diff, played: metrics.played)))")
              .font(Theme.condensedScaled(26, relativeTo: .title2))
              .foregroundStyle(Theme.muted)
          }
        }

        if course.holes.count > 9 && store.roundLength == .eighteen {
          YardageSegmentedControl(
            label: "Nine",
            options: [("Front 9", false), ("Back 9", true)],
            selection: $showingBackNine
          )
        }
      }
      .padding(.horizontal, 20)
      .padding(.top, 14)
      .padding(.bottom, 10)

      Divider().overlay(Theme.line)

      ScrollView {
        VStack(spacing: 0) {
          ForEach(visibleIndices, id: \.self) { i in
            holeRow(holeIndex: i, score: scores[i])
          }

          // Nine subtotal row
          let ninePlayed = visibleIndices.filter { scores[$0].strokes > 0 }
          let nineStrokes = ninePlayed.reduce(0) { $0 + scores[$1].strokes }
          let ninePar = visibleIndices.reduce(0) { $0 + course.holes[$1].par }
          let ninePutts = ninePlayed.reduce(0) { $0 + scores[$1].putts }

          HStack {
            VStack(alignment: .leading, spacing: 2) {
              Text(
                course.holes.count > 9
                  ? (showingBackNine ? "Back 9 total" : "Front 9 total")
                  : "Total"
              )
              .font(Theme.semiBold(17))
              .foregroundStyle(Theme.ink)
              Text(
                "Par \(ninePar)"
                  + (ninePlayed.isEmpty ? "" : " · \(ninePutts) putts")
              )
              .font(Theme.regular(14, relativeTo: .subheadline))
              .foregroundStyle(Theme.muted)
            }
            Spacer()
            Text(ninePlayed.isEmpty ? "—" : "\(nineStrokes)")
              .font(Theme.condensedScaled(30, relativeTo: .title2))
              .monospacedDigit()
              .foregroundStyle(Theme.ink)
          }
          .padding(.vertical, 14)
          .frame(minHeight: 56)
        }
        .padding(.horizontal, 20)
      }

      VStack(spacing: 8) {
        Divider().overlay(Theme.line)
        PrimaryButton(title: "Back to hole") {
          dismiss()
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 16)
      }
      .background(Theme.paper)
    }
    .background(Theme.paper.ignoresSafeArea())
    .preferredColorScheme(.light)
    .onAppear {
      showingBackNine = (index >= 9 || store.roundLength == .backNine) && course.holes.count > 9
    }
    .sheet(
      isPresented: Binding(
        get: { editingHoleIndex != nil },
        set: { if !$0 { editingHoleIndex = nil } }
      )
    ) {
      if let holeIdx = editingHoleIndex {
        HoleScoreEditorSheet(
          course: course,
          holeIndex: holeIdx,
          isCurrentHole: holeIdx == index,
          store: store,
          onJumpToHole: {
            index = holeIdx
            editingHoleIndex = nil
            dismiss()
          }
        )
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(20)
        .presentationBackground(Theme.paper)
      }
    }
    .confirmationDialog(
      "Clear all scores, shots and pending detections for this round?",
      isPresented: $confirmingClear,
      titleVisibility: .visible
    ) {
      Button("Clear round", role: .destructive) {
        store.clearRound(for: course)
      }
    }
  }

  private func holeRow(holeIndex: Int, score: HoleScore) -> some View {
    let hole = course.holes[holeIndex]
    let loggedCount = store.shots(for: course, holeNumber: hole.number).count
    let isCurrent = holeIndex == index

    var detail = "Par \(hole.par)"
    if score.strokes > 0 {
      detail += " · \(score.putts) \(score.putts == 1 ? "putt" : "putts")"
    } else if loggedCount > 0 {
      detail += " · \(loggedCount) \(loggedCount == 1 ? "shot" : "shots") logged"
    }

    let delta = score.strokes - hole.par
    let deltaText: String? =
      score.strokes > 0
      ? (delta == 0 ? "E" : (delta > 0 ? "+\(delta)" : "\(delta)"))
      : nil

    return Button {
      editingHoleIndex = holeIndex
    } label: {
      VStack(spacing: 0) {
        HStack(spacing: 12) {
          VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
              Text("Hole \(hole.number)")
                .font(Theme.semiBold(17))
                .foregroundStyle(Theme.ink)
              if isCurrent {
                Text("Playing")
                  .font(Theme.semiBold(12, relativeTo: .caption))
                  .foregroundStyle(Theme.green)
                  .padding(.horizontal, 7)
                  .padding(.vertical, 2)
                  .background(Theme.greenTint, in: Capsule())
              }
            }
            Text(detail)
              .font(Theme.regular(14, relativeTo: .subheadline))
              .foregroundStyle(Theme.muted)
          }
          Spacer()
          if let deltaText {
            Text(deltaText)
              .font(Theme.semiBold(14, relativeTo: .subheadline))
              .foregroundStyle(delta < 0 ? Theme.green : Theme.muted)
          }
          Text(score.strokes == 0 ? "—" : "\(score.strokes)")
            .font(Theme.condensedScaled(30, relativeTo: .title2))
            .monospacedDigit()
            .foregroundStyle(Theme.ink)
            .frame(minWidth: 34, alignment: .trailing)
        }
        .padding(.vertical, 5)
        .frame(minHeight: 52)
        .contentShape(Rectangle())

        Rectangle()
          .fill(Theme.line)
          .frame(height: 1)
      }
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("scoreRow.\(hole.number)")
    .accessibilityLabel(
      "Hole \(hole.number), \(detail), "
        + (score.strokes == 0 ? "no score yet" : "\(score.strokes) strokes")
    )
  }
}

struct HoleScoreEditorSheet: View {
  let course: Course
  let holeIndex: Int
  let isCurrentHole: Bool
  @ObservedObject var store: RoundStore
  let onJumpToHole: () -> Void
  @Environment(\.dismiss) private var dismiss

  @State private var strokes: Int = 4
  @State private var putts: Int = 2
  @State private var fairway: Bool?
  @State private var green: Bool?
  @State private var save: Bool?

  private func stat(_ label: String, _ value: Binding<Bool?>) -> some View {
    HStack {
      Text(label).font(Theme.semiBold(15))
      Spacer()
      YardageSegmentedControl(
        label: label, options: [("—", nil), ("Yes", true), ("No", false)], selection: value
      )
      .frame(maxWidth: 175)
    }
  }

  private var hole: Hole { course.holes[holeIndex] }
  private var existing: HoleScore { store.scores(for: course)[holeIndex] }

  var body: some View {
    ScrollView {
      VStack(spacing: 14) {
        SheetHandle()

        HStack {
          Text("Hole \(hole.number) · Par \(hole.par)")
            .font(Theme.semiBold(18))
            .foregroundStyle(Theme.ink)
          Spacer()
          if existing.strokes > 0 {
            Button("Clear hole") {
              store.setScore(for: course, holeIndex: holeIndex, strokes: 0, putts: 2)
              if store.storageError == nil { dismiss() }
            }
            .font(Theme.semiBold(14, relativeTo: .subheadline))
            .foregroundStyle(Theme.flag)
            .frame(minHeight: 44)
            .buttonStyle(.plain)
          }
        }

        QuickScoreGrid(
          holePar: hole.par,
          delta: Binding(
            get: { strokes - hole.par },
            set: { delta in
              strokes = max(1, hole.par + delta)
              putts = min(strokes, putts)
            }))
        if let issue = store.storageError { Text(issue).foregroundStyle(Theme.flag) }
        StepperRow(
          title: "Strokes",
          detail: "Total strokes on Hole \(hole.number)",
          valueText: "\(strokes)",
          canDecrement: strokes > 1,
          decrement: {
            strokes = max(1, strokes - 1)
            putts = min(putts, strokes)
          },
          increment: { strokes += 1 }
        )

        Divider().overlay(Theme.line)

        StepperRow(
          title: "Putts",
          detail: "Strokes on the green",
          valueText: "\(putts)",
          canDecrement: putts > 0,
          decrement: { putts = max(0, putts - 1) },
          increment: {
            putts += 1
            if strokes < putts { strokes = putts }
          }
        )

        VStack(spacing: 6) {
          if hole.par > 3 { stat("Fairway hit", $fairway) }
          stat("Green in regulation", $green)
          stat("Up and down", $save)
        }
        .foregroundStyle(Theme.ink)
        HStack(spacing: 12) {
          if !isCurrentHole {
            SecondaryButton(title: "Open Hole \(hole.number)") {
              onJumpToHole()
            }
          }
          PrimaryButton(title: "Save score") {
            store.setScore(
              for: course, holeIndex: holeIndex,
              score: HoleScore(
                strokes: strokes, putts: putts, fairwayHit: fairway, greenInRegulation: green,
                upAndDown: save))
            if store.storageError == nil { dismiss() }
          }
        }
      }
      .padding(.horizontal, 20)
      .padding(.bottom, 24)
    }
    .background(Theme.paper)
    .preferredColorScheme(.light)
    .onAppear {
      let suggestion = store.defaultScoreSuggestion(for: course, holeIndex: holeIndex)
      strokes = max(1, suggestion.strokes)
      putts = suggestion.putts
      fairway = suggestion.fairwayHit
      green = suggestion.greenInRegulation
      save = suggestion.upAndDown
    }
  }
}

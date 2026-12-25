import CoreLocation
import SwiftUI

struct ShotHeardSheet: View {
  let course: Course
  let layout: Layout
  let pending: PendingShot
  @ObservedObject var store: RoundStore
  let onChangeClub: (PendingShot) -> Void
  @Environment(\.dismiss) private var dismiss

  private var hole: Hole {
    course.holes.first { $0.number == pending.holeNumber } ?? course.holes[0]
  }

  private var distanceToGreenText: String {
    guard let d = pending.location?.distance(from: hole.green.location) else {
      return "No reliable GPS position"
    }
    return "\(store.formatDistanceWithUnit(d)) to center of green"
  }

  var body: some View {
    VStack(spacing: 14) {
      SheetHandle()

      HStack {
        VStack(alignment: .leading, spacing: 2) {
          Text("Hole \(pending.holeNumber) · " + (pending.evidence?.rawValue ?? "Shot heard"))
            .font(Theme.semiBold(18))
            .foregroundStyle(Theme.ink)
          Text(distanceToGreenText)
            .font(Theme.regular(14, relativeTo: .subheadline))
            .foregroundStyle(Theme.muted)
        }
        Spacer()
        Button("Later") {
          store.deferActivePendingShot()
          dismiss()
        }
        .font(Theme.semiBold(15, relativeTo: .subheadline))
        .foregroundStyle(Theme.muted)
        .frame(minWidth: 44, minHeight: 44)
        .buttonStyle(.plain)
        .accessibilityIdentifier("deferShotButton")
      }

      HoleMapPreview(layout: layout, hole: hole, highlight: pending.location)
        .frame(height: 156)

      switch pending.match {
      case .high(let club, _):
        VStack(spacing: 4) {
          Text(club)
            .font(Theme.condensedScaled(76, relativeTo: .largeTitle))
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .accessibilityIdentifier("heardClubTitle")
          Text("Confirm to save this shot to Hole \(pending.holeNumber)")
            .font(Theme.regular(14, relativeTo: .subheadline))
            .foregroundStyle(Theme.muted)
        }
        .padding(.vertical, 2)

        PrimaryButton(title: "Save shot") {
          store.confirmPendingShot(pending.id, club: club, in: course)
          dismiss()
        }

        HStack(spacing: 12) {
          SecondaryButton(title: "Change club") {
            onChangeClub(pending)
          }
          SecondaryButton(title: "Not a shot") {
            store.discardPendingShot(pending.id)
            dismiss()
          }
        }

      case .uncertain(let first, let second):
        VStack(alignment: .leading, spacing: 6) {
          Text("Two sensors sounded close")
            .font(Theme.semiBold(18))
            .foregroundStyle(Theme.ink)
          Text("Choose the club you swung, or pick another club.")
            .font(Theme.regular(14, relativeTo: .subheadline))
            .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        HStack(spacing: 12) {
          uncertainChoiceButton(first)
          uncertainChoiceButton(second)
        }

        HStack(spacing: 12) {
          SecondaryButton(title: "Other club") {
            onChangeClub(pending)
          }
          SecondaryButton(title: "Not a shot") {
            store.discardPendingShot(pending.id)
            dismiss()
          }
        }
      }
    }
    .padding(.horizontal, 20)
    .padding(.bottom, 24)
    .frame(maxWidth: .infinity)
    .background(Theme.paper)
    .preferredColorScheme(.light)
  }

  private func uncertainChoiceButton(_ club: String) -> some View {
    Button {
      store.confirmPendingShot(pending.id, club: club, in: course)
      dismiss()
    } label: {
      Text(club)
        .font(Theme.condensedScaled(32, relativeTo: .title))
        .foregroundStyle(Theme.ink)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, minHeight: 64)
        .background(Theme.greenTint, in: RoundedRectangle(cornerRadius: 10))
        .overlay(
          RoundedRectangle(cornerRadius: 10)
            .strokeBorder(Theme.ink, lineWidth: 2)
        )
        .contentShape(RoundedRectangle(cornerRadius: 10))
    }
    .buttonStyle(.plain)
    .accessibilityLabel("Save shot with \(club)")
  }
}

struct ClubPickerSheet: View {
  enum Purpose: Identifiable {
    case manualShot(holeNumber: Int, location: CLLocation?)
    case resolvePending(PendingShot)
    case resolveUnrecognised(UnrecognisedBurst)
    case editExisting(LoggedShot)

    var id: String {
      switch self {
      case .manualShot(let hole, _): return "manual-\(hole)"
      case .resolvePending(let p): return "pending-\(p.id.uuidString)"
      case .resolveUnrecognised(let u): return "unrec-\(u.detectedAt.timeIntervalSince1970)"
      case .editExisting(let s): return "edit-\(s.id.uuidString)"
      }
    }
  }

  let course: Course
  let purpose: Purpose
  @ObservedObject var store: RoundStore
  @Environment(\.dismiss) private var dismiss

  @State private var penalties = 0
  @State private var role: ShotRole?
  @State private var excluded = false
  @State private var lie: String?
  @State private var afterDrop = false
  @State private var ballStatus: BallStatus?
  @State private var recovery: Bool = false

  init(course: Course, purpose: Purpose, store: RoundStore) {
    self.course = course
    self.purpose = purpose
    self.store = store
    if case .editExisting(let shot) = purpose {
      _penalties = State(initialValue: shot.penaltyStrokes)
      _role = State(initialValue: shot.role)
      _excluded = State(initialValue: shot.excludedFromDistance ?? false)
      _lie = State(initialValue: shot.startLie)
      _afterDrop = State(initialValue: shot.afterDrop ?? false)
      _ballStatus = State(initialValue: shot.ballStatus)
      _recovery = State(initialValue: shot.recovery)
    }
  }

  private var titleText: String {
    switch purpose {
    case .manualShot(let hole, _): return "Mark shot · Hole \(hole)"
    case .resolvePending(let p): return "Choose club · Hole \(p.holeNumber)"
    case .resolveUnrecognised(let u): return "Pick club · Hole \(u.holeNumber)"
    case .editExisting: return "Change club"
    }
  }

  private var currentClub: String? {
    if case .editExisting(let shot) = purpose { return shot.club }
    return nil
  }

  var body: some View {
    VStack(spacing: 14) {
      SheetHandle()

      HStack {
        Text(titleText)
          .font(Theme.semiBold(18))
          .foregroundStyle(Theme.ink)
        Spacer()
        Button("Cancel") {
          dismiss()
        }
        .font(Theme.semiBold(16))
        .foregroundStyle(Theme.muted)
        .frame(minWidth: 44, minHeight: 44)
        .buttonStyle(.plain)
      }

      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          if let recent = store.lastUsedClub, currentClub == nil {
            VStack(alignment: .leading, spacing: 8) {
              Text("Last used")
                .font(Theme.regular(14, relativeTo: .caption))
                .foregroundStyle(Theme.muted)
              clubPill(recent, highlighted: true)
            }
          }

          VStack(alignment: .leading, spacing: 8) {
            Text("Bag")
              .font(Theme.regular(14, relativeTo: .caption))
              .foregroundStyle(Theme.muted)
            LazyVGrid(
              columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
              spacing: 10
            ) {
              ForEach(ClubCatalog.all, id: \.self) { club in
                clubPill(club, highlighted: currentClub == club)
              }
            }
          }
        }
        .padding(.vertical, 4)
      }

      Divider().overlay(Theme.line)

      HStack(spacing: 10) {
        Menu {
          Picker("Penalty strokes", selection: $penalties) {
            ForEach(0...max(5, penalties), id: \.self) { count in
              Text(count == 0 ? "No penalty" : "+\(count)").tag(count)
            }
          }
        } label: {
          Text(penalties == 0 ? "Penalty" : "+\(penalties) penalty").font(Theme.semiBold(15))
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(
              penalties > 0 ? Theme.greenTint : Theme.paper, in: RoundedRectangle(cornerRadius: 10)
            )
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line, lineWidth: 1.5))
        }.tint(Theme.ink)
        modifierToggle(title: "Recovery", isOn: $recovery)
        Menu {
          Picker("Shot type", selection: $role) {
            Text("Use club default").tag(Optional<ShotRole>.none)
            ForEach(ShotRole.allCases, id: \.self) { kind in Text(kind.rawValue).tag(Optional(kind))
            }
          }
          Menu("Starting lie") {
            Picker("Lie", selection: $lie) {
              Text("Unknown").tag(Optional<String>.none)
              ForEach(["tee", "fairway", "rough", "sand", "green"], id: \.self) { value in
                Text(value.capitalized).tag(Optional(value))
              }
            }
          }
          Toggle("After drop", isOn: $afterDrop)
          Picker("Ball", selection: $ballStatus) {
            Text("Original ball").tag(Optional<BallStatus>.none)
            ForEach(BallStatus.allCases, id: \.self) { status in
              Text(status.rawValue).tag(Optional(status))
            }
          }
          Toggle("Exclude from distance stats", isOn: $excluded)
        } label: {
          HStack(spacing: 5) {
            if excluded { Image(systemName: "eye.slash") }
            Text(
              ballStatus?.rawValue
                ?? (afterDrop ? "After drop" : role?.rawValue ?? lie?.capitalized ?? "Type & lie")
            ).font(Theme.semiBold(15))
              .lineLimit(1)
              .minimumScaleFactor(0.7)
          }
          .frame(maxWidth: .infinity, minHeight: 46)
          .background(
            role != nil || lie != nil || excluded ? Theme.greenTint : Theme.paper,
            in: RoundedRectangle(cornerRadius: 10)
          )
          .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line, lineWidth: 1.5))
        }.tint(Theme.ink)
      }
    }
    .padding(.horizontal, 20)
    .padding(.bottom, 24)
    .background(Theme.paper)
    .preferredColorScheme(.light)
  }

  private func clubPill(_ club: String, highlighted: Bool) -> some View {
    Button {
      commitSelection(club: club)
    } label: {
      HStack(spacing: 6) {
        Text(club)
          .font(Theme.semiBold(17))
          .lineLimit(1)
          .minimumScaleFactor(0.75)
        if store.bag[club] != nil {
          Circle()
            .fill(highlighted ? Theme.paper : Theme.green)
            .frame(width: 6, height: 6)
            .accessibilityHidden(true)
        }
      }
      .foregroundStyle(highlighted ? Theme.paper : Theme.ink)
      .frame(maxWidth: .infinity, minHeight: 52)
      .background(
        highlighted ? Theme.ink : Theme.paper,
        in: RoundedRectangle(cornerRadius: 10)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 10)
          .strokeBorder(Theme.ink, lineWidth: highlighted ? 0 : 2)
      )
      .contentShape(RoundedRectangle(cornerRadius: 10))
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("club.\(club)")
  }

  private func modifierToggle(title: String, isOn: Binding<Bool>) -> some View {
    Button {
      isOn.wrappedValue.toggle()
    } label: {
      HStack(spacing: 6) {
        Image(systemName: isOn.wrappedValue ? "checkmark.circle.fill" : "circle")
          .font(.system(size: 15, weight: .semibold))
        Text(title)
          .font(Theme.semiBold(15, relativeTo: .subheadline))
          .lineLimit(1)
          .minimumScaleFactor(0.8)
      }
      .foregroundStyle(isOn.wrappedValue ? Theme.paper : Theme.ink)
      .padding(.horizontal, 12)
      .frame(maxWidth: .infinity, minHeight: 46)
      .background(
        isOn.wrappedValue ? Theme.ink : Theme.paper,
        in: RoundedRectangle(cornerRadius: 10)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 10)
          .strokeBorder(Theme.line, lineWidth: isOn.wrappedValue ? 0 : 1.5)
      )
      .contentShape(RoundedRectangle(cornerRadius: 10))
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isOn.wrappedValue ? .isSelected : [])
  }

  private func commitSelection(club: String) {
    switch purpose {
    case .manualShot(let holeNumber, let location):
      store.logShot(
        course: course,
        holeNumber: holeNumber,
        club: club,
        location: location,
        penalty: penalties > 0,
        recovery: recovery, penalties: penalties, role: role, excludedFromDistance: excluded,
        startLie: lie, afterDrop: afterDrop, ballStatus: ballStatus
      )
    case .resolvePending(let pending):
      store.confirmPendingShot(
        pending.id,
        club: club,
        penalty: penalties > 0,
        recovery: recovery, penalties: penalties, role: role, excludedFromDistance: excluded,
        startLie: lie, afterDrop: afterDrop, ballStatus: ballStatus,
        in: course
      )
    case .resolveUnrecognised(let burst):
      store.unrecognisedBurst = nil
      store.logShot(
        course: course,
        holeNumber: burst.holeNumber,
        club: club,
        location: burst.location,
        penalty: penalties > 0,
        recovery: recovery,
        timestamp: burst.detectedAt, penalties: penalties, role: role,
        excludedFromDistance: excluded, startLie: lie, afterDrop: afterDrop, ballStatus: ballStatus
      )
    case .editExisting(let shot):
      store.updateShot(
        course: course,
        shotID: shot.id,
        newClub: club,
        penalty: penalties > 0,
        recovery: recovery, penalties: penalties, role: role, excludedFromDistance: excluded,
        startLie: lie, afterDrop: afterDrop, ballStatus: ballStatus
      )
    }
    if store.storageError == nil { dismiss() }
  }
}

struct ShotEditorSheet: View {
  let course: Course
  let shot: LoggedShot
  @ObservedObject var store: RoundStore
  let onChangeClub: (LoggedShot) -> Void
  @Environment(\.dismiss) private var dismiss

  private var distanceText: String {
    if let meters = store.measuredDistanceMeters(for: shot, in: course) {
      return store.formatDistanceWithUnit(meters)
    }
    return shot.location == nil ? "No GPS position" : "Pending next shot"
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Spacer()
        SheetHandle()
        Spacer()
      }

      HStack(alignment: .firstTextBaseline) {
        VStack(alignment: .leading, spacing: 4) {
          Text(shot.club)
            .font(Theme.condensedScaled(44, relativeTo: .largeTitle))
            .foregroundStyle(Theme.ink)
          HStack(spacing: 8) {
            Text("Hole \(shot.holeNumber)")
              .font(Theme.regular(14, relativeTo: .subheadline))
              .foregroundStyle(Theme.muted)
            if shot.penalty {
              tagPill("+\(shot.penaltyStrokes)")
            }
            if let role = shot.role { tagPill(role.rawValue) }
            if shot.recovery {
              tagPill("Recovery")
            }
          }
        }
        Spacer()
        Text(distanceText)
          .font(
            store.measuredDistanceMeters(for: shot, in: course) != nil
              ? Theme.condensedScaled(30, relativeTo: .title2)
              : Theme.regular(16)
          )
          .foregroundStyle(
            store.measuredDistanceMeters(for: shot, in: course) != nil ? Theme.ink : Theme.muted
          )
      }

      Divider().overlay(Theme.line)

      HStack(spacing: 12) {
        SecondaryButton(title: "Change club") {
          let targetShot = shot
          dismiss()
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            onChangeClub(targetShot)
          }
        }
        SecondaryButton(title: "Delete shot", roleColor: Theme.flag) {
          store.deleteShot(course: course, shotID: shot.id)
          dismiss()
        }
      }
    }
    .padding(.horizontal, 20)
    .padding(.bottom, 24)
    .background(Theme.paper)
    .preferredColorScheme(.light)
  }

  private func tagPill(_ text: String) -> some View {
    Text(text)
      .font(Theme.semiBold(12, relativeTo: .caption))
      .foregroundStyle(Theme.ink)
      .padding(.horizontal, 8)
      .padding(.vertical, 3)
      .background(Theme.line.opacity(0.6), in: Capsule())
  }
}

import CoreLocation
import SwiftUI
import UIKit

struct Point: Decodable {
  let lat, lon: Double
  var location: CLLocation { CLLocation(latitude: lat, longitude: lon) }
}

struct Hole: Decodable {
  let number, par: Int
  let front, back: Point?
  let green, tee: Point
}

struct Course: Decodable, Equatable {
  let name, id: String
  let holes: [Hole]
  static func == (lhs: Course, rhs: Course) -> Bool { lhs.id == rhs.id }
}

final class GPS: NSObject, ObservableObject, CLLocationManagerDelegate {
  let manager = CLLocationManager()
  @Published var fix: CLLocation?
  @Published var denied = false
  @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined
  var active = false

  override init() {
    super.init()
    manager.delegate = self
    manager.desiredAccuracy = kCLLocationAccuracyBest
    refreshAuthorization()
  }

  func refreshAuthorization() {
    authorizationStatus = manager.authorizationStatus
    denied = [.restricted, .denied].contains(authorizationStatus)
  }

  func requestPermission() {
    manager.requestWhenInUseAuthorization()
  }

  func trackInBackground(_ enabled: Bool) {
    manager.showsBackgroundLocationIndicator = enabled
    manager.allowsBackgroundLocationUpdates = enabled
    manager.pausesLocationUpdatesAutomatically = !enabled
  }

  func toggle(_ on: Bool) {
    active = on
    if !on {
      manager.stopUpdatingLocation()
      fix = nil
      return
    }
    refreshAuthorization()
    if authorizationStatus == .notDetermined {
      manager.requestWhenInUseAuthorization()
    } else if [.authorizedAlways, .authorizedWhenInUse].contains(authorizationStatus) {
      manager.startUpdatingLocation()
    }
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    refreshAuthorization()
    if denied { fix = nil }
    if active && [.authorizedAlways, .authorizedWhenInUse].contains(authorizationStatus) {
      manager.startUpdatingLocation()
    }
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    if active { fix = locations.last }
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    fix = nil
  }
}

@main
struct YardageApp: App {
  @StateObject private var store: RoundStore
  @StateObject private var monitor: AcousticMonitor

  init() {
    Theme.ensureFonts()
    #if targetEnvironment(simulator)
      if CommandLine.arguments.contains("-resetState"),
        let domain = Bundle.main.bundleIdentifier
      {
        UserDefaults.standard.removePersistentDomain(forName: domain)
      }
    #endif
    let createdStore = RoundStore()
    let createdMonitor = AcousticMonitor()
    #if targetEnvironment(simulator)
      if CommandLine.arguments.contains("-seedDemoBag")
        || CommandLine.arguments.contains("-demoShotHeard")
        || CommandLine.arguments.contains("-demoUncertainShot")
      {
        createdStore.registerSensor(.sampleTagA, for: "7 iron")
        createdStore.registerSensor(.sampleTagB, for: "8 iron")
      }
    #endif
    _store = StateObject(wrappedValue: createdStore)
    _monitor = StateObject(wrappedValue: createdMonitor)
  }

  var body: some Scene {
    WindowGroup {
      Home(store: store, monitor: monitor)
        .preferredColorScheme(.light)
    }
  }
}

struct GPSReading {
  let origin: CLLocation
  let mapGolferFix: CLLocation?
  let usingLiveGPS: Bool
  let approximate: Bool
  let statusLine: String?
}

struct Round: View {
  let course: Course
  @ObservedObject var store: RoundStore
  @ObservedObject var monitor: AcousticMonitor
  let clubs: [StrategyClub]
  let exit: () -> Void

  @AppStorage var index: Int
  @StateObject private var gps = GPS()

  @State private var roundActive = false
  @State private var showingScorecard = false
  @State private var showingRoundMenu = false
  @State private var showingBag = false
  @State private var showingHolePicker = false
  @State private var showingSensorsOffAlert = false
  @State private var pickerPurpose: ClubPickerSheet.Purpose? = nil
  @State private var editingShot: LoggedShot? = nil
  @State private var quickScoreHoleIndex: Int? = nil

  // Tee-box advance tracking
  @State private var visitedCurrentGreen = false
  @State private var nextTeeArrivalDate: Date? = nil
  @State private var teeAdvanceHoleIndex: Int? = nil
  @State private var dismissedAdvanceForHole: Int? = nil
  @State private var didRunDemoTrigger = false

  @Environment(\.dynamicTypeSize) private var dynamicType
  @Environment(\.scenePhase) private var scenePhase

  init(
    course: Course,
    store: RoundStore,
    monitor: AcousticMonitor,
    clubs: [StrategyClub],
    exit: @escaping () -> Void
  ) {
    self.course = course
    self.store = store
    self.monitor = monitor
    self.clubs = clubs
    self.exit = exit
    _index = AppStorage(wrappedValue: 0, "last." + course.id)
    #if targetEnvironment(simulator)
      if CommandLine.arguments.contains("-showHolePicker") {
        _showingHolePicker = State(initialValue: true)
      }
    #endif
  }

  private var scheduled: Range<Int> { store.roundLength.activeIndices(for: course.holes.count) }
  private var safeIndex: Int {
    min(max(scheduled.lowerBound, index), scheduled.upperBound - 1)
  }

  private var hole: Hole {
    course.holes[safeIndex]
  }

  private var layout: Layout {
    Layout.all[course.id] ?? Layout(lines: [:], layers: [])
  }

  private func reading(at now: Date) -> GPSReading {
    #if targetEnvironment(simulator)
      if CommandLine.arguments.contains("-demoWeakGPS") {
        let midLat = hole.tee.lat * 0.24 + hole.green.lat * 0.76
        let midLon = hole.tee.lon * 0.24 + hole.green.lon * 0.76
        let approxFix = CLLocation(
          coordinate: CLLocationCoordinate2D(latitude: midLat, longitude: midLon),
          altitude: 0,
          horizontalAccuracy: 32,
          verticalAccuracy: 10,
          timestamp: now
        )
        return GPSReading(
          origin: approxFix,
          mapGolferFix: approxFix,
          usingLiveGPS: true,
          approximate: true,
          statusLine: "Location approximate"
        )
      }
    #endif

    if let fix = gps.fix, fix.distance(from: hole.green.location) <= 2500 {
      let age = abs(now.timeIntervalSince(fix.timestamp))
      let weak = fix.horizontalAccuracy < 0 || fix.horizontalAccuracy > 20 || age > 15
      return GPSReading(
        origin: fix,
        mapGolferFix: fix,
        usingLiveGPS: true,
        approximate: weak,
        statusLine: weak ? "Location approximate" : nil
      )
    }

    return GPSReading(
      origin: hole.tee.location,
      mapGolferFix: nil,
      usingLiveGPS: false,
      approximate: false,
      statusLine: nil
    )
  }

  var body: some View {
    TimelineView(.periodic(from: .now, by: 1)) { timeline in
      let gpsState = reading(at: timeline.date)
      let currentShots = store.shots(for: course, holeNumber: hole.number)

      VStack(spacing: 14) {
        headerRow(gpsState: gpsState)

        bannersStack(now: timeline.date, gpsState: gpsState)

        HoleMap(
          layout: layout,
          hole: hole,
          golferFix: gpsState.mapGolferFix,
          usingLiveGPS: gpsState.usingLiveGPS,
          meters: store.meters,
          shots: currentShots, clubs: clubs,
          storedPin: store.activeRound?.pins?[hole.number],
          pinChanged: { point in store.setPin(point, holeNumber: hole.number) },
          onSelectShot: { shot in
            editingShot = shot
          }
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .layoutPriority(1)

        distanceReadout(gpsState: gpsState)

        HStack(spacing: 12) {
          SecondaryButton(title: "Scorecard") {
            showingScorecard = true
          }
          PrimaryButton(title: "Mark shot") {
            let fix = ShotFix(gps.fix, at: Date(), near: hole.green.location) == nil ? nil : gps.fix
            pickerPurpose = .manualShot(holeNumber: hole.number, location: fix)
          }
        }
      }
      .padding(.horizontal, 20)
      .padding(.top, 10)
      .padding(.bottom, 16)
      .frame(maxWidth: 600, maxHeight: .infinity)
      .onChange(of: gps.fix) { _, newFix in
        evaluateTeeBoxAdvance(fix: newFix, now: timeline.date)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Theme.paper.ignoresSafeArea())
    .preferredColorScheme(.light)
    .sensoryFeedback(.selection, trigger: safeIndex)
    .onAppear {
      roundActive = true
      store.loadCourseStateIfNeeded(course)
      if [.authorizedWhenInUse, .authorizedAlways].contains(gps.authorizationStatus) {
        gps.toggle(true)
      }
      connectAcousticCallbacks()
      syncRoundListening()
      runSimulatorDemoIfRequested()
    }
    .onDisappear {
      roundActive = false
      gps.trackInBackground(false)
      monitor.onDetection = nil
      monitor.onNotificationDecision = nil
      gps.toggle(false)
      if monitor.mode == .roundListening {
        monitor.stop()
      }
    }
    .onChange(of: monitor.mode) { _, mode in
      gps.trackInBackground(roundActive && mode == .roundListening && gps.active)
    }
    .onChange(of: store.autoListeningEnabled) { _, _ in
      syncRoundListening()
    }
    .onChange(of: safeIndex) { _, _ in
      store.recordHole(safeIndex)
      monitor.resetDetection()
      connectAcousticCallbacks()
      visitedCurrentGreen = false
      nextTeeArrivalDate = nil
      teeAdvanceHoleIndex = nil
    }
    .sheet(
      item: Binding(
        get: { store.activePendingShot },
        set: { updated in
          if updated == nil {
            store.deferActivePendingShot()
          }
        }
      )
    ) { pending in
      ShotHeardSheet(
        course: course,
        layout: layout,
        pending: pending,
        store: store,
        onChangeClub: { shotToChange in
          store.deferActivePendingShot()
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            pickerPurpose = .resolvePending(shotToChange)
          }
        }
      )
      .presentationDetents([.height(490), .large])
      .presentationDragIndicator(.hidden)
      .presentationCornerRadius(20)
      .presentationBackground(Theme.paper)
    }
    .sheet(item: $pickerPurpose) { purpose in
      ClubPickerSheet(course: course, purpose: purpose, store: store)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(20)
        .presentationBackground(Theme.paper)
    }
    .sheet(item: $editingShot) { shot in
      ShotEditorSheet(
        course: course,
        shot: shot,
        store: store,
        onChangeClub: { shotToEdit in
          pickerPurpose = .editExisting(shotToEdit)
        }
      )
      .presentationDetents([.height(250)])
      .presentationDragIndicator(.hidden)
      .presentationCornerRadius(20)
      .presentationBackground(Theme.paper)
    }
    .sheet(isPresented: $showingScorecard) {
      Scorecard(course: course, index: $index, store: store)
    }
    .sheet(isPresented: $showingRoundMenu, onDismiss: syncRoundListening) {
      RoundSummaryView(
        course: course,
        layout: layout,
        store: store,
        monitor: monitor,
        onOpenClubs: {
          monitor.stop()
          showingRoundMenu = false
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            showingBag = true
          }
        },
        gps: gps, hole: hole,
        onPause: {
          roundActive = false
          showingRoundMenu = false
          monitor.stop()
          gps.toggle(false)
          store.pauseSession()
          exit()
        },
        onEndRound: {
          guard store.pendingShots.isEmpty, store.finishSession() else { return }
          roundActive = false
          showingRoundMenu = false
          gps.toggle(false)
          monitor.stop()
          exit()
        }
      )
    }
    .sheet(isPresented: $showingBag, onDismiss: syncRoundListening) {
      ClubBag(store: store, monitor: monitor).onAppear {
        if monitor.mode == .roundListening { monitor.stop() }
      }
    }
    .sheet(isPresented: $showingHolePicker) {
      holeChooserSheet
    }
    .sheet(
      isPresented: Binding(
        get: { quickScoreHoleIndex != nil },
        set: { if !$0 { quickScoreHoleIndex = nil } }
      )
    ) {
      if let idx = quickScoreHoleIndex {
        QuickHoleScoreSheet(
          course: course,
          holeIndex: idx,
          store: store,
          onSaved: {
            let next = min(scheduled.upperBound - 1, idx + 1)
            index = next
            teeAdvanceHoleIndex = nil
            quickScoreHoleIndex = nil
          }
        )
        .presentationDetents([.height(320)])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(20)
        .presentationBackground(Theme.paper)
      }
    }
    .alert("Sensors off", isPresented: $showingSensorsOffAlert) {
      if monitor.micPermission == .denied {
        Button("Open Settings") {
          if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
          }
        }
      } else {
        Button("Enable listening") {
          store.autoListeningEnabled = true
          monitor.roundPaused = false
          syncRoundListening()
        }
      }
      Button("Manage clubs") {
        showingBag = true
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text(
        monitor.micPermission == .denied
          ? "Allow microphone access in Settings to recognise club sensors. Mark shot still works by hand."
          : "Turn acoustic listening back on to recognise club sensors during this round."
      )
    }
  }

  // MARK: - Header & Hole navigation

  private func headerRow(gpsState: GPSReading) -> some View {
    let holeLength = store.holeLengthMeters(hole, layout: layout)
    let holeDetail = "Par \(hole.par) · \(store.formatDistanceWithUnit(holeLength))"
    let fullSpoken =
      holeDetail + (gpsState.statusLine.map { ", \($0)" } ?? "")

    return HStack(alignment: .center, spacing: 8) {
      Button {
        showingRoundMenu = true
      } label: {
        Image(systemName: "line.3.horizontal")
          .font(.system(size: 18, weight: .semibold))
          .foregroundStyle(Theme.ink)
          .frame(width: 44, height: 44)
          .background(
            RoundedRectangle(cornerRadius: 10)
              .strokeBorder(Theme.line, lineWidth: 1.5)
          )
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("roundMenuButton")
      .accessibilityLabel("Round summary and settings")

      HStack(spacing: 2) {
        Button {
          if safeIndex > scheduled.lowerBound { index = safeIndex - 1 }
        } label: {
          Image(systemName: "chevron.left")
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(Theme.ink.opacity(safeIndex == scheduled.lowerBound ? 0.3 : 1))
            .frame(width: 36, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(safeIndex == scheduled.lowerBound)
        .accessibilityLabel("Previous hole")

        Button {
          showingHolePicker = true
        } label: {
          VStack(alignment: .center, spacing: 0) {
            Text("Hole \(hole.number)")
              .font(Theme.condensedScaled(44, relativeTo: .largeTitle))
              .foregroundStyle(Theme.ink)
              .lineLimit(1)
            Text(holeDetail)
              .font(Theme.regular(14, relativeTo: .subheadline))
              .foregroundStyle(Theme.muted)
              .lineLimit(1)
          }
          .fixedSize(horizontal: true, vertical: false)
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .layoutPriority(1)
        .accessibilityIdentifier("holeTitleButton")
        .accessibilityLabel("Hole \(hole.number), \(fullSpoken)")
        .accessibilityHint("Tap to choose a hole, or swipe left and right to change holes")
        .gesture(
          DragGesture(minimumDistance: 24)
            .onEnded { value in
              if value.translation.width < -30 && safeIndex + 1 < scheduled.upperBound {
                index = safeIndex + 1
              } else if value.translation.width > 30 && safeIndex > scheduled.lowerBound {
                index = safeIndex - 1
              }
            }
        )

        Button {
          if safeIndex + 1 < scheduled.upperBound {
            index = safeIndex + 1
          } else {
            showingRoundMenu = true
          }
        } label: {
          Image(systemName: "chevron.right")
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(Theme.ink)
            .frame(width: 36, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
          safeIndex + 1 < scheduled.upperBound ? "Next hole" : "Finish round summary"
        )
      }

      Spacer(minLength: 4)

      let badgeState = monitor.badgeState(autoListeningEnabled: store.autoListeningEnabled)
      ListeningStatusBadge(state: badgeState) {
        handleStatusBadgeTap(current: badgeState)
      }
    }
  }

  // MARK: - Banners

  @ViewBuilder
  private func bannersStack(now: Date, gpsState: GPSReading) -> some View {
    if let error = store.storageError {
      Text(error).font(Theme.regular(14)).foregroundStyle(Theme.flag)
    }
    if let ready = monitor.readyClub, monitor.mode == .roundListening {
      Text("Ready • " + ready).font(Theme.semiBold(15)).foregroundStyle(Theme.green)
    } else if let note = monitor.statusNote, monitor.mode == .idle {
      Text(note).font(Theme.regular(14)).foregroundStyle(Theme.flag)
    }
    if let savedClub = store.savedToastClub {
      HStack(spacing: 8) {
        Image(systemName: "checkmark.circle.fill")
          .foregroundStyle(Theme.green)
        Text("Saved \(savedClub)")
          .font(Theme.semiBold(15, relativeTo: .subheadline))
          .foregroundStyle(Theme.green)
        Spacer()
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 10)
      .background(Theme.greenTint, in: RoundedRectangle(cornerRadius: 12))
      .overlay(
        RoundedRectangle(cornerRadius: 12)
          .strokeBorder(Theme.green, lineWidth: 1)
      )
    }

    if !store.pendingShots.isEmpty && store.activePendingShotID == nil {
      let first = store.pendingShots[0]
      let count = store.pendingShots.count
      let mins = max(0, Int(now.timeIntervalSince(first.detectedAt) / 60))
      let elapsed = mins == 0 ? "Just now" : "\(mins)m ago"

      HStack(spacing: 10) {
        VStack(alignment: .leading, spacing: 2) {
          if count > 1 {
            Text("\(count) shots to review")
              .font(Theme.semiBold(15, relativeTo: .subheadline))
              .foregroundStyle(Theme.green)
            Text("First: \(first.bannerSummary) · Hole \(first.holeNumber)")
              .font(Theme.regular(14, relativeTo: .caption))
              .foregroundStyle(Theme.ink)
          } else {
            Text("\(first.bannerSummary) · \(elapsed)")
              .font(Theme.semiBold(16))
              .foregroundStyle(Theme.ink)
          }
        }
        Spacer()
        Button("Review") {
          store.reviewNextPendingShot()
        }
        .font(Theme.semiBold(16))
        .foregroundStyle(Theme.green)
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .buttonStyle(.plain)
        .accessibilityIdentifier("reviewPendingShotButton")
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 10)
      .background(Theme.greenTint, in: RoundedRectangle(cornerRadius: 12))
      .overlay(
        RoundedRectangle(cornerRadius: 12)
          .strokeBorder(Theme.green, lineWidth: 1)
      )
    }

    if let burst = store.unrecognisedBurst {
      HStack(spacing: 10) {
        Text("Sensor not recognised")
          .font(Theme.semiBold(16))
          .foregroundStyle(Theme.ink)
        Spacer()
        Button("Pick club") {
          pickerPurpose = .resolveUnrecognised(burst)
        }
        .font(Theme.semiBold(15, relativeTo: .subheadline))
        .foregroundStyle(Theme.ink)
        .frame(minHeight: 44)
        .buttonStyle(.plain)

        Button("Dismiss") {
          store.unrecognisedBurst = nil
        }
        .font(Theme.regular(15, relativeTo: .subheadline))
        .foregroundStyle(Theme.muted)
        .frame(minHeight: 44)
        .buttonStyle(.plain)
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 10)
      .background(Theme.flagTint, in: RoundedRectangle(cornerRadius: 12))
      .overlay(
        RoundedRectangle(cornerRadius: 12)
          .strokeBorder(Theme.flag, lineWidth: 1)
      )
      .accessibilityIdentifier("unrecognisedSensorBanner")
    }

    if let nextIdx = teeAdvanceHoleIndex, course.holes.indices.contains(nextIdx) {
      let nextHole = course.holes[nextIdx]
      HStack(spacing: 10) {
        VStack(alignment: .leading, spacing: 2) {
          Text("Move to Hole \(nextHole.number)")
            .font(Theme.semiBold(16))
            .foregroundStyle(Theme.ink)
          Text("Save your Hole \(hole.number) score before advancing")
            .font(Theme.regular(14, relativeTo: .caption))
            .foregroundStyle(Theme.muted)
        }
        Spacer()
        Button("Score") {
          quickScoreHoleIndex = safeIndex
        }
        .font(Theme.semiBold(15, relativeTo: .subheadline))
        .foregroundStyle(Theme.green)
        .frame(minHeight: 44)
        .buttonStyle(.plain)

        Button("Stay") {
          dismissedAdvanceForHole = hole.number
          teeAdvanceHoleIndex = nil
        }
        .font(Theme.regular(14, relativeTo: .subheadline))
        .foregroundStyle(Theme.muted)
        .frame(minHeight: 44)
        .buttonStyle(.plain)
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 10)
      .background(Theme.greenTint, in: RoundedRectangle(cornerRadius: 12))
      .overlay(
        RoundedRectangle(cornerRadius: 12)
          .strokeBorder(Theme.green, lineWidth: 1)
      )
    }
  }

  // MARK: - Distance readout (Front, Center, Back in one row, label under each)

  private func distanceReadout(gpsState: GPSReading) -> some View {
    let scale = Theme.distanceScale(for: dynamicType)
    let centerLabel = hole.front == nil ? "Approx." : "Center"

    return VStack(spacing: 2) {
      if let statusLine = gpsState.statusLine {
        Text(statusLine)
          .font(Theme.semiBold(14, relativeTo: .caption))
          .foregroundStyle(Theme.muted)
          .accessibilityIdentifier("locationApproximateLabel")
      }
      HStack(alignment: .lastTextBaseline, spacing: 8) {
        distanceColumn(
          label: "Front",
          spokenTarget: "Front of green",
          point: hole.front,
          gpsState: gpsState,
          fontSize: 42,
          scale: scale
        )
        distanceColumn(
          label: centerLabel,
          spokenTarget: "Center of green",
          point: hole.green,
          gpsState: gpsState,
          fontSize: 96,
          scale: scale,
          weightPriority: true
        )
        .frame(minWidth: 148)
        distanceColumn(
          label: "Back",
          spokenTarget: "Back of green",
          point: hole.back,
          gpsState: gpsState,
          fontSize: 42,
          scale: scale
        )
      }
      .frame(maxWidth: .infinity)
    }
  }

  private func distanceColumn(
    label: String,
    spokenTarget: String,
    point: Point?,
    gpsState: GPSReading,
    fontSize: CGFloat,
    scale: CGFloat,
    weightPriority: Bool = false
  ) -> some View {
    let rawMeters = point.map { gpsState.origin.distance(from: $0.location) }
    let plainNumber = rawMeters.map { store.formatDistance($0, approximate: false) }
    let spoken =
      plainNumber.map {
        "\(spokenTarget), \(gpsState.approximate ? "approximately " : "")\($0) \(store.unitSpoken)"
      } ?? "\(spokenTarget), unavailable"

    return VStack(spacing: 2) {
      HStack(alignment: .firstTextBaseline, spacing: 1) {
        if gpsState.approximate && plainNumber != nil {
          Text("~")
            .font(Theme.condensed(fontSize * 0.56, scale: scale))
            .foregroundStyle(Theme.muted)
        }
        Text(plainNumber ?? "—")
          .font(Theme.condensed(fontSize, scale: scale))
          .monospacedDigit()
          .foregroundStyle(Theme.ink)
          .lineLimit(1)
          .minimumScaleFactor(0.45)
      }
      Text(label)
        .font(Theme.regular(14, relativeTo: .caption))
        .foregroundStyle(Theme.muted)
    }
    .frame(maxWidth: .infinity)
    .layoutPriority(weightPriority ? 2 : 1)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(spoken)
    .accessibilityIdentifier("distance.\(label)")
  }

  // MARK: - Hole picker sheet

  private var holeChooserSheet: some View {
    VStack(spacing: 14) {
      SheetHandle()
      HStack {
        Text("Choose hole")
          .font(Theme.condensedScaled(34, relativeTo: .title))
          .foregroundStyle(Theme.ink)
        Spacer()
        Button("Done") {
          showingHolePicker = false
        }
        .font(Theme.semiBold(16))
        .foregroundStyle(Theme.ink)
        .frame(minWidth: 44, minHeight: 44)
        .buttonStyle(.plain)
      }
      ScrollView {
        LazyVGrid(
          columns: [GridItem(.adaptive(minimum: 84), spacing: 10)],
          spacing: 10
        ) {
          ForEach(scheduled, id: \.self) { i in
            let h = course.holes[i]
            let active = i == safeIndex
            Button {
              index = i
              showingHolePicker = false
            } label: {
              VStack(spacing: 2) {
                Text("\(h.number)")
                  .font(Theme.condensedScaled(30, relativeTo: .title2))
                Text("Par \(h.par)")
                  .font(Theme.regular(14, relativeTo: .caption))
                  .foregroundStyle(active ? Theme.paper.opacity(0.85) : Theme.muted)
              }
              .foregroundStyle(active ? Theme.paper : Theme.ink)
              .frame(maxWidth: .infinity, minHeight: 72)
              .background(
                active ? Theme.ink : Theme.paper,
                in: RoundedRectangle(cornerRadius: 10)
              )
              .overlay(
                RoundedRectangle(cornerRadius: 10)
                  .strokeBorder(Theme.ink, lineWidth: active ? 0 : 1.5)
              )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Hole \(h.number), par \(h.par)")
            .accessibilityAddTraits(active ? .isSelected : [])
          }
        }
        .padding(.vertical, 4)
      }
    }
    .padding(.horizontal, 20)
    .padding(.bottom, 20)
    .background(Theme.paper)
    .presentationDragIndicator(.hidden)
    .presentationCornerRadius(20)
    .presentationBackground(Theme.paper)
    .preferredColorScheme(.light)
  }

  // MARK: - Acoustic & GPS coordination

  private func connectAcousticCallbacks() {
    monitor.onDetection = { event, time in
      guard roundActive, monitor.mode == .roundListening, !monitor.roundPaused else { return }
      let active = UIApplication.shared.applicationState == .active
      let show =
        active && !showingScorecard && !showingRoundMenu && !showingBag && !showingHolePicker
        && pickerPurpose == nil && editingShot == nil && quickScoreHoleIndex == nil
      guard
        let pending = store.receiveDetection(
          event, at: time, hole: hole, fix: gps.fix, presentImmediately: show)
      else { return }
      monitor.postPocketNotificationIfNeeded(for: pending, isAppActive: active)
    }
    monitor.onNotificationDecision = { pendingID, shouldSave in
      if shouldSave, let pending = store.pendingShots.first(where: { $0.id == pendingID }) {
        store.confirmPendingShot(pendingID, club: pending.primaryClub, in: course)
      } else {
        store.discardPendingShot(pendingID)
      }
    }
  }

  private func syncRoundListening() {
    guard roundActive, !showingBag else { return }
    monitor.refreshPermission()
    #if !targetEnvironment(simulator)
      guard !store.bag.isEmpty else {
        monitor.stop()
        return
      }
    #endif
    guard store.autoListeningEnabled else {
      monitor.stop()
      return
    }
    if monitor.micPermission == .granted && !monitor.roundPaused && monitor.mode != .roundListening
    {
      monitor.start(mode: .roundListening, bag: store.bag, location: gps.fix)
    }
  }

  private func handleStatusBadgeTap(current: ListeningStatusBadge.State) {
    #if !targetEnvironment(simulator)
      if store.bag.isEmpty {
        showingBag = true
        return
      }
    #endif
    switch current {
    case .listening:
      monitor.pauseRoundListening()
    case .paused:
      monitor.roundPaused = false
      monitor.start(mode: .roundListening, bag: store.bag, location: gps.fix)
    case .sensorsOff:
      if monitor.micPermission == .undetermined && store.autoListeningEnabled {
        monitor.requestMicrophonePermission { allowed in
          if allowed && roundActive {
            monitor.roundPaused = false
            monitor.start(mode: .roundListening, bag: store.bag, location: gps.fix)
          } else {
            showingSensorsOffAlert = true
          }
        }
      } else {
        showingSensorsOffAlert = true
      }
    }
  }

  private func evaluateTeeBoxAdvance(fix: CLLocation?, now: Date) {
    guard let fix, ShotFix(fix, at: now, near: hole.green.location) != nil,
      safeIndex + 1 < scheduled.upperBound,
      dismissedAdvanceForHole != hole.number
    else {
      nextTeeArrivalDate = nil
      teeAdvanceHoleIndex = nil
      return
    }

    if fix.distance(from: hole.green.location) <= 32 {
      visitedCurrentGreen = true
    }
    guard visitedCurrentGreen else { return }

    let nextTee = course.holes[safeIndex + 1].tee.location
    if fix.distance(from: nextTee) <= 27.4 {  // 30 yards
      if let arrived = nextTeeArrivalDate {
        if now.timeIntervalSince(arrived) >= 20 {
          teeAdvanceHoleIndex = safeIndex + 1
        }
      } else {
        nextTeeArrivalDate = now
      }
    } else {
      nextTeeArrivalDate = nil
      teeAdvanceHoleIndex = nil
    }
  }

  private func runSimulatorDemoIfRequested() {
    #if targetEnvironment(simulator)
      guard !didRunDemoTrigger else { return }
      didRunDemoTrigger = true
      let shotLoc = CLLocation(
        latitude: (hole.tee.lat * 0.45 + hole.green.lat * 0.55),
        longitude: (hole.tee.lon * 0.45 + hole.green.lon * 0.55)
      )
      if CommandLine.arguments.contains("-demoShotHeard") {
        _ = store.receiveClassification(
          .highConfidence(club: "7 iron", score: 0.94),
          holeNumber: hole.number,
          location: shotLoc
        )
      } else if CommandLine.arguments.contains("-demoUncertainShot") {
        _ = store.receiveClassification(
          .uncertain(
            first: ClubCandidate(club: "7 iron", score: 0.81),
            second: ClubCandidate(club: "8 iron", score: 0.74)
          ),
          holeNumber: hole.number,
          location: shotLoc
        )
      } else if CommandLine.arguments.contains("-demoUnrecognised") {
        _ = store.receiveClassification(
          .unrecognised(bestScore: 0.54),
          holeNumber: hole.number,
          location: shotLoc
        )
      }
      if CommandLine.arguments.contains("-demoTeeShot") {
        store.logShot(
          course: course,
          holeNumber: hole.number,
          club: "Driver",
          location: hole.tee.location,
          timestamp: Date().addingTimeInterval(-180)
        )
      }
    #endif
  }
}

struct QuickHoleScoreSheet: View {
  let course: Course
  let holeIndex: Int
  @ObservedObject var store: RoundStore
  let onSaved: () -> Void
  @Environment(\.dismiss) private var dismiss

  @State private var strokes: Int = 4
  @State private var putts: Int = 2

  private var hole: Hole { course.holes[holeIndex] }

  var body: some View {
    VStack(spacing: 14) {
      SheetHandle()

      HStack {
        Text("Hole \(hole.number) · Par \(hole.par)")
          .font(Theme.semiBold(18))
          .foregroundStyle(Theme.ink)
        Spacer()
        Button("Cancel") { dismiss() }
          .font(Theme.semiBold(16))
          .foregroundStyle(Theme.muted)
          .frame(minWidth: 44, minHeight: 44)
          .buttonStyle(.plain)
      }

      StepperRow(
        title: "Strokes",
        detail: "Includes putts and penalties",
        valueText: "\(strokes)",
        canDecrement: strokes > 1,
        decrement: { strokes = max(1, strokes - 1) },
        increment: { strokes += 1 }
      )

      Divider().overlay(Theme.line)

      StepperRow(
        title: "Putts",
        detail: "On the green",
        valueText: "\(putts)",
        canDecrement: putts > 0,
        decrement: { putts = max(0, putts - 1) },
        increment: {
          putts += 1
          if strokes < putts { strokes = putts }
        }
      )

      PrimaryButton(title: "Save & next hole") {
        store.setScore(for: course, holeIndex: holeIndex, strokes: strokes, putts: putts)
        if store.storageError == nil { onSaved() }
      }
    }
    .padding(.horizontal, 20)
    .padding(.bottom, 24)
    .background(Theme.paper)
    .onAppear {
      let suggestion = store.defaultScoreSuggestion(for: course, holeIndex: holeIndex)
      strokes = max(1, suggestion.strokes)
      putts = suggestion.putts
    }
  }
}

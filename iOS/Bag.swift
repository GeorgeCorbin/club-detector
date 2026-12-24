import SwiftUI

struct ClubBag: View {
  @ObservedObject var store: RoundStore
  @ObservedObject var monitor: AcousticMonitor
  @Environment(\.dismiss) private var dismiss
  @Environment(\.scenePhase) private var scenePhase

  @State private var registeringClub: String? = nil
  @State private var showingRegistrationFlow = false
  @State private var showingDiagnostics = false
  @State private var clubPendingRemoval: String? = nil

  private var isTesting: Bool {
    monitor.mode == .clubTest
  }

  var body: some View {
    VStack(spacing: 0) {
      // Header
      HStack(alignment: .firstTextBaseline) {
        Text("Clubs and sensors")
          .font(Theme.condensedScaled(44, relativeTo: .largeTitle))
          .foregroundStyle(Theme.ink)
          .lineLimit(1)
          .minimumScaleFactor(0.75)
        Spacer()
        Button("Done") {
          monitor.stop()
          dismiss()
        }
        .font(Theme.semiBold(17))
        .foregroundStyle(Theme.ink)
        .frame(minWidth: 44, minHeight: 44)
        .buttonStyle(.plain)
      }
      .padding(.horizontal, 20)
      .padding(.top, 14)
      .padding(.bottom, 10)

      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          if store.bag.isEmpty {
            Text(
              "No club sensors registered yet. Every shot can be logged by hand, or you can add a sensor below so heard clubs prompt you during play."
            )
            .font(Theme.regular(16))
            .foregroundStyle(Theme.muted)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.greenTint, in: RoundedRectangle(cornerRadius: 12))
          }

          // Live test panel (2 pt dashed green border, radius 12, padding 16; long-press opens Diagnostics)
          testPanel
            .onLongPressGesture(minimumDuration: 0.6) {
              monitor.stop()
              showingDiagnostics = true
            }

          // Bag list
          VStack(alignment: .leading, spacing: 0) {
            Text("In your bag")
              .font(Theme.semiBold(18))
              .foregroundStyle(Theme.ink)
              .padding(.bottom, 6)

            ForEach(ClubCatalog.all, id: \.self) { club in
              clubRow(club)
            }
          }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
      }

      VStack(spacing: 8) {
        Divider().overlay(Theme.line)
        PrimaryButton(title: "Add a club sensor") {
          monitor.stop()
          registeringClub = nil
          showingRegistrationFlow = true
        }
        .accessibilityIdentifier("addClubSensorButton")
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 16)
      }
      .background(Theme.paper)
    }
    .background(Theme.paper.ignoresSafeArea())
    .preferredColorScheme(.light)
    .onChange(of: scenePhase) { _, phase in
      if phase == .background && isTesting {
        monitor.stop()
      }
    }
    .onDisappear {
      if isTesting {
        monitor.stop()
      }
    }
    .sheet(isPresented: $showingRegistrationFlow) {
      RegisterSensorView(
        initialClub: registeringClub,
        store: store,
        monitor: monitor
      )
    }
    .sheet(isPresented: $showingDiagnostics) {
      SensorDiagnosticsView(store: store, monitor: monitor)
    }
    .confirmationDialog(
      "Remove sensor?",
      isPresented: Binding(
        get: { clubPendingRemoval != nil },
        set: { if !$0 { clubPendingRemoval = nil } }
      ),
      titleVisibility: .visible
    ) {
      Button("Remove sensor", role: .destructive) {
        if let club = clubPendingRemoval {
          store.removeSensor(for: club)
        }
        clubPendingRemoval = nil
      }
    } message: {
      if let club = clubPendingRemoval {
        Text("\(club) will switch back to being logged by hand.")
      }
    }
  }

  private var testPanel: some View {
    DashedPanel(tint: isTesting ? Theme.greenTint.opacity(0.55) : .clear, border: Theme.green) {
      VStack(alignment: .leading, spacing: 12) {
        HStack(spacing: 10) {
          Text("Test panel")
            .font(Theme.semiBold(18))
            .foregroundStyle(Theme.ink)
          SignalMeter(level: isTesting ? monitor.signalLevel : 0)
          Spacer()
          Button(isTesting ? "Stop" : "Test") {
            if isTesting {
              monitor.stop()
            } else {
              monitor.lastTestClassification = nil
              monitor.start(mode: .clubTest, bag: store.bag, location: nil)
            }
          }
          .font(Theme.semiBold(15, relativeTo: .subheadline))
          .foregroundStyle(isTesting ? Theme.paper : Theme.green)
          .padding(.horizontal, 14)
          .frame(minHeight: 44)
          .background(
            isTesting ? Theme.green : Theme.greenTint,
            in: RoundedRectangle(cornerRadius: 10)
          )
          .overlay(
            RoundedRectangle(cornerRadius: 10)
              .strokeBorder(Theme.green, lineWidth: isTesting ? 0 : 1.5)
          )
          .buttonStyle(.plain)
          .accessibilityIdentifier("toggleTestPanelButton")
        }

        if isTesting {
          Text(
            monitor.readyClub.map { "Ready • " + $0 + " • Tap now" }
              ?? "Waiting for a registered sensor"
          )
          .font(Theme.semiBold(16)).foregroundStyle(Theme.green)
          .accessibilityIdentifier("sensorReady")
        }
        if let hit = monitor.testHits.first {
          DisclosureGroup("Last test • " + hit.club + " • " + hit.evidence.rawValue) {
            ForEach(monitor.testHits) { event in
              Text(
                event.time.formatted(date: .abbreviated, time: .standard) + " • " + event.club
                  + " • " + event.evidence.rawValue
              )
              .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button("Clear test history", role: .destructive) { monitor.testHits = [] }
              .frame(minHeight: 44)
          }.font(Theme.regular(14)).tint(Theme.green)
        }
        if monitor.readyClub == nil, let classification = monitor.lastTestClassification,
          monitor.statusNote == nil
        {
          switch classification {
          case .highConfidence(let club, _):
            Text(club)
              .font(Theme.condensedScaled(64, relativeTo: .largeTitle))
              .foregroundStyle(Theme.ink)
              .lineLimit(1)
              .minimumScaleFactor(0.6)
          case .uncertain(let first, let second):
            Text("\(first.club) or \(second.club)")
              .font(Theme.condensedScaled(38, relativeTo: .title))
              .foregroundStyle(Theme.ink)
          case .unrecognised:
            Text("Sensor not recognised")
              .font(Theme.semiBold(18))
              .foregroundStyle(Theme.flag)
          }
        } else if let note = monitor.statusNote, !note.isEmpty {
          Text(note)
            .font(Theme.regular(14, relativeTo: .subheadline))
            .foregroundStyle(Theme.muted)
        } else {
          Text(
            isTesting && monitor.readyClub == nil
              ? "Hold one tag in bright light near the bottom microphone. Wait for Ready before tapping."
              : (isTesting
                ? "Test hits stay out of your scorecard."
                : "Tap Test to check registered sensors before play. No strokes are added.")
          )
          .font(Theme.regular(14, relativeTo: .subheadline))
          .foregroundStyle(Theme.muted)
        }
      }
    }

  }

  private func clubRow(_ club: String) -> some View {
    let hasSensor = store.bag[club] != nil
    return VStack(spacing: 0) {
      HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 2) {
          Text(club)
            .font(Theme.semiBold(17))
            .foregroundStyle(Theme.ink)
          Text(hasSensor ? "Sensor registered" : "Logged by hand")
            .font(Theme.regular(14, relativeTo: .subheadline))
            .foregroundStyle(hasSensor ? Theme.green : Theme.muted)
        }
        Spacer()
        if hasSensor {
          Menu {
            Button("Re-register sensor") {
              monitor.stop()
              registeringClub = club
              showingRegistrationFlow = true
            }
            Button("Remove sensor", role: .destructive) {
              clubPendingRemoval = club
            }
          } label: {
            HStack(spacing: 5) {
              Circle()
                .fill(Theme.green)
                .frame(width: 8, height: 8)
              Text("Sensor")
                .font(Theme.semiBold(14, relativeTo: .subheadline))
                .foregroundStyle(Theme.green)
              Image(systemName: "ellipsis")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 44)
          }
        } else {
          Button("Add sensor") {
            monitor.stop()
            registeringClub = club
            showingRegistrationFlow = true
          }
          .font(Theme.semiBold(14, relativeTo: .subheadline))
          .foregroundStyle(Theme.ink)
          .padding(.horizontal, 12)
          .frame(minHeight: 44)
          .background(
            RoundedRectangle(cornerRadius: 8)
              .strokeBorder(Theme.line, lineWidth: 1.5)
          )
          .buttonStyle(.plain)
        }
      }
      .padding(.vertical, 8)
      .frame(minHeight: 54)

      Rectangle()
        .fill(Theme.line)
        .frame(height: 1)
    }
  }
}

// MARK: - Screen 6: Register sensor (4-step guided flow)

struct RegisterSensorView: View {
  enum Step: Equatable {
    case chooseClub
    case capture
    case conflict(existingClub: String)
    case confirm(Signature)
  }

  let initialClub: String?
  @ObservedObject var store: RoundStore
  @ObservedObject var monitor: AcousticMonitor
  @Environment(\.dismiss) private var dismiss

  @State private var step: Step = .chooseClub
  @State private var selectedClub: String = "7 iron"
  @State private var capturedSamples: [Signature] = []
  @State private var coolingDown: Bool = false
  @State private var feedbackCopy: String =
    "Hold one uncovered tag in bright light near the bottom microphone. Keep it still for three readings."
  @State private var verifiedMatch: Bool = false

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        if step != .chooseClub && initialClub == nil {
          Button("Back") {
            monitor.stop()
            capturedSamples = []
            coolingDown = false
            verifiedMatch = false
            step = .chooseClub
          }
          .font(Theme.semiBold(16))
          .foregroundStyle(Theme.ink)
          .frame(minWidth: 44, minHeight: 44)
          .buttonStyle(.plain)
        }
        Spacer()
        Button("Cancel") {
          monitor.stop()
          dismiss()
        }
        .font(Theme.semiBold(16))
        .foregroundStyle(Theme.muted)
        .frame(minWidth: 44, minHeight: 44)
        .buttonStyle(.plain)
      }
      .padding(.horizontal, 20)
      .padding(.top, 10)

      switch step {
      case .chooseClub:
        chooseClubContent
      case .capture:
        captureContent
      case .conflict(let existingClub):
        conflictContent(existingClub: existingClub)
      case .confirm(let signature):
        confirmContent(signature: signature)
      }
    }
    .background(Theme.paper.ignoresSafeArea())
    .preferredColorScheme(.light)
    .onAppear {
      if let club = initialClub {
        selectedClub = club
        beginCaptureStep()
      }
    }
    .onDisappear {
      if monitor.mode == .registration {
        monitor.stop()
      }
    }
  }

  private var chooseClubContent: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Choose club")
        .font(Theme.condensedScaled(44, relativeTo: .largeTitle))
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 20)

      Text("Pick the club whose sensor you are holding. Keep other clubs covered in the bag.")
        .font(Theme.regular(16))
        .foregroundStyle(Theme.muted)
        .padding(.horizontal, 20)

      ScrollView {
        VStack(alignment: .leading, spacing: 18) {
          ForEach(ClubCatalog.groups) { group in
            VStack(alignment: .leading, spacing: 0) {
              Text(group.title)
                .font(Theme.semiBold(18))
                .foregroundStyle(Theme.ink)
                .padding(.bottom, 4)

              ForEach(group.clubs, id: \.self) { club in
                let registered = store.bag[club] != nil
                Button {
                  selectedClub = club
                  beginCaptureStep()
                } label: {
                  VStack(spacing: 0) {
                    HStack {
                      Text(club)
                        .font(Theme.semiBold(17))
                        .foregroundStyle(Theme.ink)
                      Spacer()
                      Text(registered ? "Replace sensor" : "Unregistered")
                        .font(Theme.regular(14, relativeTo: .subheadline))
                        .foregroundStyle(registered ? Theme.green : Theme.muted)
                      Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                    }
                    .frame(minHeight: 52)
                    .contentShape(Rectangle())

                    Rectangle().fill(Theme.line).frame(height: 1)
                  }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("register.\(club)")
              }
            }
          }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 24)
      }
    }
  }

  private var captureContent: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text(selectedClub)
        .font(Theme.condensedScaled(44, relativeTo: .largeTitle))
        .foregroundStyle(Theme.ink)

      DashedPanel(tint: Theme.greenTint.opacity(0.55), border: Theme.green) {
        VStack(spacing: 16) {
          HStack {
            Text("Capture 3 readings")
              .font(Theme.semiBold(18))
              .foregroundStyle(Theme.ink)
            Spacer()
            SignalMeter(level: coolingDown ? 0 : monitor.signalLevel)
          }

          // 3-dot progress indicator
          HStack(spacing: 14) {
            ForEach(0..<3, id: \.self) { dot in
              Circle()
                .fill(dot < capturedSamples.count ? Theme.green : Theme.line)
                .frame(width: 16, height: 16)
                .overlay(
                  Circle()
                    .strokeBorder(Theme.green, lineWidth: dot == capturedSamples.count ? 2 : 0)
                )
            }
          }
          .padding(.vertical, 6)
          .accessibilityElement(children: .ignore)
          .accessibilityLabel("\(capturedSamples.count) of 3 samples captured")

          Text(coolingDown ? "Keep the sensor exposed and still." : feedbackCopy)
            .font(Theme.regular(16))
            .foregroundStyle(Theme.ink)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
        }
        .padding(.vertical, 8)
      }

      if let note = monitor.statusNote, !note.isEmpty {
        Text(note)
          .font(Theme.regular(14, relativeTo: .subheadline))
          .foregroundStyle(Theme.muted)
      }

      #if targetEnvironment(simulator)
        if CommandLine.arguments.contains("-enableDemoTap") {
          SecondaryButton(title: "Simulate sensor tap", disabled: coolingDown) {
            let seed = abs(selectedClub.hashValue % 17) + 1
            handleCapturedSignature(
              Signature.synthetic(seed: seed, rest: 17860 + Double(seed * 3)),
              bypassCooldownForTest: true
            )
          }
          .accessibilityIdentifier("simulateSensorTapButton")
        }
      #endif

      Spacer()
    }
    .padding(.horizontal, 20)
    .padding(.top, 8)
  }

  private func conflictContent(existingClub: String) -> some View {
    VStack(alignment: .leading, spacing: 16) {
      Text(selectedClub)
        .font(Theme.condensedScaled(44, relativeTo: .largeTitle))
        .foregroundStyle(Theme.ink)

      DashedPanel(tint: Theme.flagTint, border: Theme.flag) {
        VStack(alignment: .leading, spacing: 10) {
          Text("Sensor conflict")
            .font(Theme.semiBold(18))
            .foregroundStyle(Theme.flag)
          Text(
            "Sounds too similar to your \(existingClub). Try capturing again in a quieter spot with other clubs covered."
          )
          .font(Theme.regular(16))
          .foregroundStyle(Theme.ink)
        }
      }

      Spacer()

      PrimaryButton(title: "Try again") {
        beginCaptureStep()
      }
      .padding(.bottom, 20)
    }
    .padding(.horizontal, 20)
    .padding(.top, 8)
  }

  private func confirmContent(signature: Signature) -> some View {
    VStack(alignment: .leading, spacing: 16) {
      Text(selectedClub)
        .font(Theme.condensedScaled(44, relativeTo: .largeTitle))
        .foregroundStyle(Theme.ink)

      HStack(spacing: 8) {
        Image(systemName: "checkmark.circle.fill")
          .foregroundStyle(Theme.green)
        Text("Sensor ready")
          .font(Theme.semiBold(18))
          .foregroundStyle(Theme.green)
      }

      DashedPanel(tint: verifiedMatch ? Theme.greenTint : .clear, border: Theme.green) {
        VStack(alignment: .leading, spacing: 10) {
          HStack {
            Text("Live check")
              .font(Theme.semiBold(18))
              .foregroundStyle(Theme.ink)
            Spacer()
            SignalMeter(level: monitor.signalLevel)
          }
          Text(
            verifiedMatch
              ? "Recognised as \(selectedClub)."
              : "Optional: tap the club once more to confirm recognition before saving."
          )
          .font(Theme.regular(15))
          .foregroundStyle(verifiedMatch ? Theme.green : Theme.muted)
        }
      }

      Spacer()

      PrimaryButton(title: "Save sensor") {
        store.registerSensor(signature, for: selectedClub)
        Haptics.play(.shotSaved)
        monitor.stop()
        dismiss()
      }
      .accessibilityIdentifier("saveSensorButton")
      .padding(.bottom, 20)
    }
    .padding(.horizontal, 20)
    .padding(.top, 8)
  }

  private func beginCaptureStep() {
    capturedSamples = []
    coolingDown = false
    verifiedMatch = false
    feedbackCopy =
      "Hold one uncovered tag in bright light near the bottom microphone. Keep it still for three readings."
    step = .capture
    monitor.onSignatureCaptured = { sig in
      handleCapturedSignature(sig)
    }
    monitor.start(mode: .registration, bag: store.bag, location: nil)
  }

  private func handleCapturedSignature(
    _ signature: Signature,
    bypassCooldownForTest: Bool = false
  ) {
    if case .confirm(let target) = step {
      if signature.similarity(target) >= Signature.recognitionFloor {
        verifiedMatch = true
        Haptics.play(.sampleAccepted)
      }
      return
    }
    guard step == .capture, !coolingDown else { return }

    capturedSamples.append(signature)
    Haptics.play(.sampleAccepted)

    if capturedSamples.count < 3 {
      guard !bypassCooldownForTest else { return }
      coolingDown = true
      Task { @MainActor in
        try? await Task.sleep(nanoseconds: 2_000_000_000)
        coolingDown = false
      }
      return
    }

    switch Signature.evaluateRegistration(
      samples: capturedSamples,
      club: selectedClub,
      existingBag: store.bag
    ) {
    case .outlier(let idx):
      if capturedSamples.indices.contains(idx) {
        capturedSamples.remove(at: idx)
      }
      feedbackCopy = "That reading was noisy — try once more."
      Haptics.play(.conflictWarning)

    case .conflict(let existingClub, _):
      monitor.stop()
      Haptics.play(.conflictWarning)
      step = .conflict(existingClub: existingClub)

    case .accepted(let consensus):
      step = .confirm(consensus)
    }
  }
}

// MARK: - Screen 9: Sensor diagnostics (Developer only)

struct SensorDiagnosticsView: View {
  @ObservedObject var store: RoundStore
  @ObservedObject var monitor: AcousticMonitor
  @Environment(\.dismiss) private var dismiss

  private var isMonitoring: Bool {
    monitor.mode == .diagnostics
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack(alignment: .firstTextBaseline, spacing: 12) {
        VStack(alignment: .leading, spacing: 2) {
          Text("Sensor diagnostics")
            .font(Theme.condensedScaled(40, relativeTo: .largeTitle))
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
          Text("Developer telemetry · Hidden during play")
            .font(Theme.regular(14, relativeTo: .subheadline))
            .foregroundStyle(Theme.muted)
        }
        Spacer(minLength: 12)
        Button("Done") {
          if isMonitoring { monitor.stop() }
          dismiss()
        }
        .font(Theme.semiBold(17))
        .foregroundStyle(Theme.ink)
        .frame(minWidth: 44, minHeight: 44)
        .buttonStyle(.plain)
      }
      .padding(.horizontal, 20)
      .padding(.top, 14)
      .padding(.bottom, 10)

      ScrollView {
        VStack(alignment: .leading, spacing: 18) {
          DashedPanel(
            tint: isMonitoring ? Theme.greenTint.opacity(0.5) : .clear, border: Theme.green
          ) {
            VStack(alignment: .leading, spacing: 12) {
              HStack {
                Text("Ultrasonic stream")
                  .font(Theme.semiBold(18))
                  .foregroundStyle(Theme.ink)
                SignalMeter(level: isMonitoring ? monitor.signalLevel : 0)
                Spacer()
                Button(isMonitoring ? "Stop" : "Monitor") {
                  if isMonitoring {
                    monitor.stop()
                  } else {
                    monitor.start(mode: .diagnostics, bag: store.bag, location: nil)
                  }
                }
                .font(Theme.semiBold(15, relativeTo: .subheadline))
                .foregroundStyle(isMonitoring ? Theme.paper : Theme.ink)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(
                  isMonitoring ? Theme.ink : Theme.paper,
                  in: RoundedRectangle(cornerRadius: 10)
                )
                .overlay(
                  RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(Theme.ink, lineWidth: isMonitoring ? 0 : 1.5)
                )
                .buttonStyle(.plain)
              }

              HStack(spacing: 16) {
                telemetryMetric(
                  label: "Peak frequency",
                  value: monitor.peakFrequencyHz > 0 ? "\(monitor.peakFrequencyHz) Hz" : "—"
                )
                telemetryMetric(
                  label: "Cycle period",
                  value: monitor.cyclePeriodMs > 0
                    ? String(format: "%.1f ms", monitor.cyclePeriodMs) : "—"
                )
                telemetryMetric(
                  label: "Burst window",
                  value: String(format: "%.1f s", monitor.burstDurationSec)
                )
              }
            }
          }

          // Top 3 candidate clubs
          VStack(alignment: .leading, spacing: 0) {
            Text("Top 3 candidate correlations")
              .font(Theme.semiBold(18))
              .foregroundStyle(Theme.ink)
              .padding(.bottom, 6)

            if monitor.topCandidates.isEmpty {
              Text(
                store.bag.isEmpty
                  ? "Register at least one sensor to view live candidate correlations."
                  : "No repeating 17–19 kHz frame captured in this session yet."
              )
              .font(Theme.regular(15))
              .foregroundStyle(Theme.muted)
              .padding(.vertical, 10)
            } else {
              ForEach(monitor.topCandidates) { candidate in
                HStack {
                  Text(candidate.club)
                    .font(Theme.semiBold(17))
                    .foregroundStyle(Theme.ink)
                  Spacer()
                  Text(String(format: "%.2f", candidate.score))
                    .font(Theme.condensedScaled(30, relativeTo: .title2))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                }
                .frame(minHeight: 52)
                Rectangle().fill(Theme.line).frame(height: 1)
              }
            }
          }

          // Raw clip logging toggle
          VStack(alignment: .leading, spacing: 10) {
            Text("Field capture")
              .font(Theme.semiBold(18))
              .foregroundStyle(Theme.ink)

            Toggle(isOn: $monitor.logRawClips) {
              VStack(alignment: .leading, spacing: 2) {
                Text("Log raw clip")
                  .font(Theme.semiBold(17))
                  .foregroundStyle(Theme.ink)
                Text(
                  "Saves timestamped ultrasonic peak traces and GPS coordinates for offline review (\(monitor.savedClipCount) saved)."
                )
                .font(Theme.regular(14, relativeTo: .subheadline))
                .foregroundStyle(Theme.muted)
              }
            }
            .tint(Theme.green)

            if monitor.savedClipCount > 0 {
              SecondaryButton(title: "Clear saved clips", roleColor: Theme.flag) {
                monitor.clearSavedClips()
              }
            }
          }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 24)
      }
    }
    .background(Theme.paper.ignoresSafeArea())
    .preferredColorScheme(.light)
    .onAppear {
      monitor.refreshSavedClipCount()
    }
    .onDisappear {
      if isMonitoring {
        monitor.stop()
      }
    }
  }

  private func telemetryMetric(label: String, value: String) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(value)
        .font(Theme.condensedScaled(26, relativeTo: .title3))
        .monospacedDigit()
        .foregroundStyle(Theme.ink)
      Text(label)
        .font(Theme.regular(13, relativeTo: .caption))
        .foregroundStyle(Theme.muted)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

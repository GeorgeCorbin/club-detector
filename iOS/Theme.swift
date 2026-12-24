import CoreText
import SwiftUI
import UIKit

enum Theme {
  static let paper = Color(0xFBFCF8)
  static let ink = Color(0x10261C)
  static let muted = Color(0x4A5C52)
  static let line = Color(0xD5DED6)
  static let green = Color(0x1F5C3A)
  static let flag = Color(0xB03A0B)
  static let position = Color(0x1D5FBF)
  static let greenTint = Color(0xEBF3EE)
  static let flagTint = Color(0xFBF1EC)

  static let mapRough = Color(0xE4EEDC)
  static let mapWoods = Color(0xD2E3C8)
  static let mapFairway = Color(0xB9D9A8)
  static let mapGreen = Color(0x6FB07F)
  static let mapTee = Color(0x8CC493)
  static let mapSand = Color(0xE8D9A8)
  static let mapWater = Color(0x9CC7E0)

  private static let fontsRegistered: Bool = {
    for file in ["Barlow-Regular", "Barlow-SemiBold", "BarlowCondensed-Bold"] {
      if let url = Bundle.main.url(forResource: file, withExtension: "ttf") {
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
      }
    }
    return true
  }()

  static func ensureFonts() {
    _ = fontsRegistered
  }

  static func condensed(_ size: CGFloat, scale: CGFloat = 1.0) -> Font {
    ensureFonts()
    return .custom("BarlowCondensed-Bold", fixedSize: size * scale)
  }

  static func condensedScaled(_ size: CGFloat, relativeTo style: Font.TextStyle = .title) -> Font {
    ensureFonts()
    return .custom("BarlowCondensed-Bold", size: size, relativeTo: style)
  }

  static func semiBold(_ size: CGFloat, relativeTo style: Font.TextStyle = .body) -> Font {
    ensureFonts()
    return .custom("Barlow-SemiBold", size: size, relativeTo: style)
  }

  static func regular(_ size: CGFloat, relativeTo style: Font.TextStyle = .body) -> Font {
    ensureFonts()
    return .custom("Barlow-Regular", size: size, relativeTo: style)
  }

  static func distanceScale(for dynamicType: DynamicTypeSize) -> CGFloat {
    switch dynamicType {
    case .xSmall, .small: return 0.94
    case .medium, .large: return 1.0
    case .xLarge: return 1.04
    case .xxLarge: return 1.08
    case .xxxLarge: return 1.11
    default: return 1.14
    }
  }
}

extension Color {
  init(_ rgb: Int) {
    self.init(
      red: Double((rgb >> 16) & 0xFF) / 255,
      green: Double((rgb >> 8) & 0xFF) / 255,
      blue: Double(rgb & 0xFF) / 255
    )
  }
}

enum HapticEvent {
  case shotHeardHigh
  case shotHeardUncertain
  case shotSaved
  case sampleAccepted
  case conflictWarning
}

enum Haptics {
  static func play(_ event: HapticEvent) {
    let enabled =
      UserDefaults.standard.object(forKey: "vibrationAlerts") as? Bool ?? true
    guard enabled else { return }
    switch event {
    case .shotHeardHigh:
      UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    case .shotHeardUncertain:
      let generator = UIImpactFeedbackGenerator(style: .light)
      generator.impactOccurred()
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
        generator.impactOccurred()
      }
    case .shotSaved:
      UINotificationFeedbackGenerator().notificationOccurred(.success)
    case .sampleAccepted:
      UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
    case .conflictWarning:
      UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
  }
}

struct PrimaryButton: View {
  let title: String
  var disabled: Bool = false
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Text(title)
        .font(Theme.semiBold(17))
        .foregroundStyle(Theme.paper)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, minHeight: 52)
        .background(
          Theme.ink.opacity(disabled ? 0.38 : 1),
          in: RoundedRectangle(cornerRadius: 10)
        )
        .contentShape(RoundedRectangle(cornerRadius: 10))
    }
    .buttonStyle(.plain)
    .disabled(disabled)
  }
}

struct SecondaryButton: View {
  let title: String
  var roleColor: Color = Theme.ink
  var disabled: Bool = false
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Text(title)
        .font(Theme.semiBold(17))
        .foregroundStyle(roleColor.opacity(disabled ? 0.4 : 1))
        .multilineTextAlignment(.center)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, minHeight: 52)
        .background(
          RoundedRectangle(cornerRadius: 10)
            .strokeBorder(roleColor.opacity(disabled ? 0.35 : 1), lineWidth: 2)
        )
        .contentShape(RoundedRectangle(cornerRadius: 10))
    }
    .buttonStyle(.plain)
    .disabled(disabled)
  }
}

struct YardageSegmentedControl<Value: Hashable>: View {
  let label: String
  let options: [(title: String, value: Value)]
  @Binding var selection: Value

  var body: some View {
    HStack(spacing: 4) {
      ForEach(Array(options.enumerated()), id: \.offset) { _, option in
        let active = selection == option.value
        Button {
          selection = option.value
        } label: {
          Text(option.title)
            .font(Theme.semiBold(15, relativeTo: .subheadline))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .foregroundStyle(active ? Theme.paper : Theme.ink)
            .frame(maxWidth: .infinity, minHeight: 34)
            .background(
              active ? Theme.ink : .clear,
              in: RoundedRectangle(cornerRadius: 8)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(minHeight: 44)
        .accessibilityLabel("\(label), \(option.title)")
        .accessibilityAddTraits(active ? .isSelected : [])
      }
    }
    .padding(.horizontal, 3)
    .frame(minHeight: 44)
    .background(
      Theme.line,
      in: RoundedRectangle(cornerRadius: 10)
    )
  }
}

struct StepperRow: View {
  let title: String
  var detail: String? = nil
  let valueText: String
  var canDecrement: Bool = true
  let decrement: () -> Void
  let increment: () -> Void

  var body: some View {
    HStack(spacing: 14) {
      VStack(alignment: .leading, spacing: 2) {
        Text(title)
          .font(Theme.semiBold(17))
          .foregroundStyle(Theme.ink)
        if let detail {
          Text(detail)
            .font(Theme.regular(14, relativeTo: .subheadline))
            .foregroundStyle(Theme.muted)
        }
      }
      Spacer()
      HStack(spacing: 14) {
        Button(action: decrement) {
          Image(systemName: "minus")
            .font(.system(size: 16, weight: .bold))
            .foregroundStyle(Theme.ink.opacity(canDecrement ? 1 : 0.35))
            .frame(width: 44, height: 44)
            .background(
              Circle().strokeBorder(Theme.ink.opacity(canDecrement ? 1 : 0.35), lineWidth: 2)
            )
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!canDecrement)
        .accessibilityLabel("Decrease \(title.lowercased())")

        Text(valueText)
          .font(Theme.condensedScaled(30, relativeTo: .title2))
          .monospacedDigit()
          .foregroundStyle(Theme.ink)
          .frame(minWidth: 42)
          .multilineTextAlignment(.center)

        Button(action: increment) {
          Image(systemName: "plus")
            .font(.system(size: 16, weight: .bold))
            .foregroundStyle(Theme.ink)
            .frame(width: 44, height: 44)
            .background(
              Circle().strokeBorder(Theme.ink, lineWidth: 2)
            )
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Increase \(title.lowercased())")
      }
    }
    .frame(minHeight: 56)
  }
}

struct SignalMeter: View {
  let level: Int  // 0...5

  var body: some View {
    HStack(alignment: .bottom, spacing: 4) {
      ForEach(1...5, id: \.self) { bar in
        Capsule()
          .fill(bar <= level ? Theme.green : Theme.line)
          .frame(width: 5, height: CGFloat(8 + bar * 4))
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Sensor signal \(min(5, max(0, level))) of 5")
  }
}

struct SheetHandle: View {
  var body: some View {
    Capsule()
      .fill(Theme.line)
      .frame(width: 36, height: 4)
      .padding(.top, 10)
      .padding(.bottom, 6)
      .accessibilityHidden(true)
  }
}

struct DashedPanel<Content: View>: View {
  var tint: Color = .clear
  var border: Color = Theme.green
  @ViewBuilder let content: () -> Content

  var body: some View {
    content()
      .padding(16)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(tint, in: RoundedRectangle(cornerRadius: 12))
      .overlay(
        RoundedRectangle(cornerRadius: 12)
          .strokeBorder(
            border,
            style: StrokeStyle(lineWidth: 2, dash: [6, 5])
          )
      )
  }
}

struct ListeningStatusBadge: View {
  enum State: Equatable {
    case listening
    case paused
    case sensorsOff

    var title: String {
      switch self {
      case .listening: return "Listening"
      case .paused: return "Paused"
      case .sensorsOff: return "Sensors off"
      }
    }

    var color: Color {
      switch self {
      case .listening: return Theme.green
      case .paused, .sensorsOff: return Theme.muted
      }
    }

    var fill: Color {
      switch self {
      case .listening: return Theme.greenTint
      case .paused, .sensorsOff: return Theme.paper
      }
    }

    var border: Color {
      switch self {
      case .listening: return Theme.green.opacity(0.35)
      case .paused, .sensorsOff: return Theme.line
      }
    }
  }

  let state: State
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 7) {
        Circle()
          .fill(state.color)
          .frame(width: 8, height: 8)
        Text(state.title)
          .font(Theme.semiBold(14, relativeTo: .subheadline))
          .foregroundStyle(state.color)
      }
      .padding(.horizontal, 12)
      .frame(minHeight: 44)
      .background(state.fill, in: Capsule())
      .overlay(Capsule().strokeBorder(state.border, lineWidth: 1))
      .contentShape(Capsule())
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("listeningStatus")
    .accessibilityLabel("Sensor status: \(state.title)")
  }
}

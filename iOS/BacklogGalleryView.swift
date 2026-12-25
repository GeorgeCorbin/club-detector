import SwiftUI

struct BacklogComponentGalleryView: View {
  enum SectionTab: String, CaseIterable {
    case preRound = "Pre-round"
    case onCourse = "On-course"
    case shotsAndScore = "Shots & score"
    case clubsAndLab = "Clubs & lab"
    case review = "Review"
    case syncAndHealth = "18Birdies"
  }

  @Environment(\.dismiss) private var dismiss
  @State private var selectedTab: SectionTab = .preRound
  @State private var bannerFeedback: String? = nil

  var body: some View {
    VStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 10) {
        HStack(alignment: .firstTextBaseline) {
          VStack(alignment: .leading, spacing: 2) {
            Text("Backlog UI")
              .font(Theme.condensedScaled(44, relativeTo: .largeTitle))
              .foregroundStyle(Theme.ink)
            Text("Interactive components for Roadmap & feature inventory work")
              .font(Theme.regular(14, relativeTo: .subheadline))
              .foregroundStyle(Theme.muted)
          }
          Spacer(minLength: 12)
          Button("Done") {
            dismiss()
          }
          .font(Theme.semiBold(17))
          .foregroundStyle(Theme.ink)
          .frame(minWidth: 44, minHeight: 44)
          .buttonStyle(.plain)
          .accessibilityIdentifier("closeBacklogGalleryButton")
        }

        LazyVGrid(
          columns: [
            GridItem(.flexible(), spacing: 6),
            GridItem(.flexible(), spacing: 6),
            GridItem(.flexible(), spacing: 6),
          ],
          spacing: 6
        ) {
          ForEach(SectionTab.allCases, id: \.self) { tab in
            let active = selectedTab == tab
            Button {
              selectedTab = tab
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
                .contentShape(RoundedRectangle(cornerRadius: 9))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("galleryTab.\(tab.rawValue)")
            .accessibilityAddTraits(active ? .isSelected : [])
          }
        }
      }
      .padding(.horizontal, 20)
      .padding(.top, 14)
      .padding(.bottom, 10)

      Divider().overlay(Theme.line)

      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          if let feedback = bannerFeedback {
            HStack(spacing: 8) {
              Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Theme.green)
              Text(feedback)
                .font(Theme.semiBold(14, relativeTo: .caption))
                .foregroundStyle(Theme.green)
              Spacer()
              Button("Clear") {
                bannerFeedback = nil
              }
              .font(Theme.regular(13, relativeTo: .caption))
              .foregroundStyle(Theme.muted)
              .buttonStyle(.plain)
            }
            .padding(12)
            .background(Theme.greenTint, in: RoundedRectangle(cornerRadius: 10))
          }

          switch selectedTab {
          case .preRound:
            ActiveRoundResumeCard(
              courseName: "Alfred “Tup” Holmes",
              currentHole: 7,
              grossStrokes: 25,
              relationToPar: 1,
              holesScored: 6,
              totalHoles: 18,
              onResume: { bannerFeedback = "Resume tapped · Opens Hole 7" },
              onFinish: { bannerFeedback = "Finish tapped · Opens Round summary" },
              onDiscard: { bannerFeedback = "Discard confirmed · Clears active session" }
            )
            CourseFacilityCard()
            PreRoundWarmupCard()

          case .onCourse:
            PlaysLikeYardageCard()
            HazardCarryStrip()
            GreenTargetCalibrationCard()

          case .shotsAndScore:
            ShotRuleAndLieCard()
            RelativeScoreQuickCard()

          case .clubsAndLab:
            ClubGappingChartCard()
            StrikeFieldLabelerCard()

          case .review:
            PlayerDashboardCard()
            DispersionAndReplayCard()

          case .syncAndHealth:
            EighteenBirdiesTransferCard.samplePreview()
            ListeningHealthCard()
          }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
      }
      .id(selectedTab)
    }
    .background(Theme.paper.ignoresSafeArea())
    .preferredColorScheme(.light)
  }
}

struct EighteenBirdiesTransferSheet: View {
  let course: Course
  @ObservedObject var store: RoundStore
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    VStack(spacing: 0) {
      HStack(alignment: .firstTextBaseline) {
        Text("18Birdies transfer")
          .font(Theme.condensedScaled(40, relativeTo: .largeTitle))
          .foregroundStyle(Theme.ink)
          .lineLimit(1)
          .minimumScaleFactor(0.75)
        Spacer(minLength: 12)
        Button("Done") {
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

      Divider().overlay(Theme.line)

      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          EighteenBirdiesTransferCard(
            courseName: course.name,
            teeSet: store.teeSet,
            roundLength: store.roundLength,
            pars: course.holes.map(\.par),
            scores: store.scores(for: course)
          )

          Text(
            "Handicap posting stays separate. Unplayed holes export as — rather than zero so partial 9-hole and 18-hole rounds never corrupt scoring averages."
          )
          .font(Theme.regular(14, relativeTo: .caption))
          .foregroundStyle(Theme.muted)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
      }
    }
    .background(Theme.paper.ignoresSafeArea())
    .preferredColorScheme(.light)
  }
}

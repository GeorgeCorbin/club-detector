import AVFoundation
import CoreLocation
import SwiftUI
import UIKit

private func searchKey(_ s: String) -> String {
  s.folding(
    options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive],
    locale: .current
  ).filter { $0.isLetter || $0.isNumber }
}

struct Entry: Identifiable, Equatable {
  let id: String
  let name: String
  let lat: Double
  let lon: Double
  let holes: Int
  let start: Int
  let bytes: Int
  let search: String
  let local: Course?

  var detailed: Bool { local != nil }
  var coordinateLocation: CLLocation { CLLocation(latitude: lat, longitude: lon) }

  static func == (lhs: Entry, rhs: Entry) -> Bool {
    lhs.id == rhs.id
  }

  func read() -> Course? {
    if let local { return local }
    guard bytes > 0,
      let url = Bundle.main.url(forResource: "Courses", withExtension: "pack"),
      let handle = try? FileHandle(forReadingFrom: url)
    else { return nil }
    defer { try? handle.close() }
    do {
      try handle.seek(toOffset: UInt64(start))
      let data = try handle.read(upToCount: bytes) ?? Data()
      let course = try JSONDecoder().decode(Course.self, from: data)
      return course.holes.count == holes && course.id == id ? course : nil
    } catch {
      return nil
    }
  }

  static func directory() -> [Entry] {
    guard let url = Bundle.main.url(forResource: "Courses", withExtension: "tsv"),
      let text = try? String(contentsOf: url, encoding: .utf8)
    else { return [] }
    return text.split(separator: "\n").compactMap { line -> Entry? in
      let cols = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
      guard cols.count >= 7,
        let lat = Double(cols[2]),
        let lon = Double(cols[3]),
        let holeCount = Int(cols[4]),
        let start = Int(cols[5]),
        let bytes = Int(cols[6])
      else { return nil }
      let atlanta = (33.5...34.2).contains(lat) && (-84.8 ... -84.0).contains(lon)
      return Entry(
        id: cols[0],
        name: cols[1],
        lat: lat,
        lon: lon,
        holes: holeCount,
        start: start,
        bytes: bytes,
        search: searchKey(cols[1] + " " + cols.dropFirst(7).joined(separator: " "))
          + (atlanta ? "atlanta" : ""),
        local: nil
      )
    }.sorted { ($0.holes == 0 ? 1 : 0, $0.name) < ($1.holes == 0 ? 1 : 0, $1.name) }
  }
}

struct Home: View {
  static let featured: [Entry] = {
    let courses = try! JSONDecoder().decode(
      [Course].self,
      from: Data(contentsOf: Bundle.main.url(forResource: "Atlanta", withExtension: "json")!)
    )
    return courses.map { course in
      Entry(
        id: course.id,
        name: course.name,
        lat: course.holes[0].tee.lat,
        lon: course.holes[0].tee.lon,
        holes: course.holes.count,
        start: 0,
        bytes: 0,
        search: searchKey(course.name + " Golf Course Atlanta"),
        local: course
      )
    }
  }()

  @ObservedObject var store: RoundStore
  @ObservedObject var monitor: AcousticMonitor
  @StateObject private var library = HistoryLibrary()
  @State private var deletionIssue: String?
  @State private var showGame = false
  @State private var playingClubs = [StrategyClub]()
  @StateObject private var gps = GPS()

  @State private var directory: [Entry] = []
  @State private var query = ""
  private enum CourseList: String, CaseIterable {
    case featured = "Featured"
    case saved = "Saved"
    case recent = "Recent"
    case nearby = "Nearby"
    case nine = "9 holes"
    case maps = "Maps"
    case all = "All"
  }
  @State private var list: CourseList = .featured
  @State private var startingHole: Int?
  @State private var showWarmup = false
  @State private var nearby: [Entry] = []
  @AppStorage("practiceSkill") private var practiceSkill = ""
  private var browsingAll: Bool { list != .featured }
  private var nearbyKey: String {
    guard list == .nearby, let fix = gps.fix else { return "" }
    let c = fix.coordinate
    return "\(Int(c.latitude * 1000))-\(Int(c.longitude * 1000))-\(directory.count)"
  }
  private var suggestedSkill: Skill? {
    Skill(rawValue: practiceSkill) ?? PlayerReport(library.history.rounds, limit: 10).focus?.skill
  }
  @State private var selectedEntry: Entry = Home.featured[0]
  @State private var selectedCourseCache: Course? = Home.featured[0].local
  @State private var activeCourse: Course? = nil
  @State private var showingBag = false
  @State private var showingBacklogGallery = false
  @State private var showingProblem = false
  @State private var limit = 35
  @AppStorage("recentCourse") private var recentID = ""
  @FocusState private var searchFocused: Bool

  private var sortedFeatured: [Entry] {
    var list = Self.featured
    if let fix = gps.fix {
      list.sort {
        fix.distance(from: $0.coordinateLocation) < fix.distance(from: $1.coordinateLocation)
      }
    }
    if let recentIndex = list.firstIndex(where: { $0.id == recentID }), recentIndex > 0 {
      let item = list.remove(at: recentIndex)
      list.insert(item, at: 0)
    }
    return list
  }

  private var searchMatches: [Entry] {
    let terms =
      query
      .split(whereSeparator: \.isWhitespace)
      .map { searchKey(String($0)) }
      .filter { !$0.isEmpty }
    let combined: [Entry]
    switch list {
    case .featured, .all: combined = allCourses
    case .saved: combined = allCourses.filter { store.savedCourses.contains($0.id) }
    case .recent:
      var seen = Set<String>()
      let ids = ([recentID] + store.rounds.sorted { $0.startedAt > $1.startedAt }.map(\.courseID))
        .filter { !$0.isEmpty && seen.insert($0).inserted }
      let items = allCourses.filter { seen.contains($0.id) }
      combined = ids.compactMap { id in items.first(where: { $0.id == id }) }
    case .nine: combined = allCourses.filter { $0.holes == 9 }
    case .maps: combined = Self.featured
    case .nearby: combined = nearby
    }
    var seenEmptyNames = Set<String>()
    return Array(
      combined.lazy
        .filter { entry in
          guard terms.allSatisfy({ entry.search.contains($0) }) else { return false }
          if entry.holes == 0 {
            return seenEmptyNames.insert(entry.name.lowercased()).inserted
          }
          return true
        }
        .prefix(limit + 1)
    )
  }

  private var allCourses: [Entry] {
    let featuredIDs = Set(Self.featured.map(\.id))
    return Self.featured + directory.filter { !featuredIDs.contains($0.id) }
  }

  private var emptyListText: String {
    if !query.isEmpty { return "No matches in this list. Try All." }
    switch list {
    case .recent: return "Courses appear here after you start a round."
    case .saved: return "Tap a heart to save a course on this phone."
    case .nearby:
      return gps.fix == nil
        ? "Nearby needs a location. Allow access below or search by name."
        : "No playable courses within 100 km."
    default: return "No courses available."
    }
  }

  private var locationAuthorized: Bool {
    [.authorizedWhenInUse, .authorizedAlways].contains(gps.authorizationStatus)
  }

  private var micAuthorized: Bool {
    monitor.micPermission == .granted
  }

  private var startButtonTitle: String {
    if !query.isEmpty || browsingAll { return "Choose a course" }
    if store.openRound(for: selectedEntry.id) != nil { return "Resume round" }
    if let startingHole { return "Start on Hole \(startingHole)" }
    return "Start round"
  }

  private var teeSummaryText: String {
    guard let course = selectedCourseCache else {
      return "\(store.teeSet.rawValue) tees"
    }
    let layout = Layout.all[course.id]
    let indices = store.roundLength.activeIndices(for: course.holes.count)
    let total = indices.reduce(0.0) {
      $0 + store.holeLengthMeters(course.holes[$1], layout: layout, tee: store.teeSet)
    }
    return "\(store.teeSet.rawValue) · \(store.formatDistanceWithUnit(total))"
  }

  var body: some View {
    if let course = activeCourse {
      Round(
        course: course,
        store: store,
        monitor: monitor,
        clubs: playingClubs,
        exit: {
          activeCourse = nil
          query = ""
          list = .featured
          startingHole = nil
        }
      )
      .id(course.id)
    } else {
      VStack(spacing: 0) {
        VStack(alignment: .leading, spacing: 14) {
          // Header
          HStack(alignment: .center) {
            Text("Start round")
              .font(Theme.condensedScaled(40, relativeTo: .largeTitle)).minimumScaleFactor(0.65)
              .lineLimit(1)
              .foregroundStyle(Theme.ink)
            Spacer(minLength: 2)
            Button {
              showGame = true
            } label: {
              Label("My game", systemImage: "chart.bar.fill")
                .font(Theme.semiBold(15)).fixedSize()
                .padding(.horizontal, 10).frame(minHeight: 44)
                .foregroundStyle(Theme.paper).background(Theme.green, in: Capsule())
            }.buttonStyle(.plain).accessibilityIdentifier("myGame")
            Button {
              showingBag = true
            } label: {
              HStack(spacing: 6) {
                Text("Clubs")
                  .font(Theme.semiBold(15, relativeTo: .subheadline))
                if !store.bag.isEmpty {
                  Text("\(store.bag.count)")
                    .font(Theme.condensed(15))
                    .foregroundStyle(Theme.paper)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Theme.green, in: Capsule())
                }
              }
              .foregroundStyle(Theme.ink)
              .padding(.horizontal, 14)
              .frame(minHeight: 44)
              .background(
                RoundedRectangle(cornerRadius: 10)
                  .strokeBorder(Theme.ink, lineWidth: 2)
              )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Clubs and sensors")
          }

          // Search bar
          HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
              .foregroundStyle(Theme.muted)
            TextField("Search courses", text: $query)
              .font(Theme.regular(16))
              .foregroundStyle(Theme.ink)
              .focused($searchFocused)
              .autocorrectionDisabled()
              .submitLabel(.search)
              .onSubmit { searchFocused = false }
            if !query.isEmpty {
              Button {
                query = ""
              } label: {
                Image(systemName: "xmark.circle.fill")
                  .foregroundStyle(Theme.muted)
                  .frame(width: 44, height: 44)
              }
              .buttonStyle(.plain)
              .accessibilityLabel("Clear search")
            }
          }
          .padding(.leading, 14)
          .padding(.trailing, query.isEmpty ? 14 : 4)
          .frame(minHeight: 48)
          .background(Theme.paper, in: RoundedRectangle(cornerRadius: 10))
          .overlay(
            RoundedRectangle(cornerRadius: 10)
              .strokeBorder(Theme.line, lineWidth: 1.5)
          )
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 10)

        ScrollView {
          VStack(alignment: .leading, spacing: 18) {
            if let error = deletionIssue ?? store.storageError ?? library.issue {
              Text(error).font(Theme.regular(15)).foregroundStyle(Theme.flag)
            }
            if query.isEmpty && !browsingAll {
              ForEach(store.rounds.filter { $0.finishedAt == nil }) { saved in
                ActiveRoundResumeCard(
                  courseName: saved.courseName,
                  currentHole: saved.holeNumbers[saved.currentIndex], grossStrokes: saved.strokes,
                  relationToPar: saved.relative, holesScored: saved.playedCount,
                  totalHoles: saved.scheduledIndices.count,
                  onResume: {
                    if let entry = (Self.featured + directory).first(where: {
                      $0.id == saved.courseID
                    }),
                      let loaded = entry.read()
                    {
                      selectedEntry = entry
                      selectedCourseCache = loaded
                      startSelectedCourse(loaded)
                    } else {
                      showingProblem = true
                    }
                  }, pendingCount: saved.pending.count + saved.unresolved.count,
                  useStickyResume: saved.courseID == selectedEntry.id,
                  onDiscard: {
                    do { try store.deleteRound(saved) } catch {
                      deletionIssue = error.localizedDescription
                    }
                  })
              }
            }
            // Course list
            VStack(alignment: .leading, spacing: 0) {
              FilterChipStrip(
                options: CourseList.allCases.map { ($0.rawValue, $0) },
                selection: $list
              ).padding(.bottom, 6)
              if !query.isEmpty || browsingAll {
                let results = searchMatches
                if directory.isEmpty && results.isEmpty {
                  ProgressView("Loading offline courses…")
                    .font(Theme.regular(14))
                    .padding(.vertical, 16)
                } else if results.isEmpty {
                  Text(emptyListText)
                    .font(Theme.regular(16))
                    .foregroundStyle(Theme.muted)
                    .padding(.vertical, 16)
                } else {
                  ForEach(results.prefix(limit)) { entry in
                    courseRow(entry)
                  }
                  if results.count > limit {
                    Button("Show more courses") {
                      limit += 35
                    }
                    .font(Theme.semiBold(16))
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .buttonStyle(.plain)
                  }
                }
              } else {
                if let recentID = nonFeaturedRecentEntry {
                  courseRow(recentID)
                }
                ForEach(sortedFeatured) { entry in
                  courseRow(entry)
                }
                Button {
                  list = .all
                } label: {
                  HStack {
                    Text("Browse all offline courses")
                      .font(Theme.semiBold(16))
                    Spacer()
                    Image(systemName: "chevron.right")
                      .font(.system(size: 13, weight: .semibold))
                  }
                  .foregroundStyle(Theme.muted)
                  .frame(minHeight: 48)
                }
                .buttonStyle(.plain)
              }
            }

            if query.isEmpty && !browsingAll && store.openRound(for: selectedEntry.id) == nil {
              VStack(alignment: .leading, spacing: 10) {
                HStack {
                  Text("Round setup")
                    .font(Theme.semiBold(18))
                    .foregroundStyle(Theme.ink)
                  Spacer()
                  Menu {
                    ForEach(TeeSet.allCases, id: \.self) { tee in
                      Button {
                        store.teeSet = tee
                      } label: {
                        HStack {
                          Text(tee.rawValue)
                          if store.teeSet == tee {
                            Image(systemName: "checkmark")
                          }
                        }
                      }
                    }
                  } label: {
                    HStack(spacing: 6) {
                      Text(teeSummaryText)
                        .font(Theme.semiBold(15, relativeTo: .subheadline))
                        .foregroundStyle(Theme.ink)
                      Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(
                      RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(Theme.line, lineWidth: 1.5)
                    )
                  }
                  .accessibilityLabel("Tee set, \(teeSummaryText)")
                }

                if selectedEntry.holes >= 18 {
                  YardageSegmentedControl(
                    label: "Round length",
                    options: RoundLength.allCases.map { ($0.rawValue, $0) },
                    selection: $store.roundLength
                  )
                }
                if let course = selectedCourseCache {
                  let indices = store.roundLength.activeIndices(for: course.holes.count)
                  HStack {
                    Menu {
                      ForEach(indices, id: \.self) { i in
                        let n = course.holes[i].number
                        Button("Hole \(n)") { startingHole = n }
                      }
                    } label: {
                      Label(
                        "Start on \(startingHole ?? course.holes[indices.lowerBound].number)",
                        systemImage: "flag"
                      )
                      .font(Theme.semiBold(16)).frame(minHeight: 46)
                    }.accessibilityIdentifier("startingHole")
                    Spacer()
                    Button {
                      showWarmup = true
                    } label: {
                      Label("Warm up", systemImage: "figure.golf")
                        .font(Theme.semiBold(16)).frame(minHeight: 46)
                    }.accessibilityIdentifier("warmup")
                  }.tint(Theme.green)
                }
              }

            }
            // Readiness check
            readinessSection

            Button {
              showingBacklogGallery = true
            } label: {
              HStack {
                VStack(alignment: .leading, spacing: 2) {
                  Text("Backlog UI components")
                    .font(Theme.semiBold(16))
                    .foregroundStyle(Theme.ink)
                  Text("Try design previews with sample data")
                    .font(Theme.regular(13, relativeTo: .caption))
                    .foregroundStyle(Theme.muted)
                }
                Spacer()
                Image(systemName: "chevron.right")
                  .font(.system(size: 13, weight: .semibold))
                  .foregroundStyle(Theme.muted)
              }
              .padding(.vertical, 6)
              .frame(minHeight: 48)
              .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("openBacklogGalleryButton")

            Link(
              "Course data © OpenStreetMap contributors · ODbL",
              destination: URL(string: "https://www.openstreetmap.org/copyright")!
            )
            .font(Theme.regular(14, relativeTo: .footnote))
            .foregroundStyle(Theme.muted)
            .frame(minHeight: 44)
          }
          .padding(.horizontal, 20)
          .padding(.bottom, 16)
        }
        .scrollDismissesKeyboard(.interactively)

        // Sticky bottom Start round primary button
        VStack(spacing: 8) {
          Divider().overlay(Theme.line)
          PrimaryButton(
            title: startButtonTitle,
            disabled: selectedCourseCache == nil || library.busy || browsingAll || !query.isEmpty
          ) {
            startSelectedCourse()
          }
          .accessibilityIdentifier("startRoundButton")
          .padding(.horizontal, 20)
          .padding(.top, 6)
          .padding(.bottom, 14)
        }
        .background(Theme.paper)
      }
      .background(Theme.paper.ignoresSafeArea())
      .preferredColorScheme(.light)
      .onAppear {
        monitor.refreshPermission()
        gps.refreshAuthorization()
        if locationAuthorized {
          gps.toggle(true)
        }
        restoreInitialSelection()
        #if targetEnvironment(simulator)
          if CommandLine.arguments.contains("-showComponentGallery") {
            showingBacklogGallery = true
          }
        #endif
      }
      .onChange(of: list) { _, _ in limit = 35 }
      .onChange(of: store.roundLength) { _, _ in startingHole = nil }
      .task(id: nearbyKey) {
        guard !nearbyKey.isEmpty, let fix = gps.fix else {
          nearby = []
          return
        }
        let courses = allCourses
        let closest = await Task.detached(priority: .userInitiated) {
          courses.compactMap { item -> (Entry, Double)? in
            guard item.holes > 0, abs(item.lat - fix.coordinate.latitude) < 1 else { return nil }
            let distance = fix.distance(from: item.coordinateLocation)
            return distance <= 100_000 ? (item, distance) : nil
          }.sorted { $0.1 < $1.1 }.map(\.0)
        }.value
        if !Task.isCancelled { nearby = closest }
      }
      .sheet(isPresented: $showWarmup) {
        NavigationStack {
          GamePage { WarmupPlan(focus: suggestedSkill, tagCount: store.bag.count) }
            .navigationTitle("Warm up").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { showWarmup = false } }
        }.tint(Theme.green).presentationDetents([.medium, .large])
      }
      .onChange(of: query) { _, _ in
        limit = 35
      }
      .task {
        if directory.isEmpty {
          directory = await Task.detached(priority: .userInitiated) { Entry.directory() }.value
          restoreInitialSelection()
        }
      }
      .task { await library.load() }
      .sheet(isPresented: $showGame) { GameHub(store: store, library: library) }
      .alert(store.storageError ?? "Course data unavailable", isPresented: $showingProblem) {
        Button("OK", role: .cancel) {}
      }
      .sheet(isPresented: $showingBag) {
        ClubBag(store: store, monitor: monitor)
      }
      .sheet(isPresented: $showingBacklogGallery) {
        BacklogComponentGalleryView()
      }
    }
  }

  private var nonFeaturedRecentEntry: Entry? {
    if !selectedEntry.detailed { return selectedEntry }
    guard !recentID.isEmpty, !Self.featured.contains(where: { $0.id == recentID }) else {
      return nil
    }
    return directory.first { $0.id == recentID }
  }

  private func restoreInitialSelection() {
    guard !recentID.isEmpty else { return }
    if let match = (Self.featured + directory).first(where: { $0.id == recentID }),
      let loaded = match.read()
    {
      selectedEntry = match
      selectedCourseCache = loaded
    }
  }

  private func selectOrOpen(_ entry: Entry) {
    guard let loaded = entry.read() else {
      showingProblem = true
      return
    }
    searchFocused = false
    if selectedEntry.id != entry.id { startingHole = nil }
    query = ""
    list = .featured
    selectedEntry = entry
    selectedCourseCache = loaded
  }

  private func startSelectedCourse(_ chosen: Course? = nil) {
    guard !library.busy else { return }
    guard let course = chosen ?? selectedCourseCache ?? selectedEntry.read() else {
      showingProblem = true
      return
    }
    guard store.beginSession(course, startingHole: startingHole) else {
      showingProblem = true
      return
    }
    playingClubs = ClubGuide.suggestions(library.profiles, local: ClubGuide.local(store.rounds))
    gps.toggle(false)
    recentID = course.id
    activeCourse = course
  }

  private func courseRow(_ entry: Entry) -> some View {
    let isSelected = selectedEntry.id == entry.id
    let courseObj = entry.local ?? (isSelected ? selectedCourseCache : nil)
    let parTotal = courseObj?.holes.reduce(0) { $0 + $1.par }
    let distString: String? =
      gps.fix.map { fix in
        let metres = fix.distance(from: entry.coordinateLocation)
        return store.meters
          ? String(format: "%.1f km", metres / 1000) : String(format: "%.1f mi", metres / 1609.344)
      } ?? nil

    var detailParts: [String] = []
    if let distString { detailParts.append(distString) }
    if entry.detailed {
      detailParts.append("Atlanta · 18 holes · Hazard map")
    } else if entry.holes == 0 {
      detailParts.append("No hole coordinates")
    } else {
      detailParts.append("\(entry.holes) holes")
      detailParts.append("Green yardages")
    }

    return HStack(spacing: 4) {
      Button {
        selectOrOpen(entry)
      } label: {
        VStack(spacing: 0) {
          HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
              Text(entry.name)
                .font(Theme.semiBold(17))
                .foregroundStyle(entry.holes == 0 ? Theme.muted : Theme.ink)
                .multilineTextAlignment(.leading)
              Text(detailParts.joined(separator: " · "))
                .font(Theme.regular(14, relativeTo: .subheadline))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
            }
            Spacer()
            if let parTotal {
              Text("Par \(parTotal)")
                .font(Theme.condensedScaled(26, relativeTo: .title3))
                .foregroundStyle(Theme.ink)
            } else if entry.holes > 0 {
              Text("\(entry.holes)H")
                .font(Theme.condensedScaled(26, relativeTo: .title3))
                .foregroundStyle(Theme.muted)
            }
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
              .font(.system(size: 20, weight: .semibold))
              .foregroundStyle(isSelected ? Theme.green : Theme.line)
              .accessibilityHidden(true)
          }
          .padding(.vertical, 12)
          .frame(minHeight: 54)
          .contentShape(Rectangle())

          Rectangle()
            .fill(Theme.line)
            .frame(height: 1)
        }
      }
      .buttonStyle(.plain)
      .disabled(entry.holes == 0)
      .accessibilityIdentifier(entry.id)
      .accessibilityAddTraits(isSelected ? .isSelected : [])
      if entry.holes > 0 {
        CourseHeart(name: entry.name, saved: store.savedCourses.contains(entry.id)) {
          store.toggleFavorite(entry.id)
        }.accessibilityIdentifier("favorite." + entry.id)
      }
    }
  }

  @ViewBuilder
  private var readinessSection: some View {
    if locationAuthorized && micAuthorized {
      HStack(spacing: 8) {
        Circle()
          .fill(Theme.green)
          .frame(width: 8, height: 8)
        Text("Location and microphone ready")
          .font(Theme.regular(14, relativeTo: .subheadline))
          .foregroundStyle(Theme.muted)
      }
      .frame(minHeight: 32)
    } else {
      VStack(alignment: .leading, spacing: 0) {
        Text("Readiness")
          .font(Theme.semiBold(18))
          .foregroundStyle(Theme.ink)
          .padding(.bottom, 6)

        readinessRow(
          title: "Location",
          detail: locationAuthorized
            ? "Ready for green distances"
            : (gps.denied ? "Off in Settings · Uses tee yardages" : "For live green distances"),
          ready: locationAuthorized,
          actionTitle: locationAuthorized ? nil : (gps.denied ? "Settings" : "Allow")
        ) {
          if gps.denied {
            openAppSettings()
          } else {
            gps.requestPermission()
          }
        }

        Rectangle().fill(Theme.line).frame(height: 1)

        readinessRow(
          title: "Microphone",
          detail: micAuthorized
            ? "Ready for club sensors"
            : (monitor.micPermission == .denied
              ? "Sensors off · Mark shot still works"
              : "Optional · Recognises club sensors"),
          ready: micAuthorized,
          actionTitle: micAuthorized
            ? nil
            : (monitor.micPermission == .denied ? "Settings" : "Allow")
        ) {
          if monitor.micPermission == .denied {
            openAppSettings()
          } else {
            monitor.requestMicrophonePermission()
          }
        }

        Rectangle().fill(Theme.line).frame(height: 1)
      }
    }
  }

  private func readinessRow(
    title: String,
    detail: String,
    ready: Bool,
    actionTitle: String?,
    action: @escaping () -> Void
  ) -> some View {
    HStack(spacing: 12) {
      Circle()
        .fill(ready ? Theme.green : Theme.line)
        .frame(width: 8, height: 8)
      VStack(alignment: .leading, spacing: 2) {
        Text(title)
          .font(Theme.semiBold(17))
          .foregroundStyle(Theme.ink)
        Text(detail)
          .font(Theme.regular(14, relativeTo: .subheadline))
          .foregroundStyle(Theme.muted)
      }
      Spacer()
      if let actionTitle {
        Button(actionTitle, action: action)
          .font(Theme.semiBold(15, relativeTo: .subheadline))
          .foregroundStyle(Theme.ink)
          .padding(.horizontal, 14)
          .frame(minHeight: 44)
          .background(
            RoundedRectangle(cornerRadius: 8)
              .strokeBorder(Theme.ink, lineWidth: 1.5)
          )
          .buttonStyle(.plain)
          .accessibilityLabel("\(actionTitle) \(title.lowercased())")
      } else {
        Text("Ready")
          .font(Theme.semiBold(14, relativeTo: .subheadline))
          .foregroundStyle(Theme.green)
      }
    }
    .padding(.vertical, 8)
    .frame(minHeight: 52)
  }

  private func openAppSettings() {
    if let url = URL(string: UIApplication.openSettingsURLString) {
      UIApplication.shared.open(url)
    }
  }
}

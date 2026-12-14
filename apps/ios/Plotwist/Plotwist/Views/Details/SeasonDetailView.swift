//
//  SeasonDetailView.swift
//  Plotwist
//

import SwiftUI

struct SeasonDetailView: View {
  let seriesId: Int
  let seriesName: String
  let season: Season
  var allSeasons: [Season]?
  var backdropURL: URL? = nil

  @ObservedObject private var themeManager = ThemeManager.shared
  @State private var seasonDetails: SeasonDetails?
  @State private var isLoading = true
  @State private var userReview: Review?
  @State private var isLoadingUserReview = AuthService.shared.isAuthenticated
  @State private var showReviewSheet = false
  @State private var reviewsRefreshId = UUID()
  @State private var reviewSummary: ReviewSummary?
  @State private var strings = L10n.current

  @State private var watchedEpisodes: [UserEpisode] = []
  @State private var isMarkingSeason = false
  @State private var showLoginPrompt = false

  private var episodes: [Episode] {
    seasonDetails?.episodes ?? []
  }

  private var watchedCount: Int {
    episodes.filter { episode in
      watchedEpisodes.contains { $0.episodeNumber == episode.episodeNumber && $0.seasonNumber == season.seasonNumber }
    }.count
  }

  private var unwatchedAired: [Episode] {
    episodes.filter { episode in
      episode.hasAired
        && !watchedEpisodes.contains {
          $0.episodeNumber == episode.episodeNumber && $0.seasonNumber == season.seasonNumber
        }
    }
  }

  private var progressText: String {
    strings.episodesWatchedCount
      .replacingOccurrences(of: "%d", with: "\(watchedCount)")
      .replacingOccurrences(of: "%total", with: "\(episodes.count)")
  }

  private var metaLines: [String] {
    let count = "\(season.episodeCount) \(strings.episodes.lowercased())"
    let facts = [season.year, season.episodeCount > 1 ? count : nil].compactMap { $0 }
    return [seriesName, facts.joined(separator: "\u{2002}·\u{2002}")].filter { !$0.isEmpty }
  }

  var body: some View {
    DetailScaffold(
      title: season.name,
      subtitle: episodes.isEmpty ? seriesName : progressText,
      heroRatio: 0.34,
      hero: { _ in DetailHeroImage(url: backdropURL ?? season.posterURL, posterURL: season.posterURL) },
      content: { _ in content },
      trailing: { Color.clear.frame(width: 44, height: 44) },
      actions: {
        DetailActionButton(
          title: userReview.map { "\(strings.reviewed)\u{2002}·\u{2002}\(DetailFormat.rating($0.rating))" }
            ?? strings.review,
          icon: userReview == nil ? "star" : "star.fill",
          iconColor: userReview == nil ? nil : .appStarYellow,
          // Rating only leads once the season is finished.
          isProminent: userReview == nil && !isLoadingUserReview
            && !episodes.isEmpty && watchedCount == episodes.count,
          isLoading: isLoadingUserReview
        ) {
          if AuthService.shared.isAuthenticated {
            showReviewSheet = true
          } else {
            showLoginPrompt = true
          }
        }
      }
    )
    .preferredColorScheme(themeManager.current.colorScheme)
    .sheet(isPresented: $showReviewSheet) {
      ReviewSheet(
        mediaId: seriesId,
        mediaType: "tv",
        seasonNumber: season.seasonNumber,
        existingReview: userReview,
        mediaTitle: seriesName,
        mediaPosterPath: season.posterPath,
        onSaved: {
          Task {
            await loadUserReview()
          }
          reviewsRefreshId = UUID()
        },
        onDeleted: {
          userReview = nil
          reviewsRefreshId = UUID()
        }
      )
    }
    .loginPrompt(isPresented: $showLoginPrompt) {
      Task {
        await loadUserReview()
        await loadWatchedEpisodes()
      }
    }
    .onReceive(NotificationCenter.default.publisher(for: .languageChanged)) { _ in
      strings = L10n.current
    }
    .onChange(of: watchedCount) { oldValue, newValue in
      // Only when the last episode is checked, not when the list first loads.
      if newValue == episodes.count && oldValue == newValue - 1 && !episodes.isEmpty {
        Haptics.notification(.success)
        // Marking the whole season has its own message, with undo.
        if !isMarkingSeason { ToastCenter.shared.show(strings.seasonCompleted) }
      }
    }
    .onReceive(NotificationCenter.default.publisher(for: .watchedEpisodesChanged)) { note in
      // Changes made here are already on screen; this catches the episode page.
      guard note.object as? Int == seriesId, !isMarkingSeason else { return }
      Task { await loadWatchedEpisodes() }
    }
    .task {
      if AuthService.shared.isAuthenticated {
        isLoadingUserReview = userReview == nil
      }
      await loadSeasonDetails()
      if AuthService.shared.isAuthenticated {
        await loadUserReview()
        await loadWatchedEpisodes()
      }
    }
  }

  // MARK: - Content

  @ViewBuilder
  private var content: some View {
    DetailHeader(title: season.name, lines: metaLines) { EmptyView() }

    if let overview = seasonDetails?.overview ?? season.overview, !overview.isEmpty {
      DetailDivider()
      DetailOverview(text: overview, limit: 3)
    }

    DetailDivider()

    VStack(alignment: .leading, spacing: 20) {
      VStack(alignment: .leading, spacing: 12) {
        HStack(alignment: .firstTextBaseline) {
          DetailSectionTitle(text: strings.episodes)
          Spacer()
          if !episodes.isEmpty {
            Text(progressText)
              .font(.app(.subheadline))
              .foregroundColor(.appMutedForegroundAdaptive)
              .contentTransition(.numericText())
          }
        }

        if !episodes.isEmpty {
          SegmentedProgressBar(
            totalSegments: episodes.count,
            filledSegments: watchedCount
          )

          if !unwatchedAired.isEmpty {
            Button(action: markSeason) {
              DetailMoreLabel(text: strings.markWholeSeason)
            }
            .buttonStyle(DetailPressStyle())
            .disabled(isMarkingSeason)
            .padding(.top, 8)
            .transition(.opacity)
          }
        }
      }
      .padding(.horizontal, DetailMetrics.horizontalPadding)
      .animation(.soft, value: watchedCount)

      if isLoading && episodes.isEmpty {
        EpisodesSkeleton()
      } else {
        EpisodesListView(
          seriesId: seriesId,
          seasonNumber: season.seasonNumber,
          seasonName: season.name,
          seasonPosterPath: season.posterPath,
          backdropURL: backdropURL,
          episodes: episodes,
          allSeasons: allSeasons,
          watchedEpisodes: $watchedEpisodes,
          onLoginRequired: { showLoginPrompt = true }
        )
      }
    }

    if reviewSummary != nil {
      DetailDivider()
    }
    ReviewSectionView(
      mediaId: seriesId,
      mediaType: "tv",
      seasonNumber: season.seasonNumber,
      refreshId: reviewsRefreshId,
      onSummaryLoaded: { summary in
        withAnimation(.easeOut(duration: 0.25)) { reviewSummary = summary }
      }
    )
  }

  // MARK: - Load Season Details
  private func loadSeasonDetails() async {
    isLoading = true
    defer { isLoading = false }

    do {
      seasonDetails = try await TMDBService.shared.getSeasonDetails(
        seriesId: seriesId,
        seasonNumber: season.seasonNumber,
        language: Language.current.rawValue
      )
    } catch {
      seasonDetails = nil
    }
  }

  // MARK: - Load User Review
  private func loadUserReview() async {
    isLoadingUserReview = userReview == nil
    defer { isLoadingUserReview = false }

    do {
      userReview = try await ReviewService.shared.getUserReview(
        tmdbId: seriesId,
        mediaType: "TV_SHOW",
        seasonNumber: season.seasonNumber
      )
    } catch {
      userReview = nil
    }
  }

  // MARK: - Load Watched Episodes
  private func loadWatchedEpisodes() async {
    do {
      let saved = try await UserEpisodeService.shared.getWatchedEpisodes(tmdbId: seriesId)
      // Checks still on their way to the server stay on screen.
      let pending = watchedEpisodes.filter { local in
        local.isPending
          && !saved.contains {
            $0.seasonNumber == local.seasonNumber && $0.episodeNumber == local.episodeNumber
          }
      }
      watchedEpisodes = saved + pending
    } catch {
      // Keeps what is on screen.
    }
  }

  // MARK: - Mark Season
  private func markSeason() {
    guard AuthService.shared.isAuthenticated else {
      showLoginPrompt = true
      return
    }
    let pending = unwatchedAired
    let before = watchedEpisodes
    isMarkingSeason = true

    Task {
      defer { isMarkingSeason = false }
      async let request = UserEpisodeService.shared.markAsWatched(
        tmdbId: seriesId, episodes: pending)

      // One check after the other, however long the season is.
      let step = min(60, 600 / max(1, pending.count))
      for episode in pending {
        watchedEpisodes.append(.placeholder(for: episode, seriesId: seriesId))
        Haptics.selection()
        try? await Task.sleep(for: .milliseconds(step))
      }

      do {
        let saved = try await request
        await loadWatchedEpisodes()
        ToastCenter.shared.show(
          strings.episodesMarked.replacingOccurrences(of: "%d", with: "\(saved.count)"),
          actionTitle: strings.undo
        ) {
          Task {
            do {
              try await UserEpisodeService.shared.unmarkAsWatched(
                ids: saved.map(\.id), tmdbId: seriesId)
            } catch {
              ToastCenter.shared.showError()
            }
          }
        }
      } catch {
        watchedEpisodes = before
        ToastCenter.shared.showError()
      }
    }
  }
}

// MARK: - Segmented Progress Bar
struct SegmentedProgressBar: View {
  let totalSegments: Int
  let filledSegments: Int
  
  private let segmentHeight: CGFloat = 4
  private let segmentSpacing: CGFloat = 2
  
  var body: some View {
    if totalSegments > 0 {
      GeometryReader { geometry in
        let availableWidth = geometry.size.width - (CGFloat(totalSegments - 1) * segmentSpacing)
        let segmentWidth = max(0, availableWidth / CGFloat(totalSegments))
        
        HStack(spacing: segmentSpacing) {
          ForEach(0..<totalSegments, id: \.self) { index in
            RoundedRectangle(cornerRadius: 2)
              .fill(index < filledSegments ? Color.green : Color.appBorderAdaptive)
              .frame(width: segmentWidth, height: segmentHeight)
              .animation(.soft.delay(Double(index % 12) * 0.012), value: index < filledSegments)
          }
        }
      }
      .frame(height: segmentHeight)
    }
  }
}

// MARK: - Episodes List View
struct EpisodesListView: View {
  let seriesId: Int
  let seasonNumber: Int
  let seasonName: String
  let seasonPosterPath: String?
  var backdropURL: URL? = nil
  let episodes: [Episode]
  var allSeasons: [Season]?
  @Binding var watchedEpisodes: [UserEpisode]
  var onLoginRequired: (() -> Void)?

  @State private var openEpisode: Episode?
  @State private var savingEpisodes: Set<Int> = []
  @Namespace private var transition

  private func isEpisodeWatched(_ episode: Episode) -> Bool {
    watchedEpisodes.contains { $0.episodeNumber == episode.episodeNumber && $0.seasonNumber == seasonNumber }
  }

  private func watchedEpisodeId(for episode: Episode) -> String? {
    watchedEpisodes.first { $0.episodeNumber == episode.episodeNumber && $0.seasonNumber == seasonNumber }?.id
  }

  private func getNextEpisode(after current: Episode) -> Episode? {
    guard let currentIndex = episodes.firstIndex(where: { $0.id == current.id }) else { return nil }
    let nextIndex = currentIndex + 1
    guard nextIndex < episodes.count else { return nil }
    return episodes[nextIndex]
  }

  private func getPreviousEpisode(before current: Episode) -> Episode? {
    guard let currentIndex = episodes.firstIndex(where: { $0.id == current.id }) else { return nil }
    let prevIndex = currentIndex - 1
    guard prevIndex >= 0 else { return nil }
    return episodes[prevIndex]
  }

  var body: some View {
    VStack(spacing: 28) {
      ForEach(episodes) { episode in
        Button {
          openEpisode = episode
        } label: {
          EpisodeRowView(
            episode: episode,
            isWatched: isEpisodeWatched(episode),
            onToggleWatched: {
              if AuthService.shared.isAuthenticated {
                Task {
                  await toggleWatched(episode)
                }
              } else {
                onLoginRequired?()
              }
            },
            transition: transition
          )
        }
        .buttonStyle(DetailPressStyle())
      }
    }
    .padding(.horizontal, DetailMetrics.horizontalPadding)
    .navigationDestination(isPresented: isEpisodeOpen) {
      if let openEpisode {
        EpisodeDetailView(
          seriesId: seriesId,
          seasonName: seasonName,
          seasonPosterPath: seasonPosterPath,
          episode: openEpisode,
          nextEpisode: getNextEpisode(after: openEpisode),
          previousEpisode: getPreviousEpisode(before: openEpisode),
          allEpisodes: episodes,
          allSeasons: allSeasons,
          backdropURL: backdropURL
        )
        .navigationTransition(.zoom(sourceID: openEpisode.id, in: transition))
      }
    }
    // Closing the first episode also closes every one stacked on top of it.
    .onReceive(NotificationCenter.default.publisher(for: .dismissEpisodeToSeason)) { _ in
      openEpisode = nil
    }
  }

  private var isEpisodeOpen: Binding<Bool> {
    Binding(
      get: { openEpisode != nil },
      set: { if !$0 { openEpisode = nil } }
    )
  }

  /// The check flips at once; the list goes back if the request fails.
  private func toggleWatched(_ episode: Episode) async {
    guard !savingEpisodes.contains(episode.episodeNumber) else { return }
    savingEpisodes.insert(episode.episodeNumber)
    defer { savingEpisodes.remove(episode.episodeNumber) }

    let before = watchedEpisodes
    if let watchedId = watchedEpisodeId(for: episode) {
      guard !watchedId.hasPrefix(UserEpisode.pendingPrefix) else { return }
      watchedEpisodes.removeAll { $0.id == watchedId }
      Haptics.impact(.light)
      do {
        try await UserEpisodeService.shared.unmarkAsWatched(id: watchedId, tmdbId: seriesId)
      } catch {
        watchedEpisodes = before
        ToastCenter.shared.showError()
      }
      return
    }

    let placeholder = UserEpisode.placeholder(for: episode, seriesId: seriesId)
    watchedEpisodes.append(placeholder)
    Haptics.impact(.medium)
    do {
      let saved = try await UserEpisodeService.shared.markAsWatched(
        tmdbId: seriesId, episodes: [episode])
      watchedEpisodes.removeAll { $0.id == placeholder.id }
      for item in saved where !watchedEpisodes.contains(where: { $0.id == item.id }) {
        watchedEpisodes.append(item)
      }
      offerPrevious(to: episode)
    } catch {
      watchedEpisodes.removeAll { $0.id == placeholder.id }
      ToastCenter.shared.showError()
    }
  }

  /// Someone who checks episode 5 has usually watched the four before it.
  private func offerPrevious(to episode: Episode) {
    let missing = episodes.filter {
      $0.episodeNumber < episode.episodeNumber && $0.hasAired && !isEpisodeWatched($0)
    }
    guard !missing.isEmpty else { return }

    ToastCenter.shared.show(
      L10n.current.missingBefore.replacingOccurrences(of: "%d", with: "\(missing.count)"),
      actionTitle: L10n.current.markAllOfThem
    ) {
      Task {
        let placeholders = missing.map { UserEpisode.placeholder(for: $0, seriesId: seriesId) }
        watchedEpisodes.append(contentsOf: placeholders)
        do {
          let saved = try await UserEpisodeService.shared.markAsWatched(
            tmdbId: seriesId, episodes: missing)
          let ids = Set(placeholders.map(\.id))
          watchedEpisodes.removeAll { ids.contains($0.id) }
          for item in saved where !watchedEpisodes.contains(where: { $0.id == item.id }) {
            watchedEpisodes.append(item)
          }
          Haptics.notification(.success)
        } catch {
          let ids = Set(placeholders.map(\.id))
          watchedEpisodes.removeAll { ids.contains($0.id) }
          ToastCenter.shared.showError()
        }
      }
    }
  }
}

extension UserEpisode {
  static let pendingPrefix = "pending-"
  var isPending: Bool { id.hasPrefix(Self.pendingPrefix) }

  /// Stands in for a check whose request is still running.
  static func placeholder(for episode: Episode, seriesId: Int) -> UserEpisode {
    UserEpisode(
      id: "\(pendingPrefix)\(episode.id)", userId: "", tmdbId: seriesId,
      seasonNumber: episode.seasonNumber, episodeNumber: episode.episodeNumber, watchedAt: "")
  }
}

// MARK: - Episodes Skeleton
private struct EpisodesSkeleton: View {
  var body: some View {
    VStack(spacing: 24) {
      ForEach(0..<4, id: \.self) { _ in
        HStack(spacing: 14) {
          RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.input)
            .fill(Color.appBorderAdaptive)
            .frame(width: 112, height: 63)
          RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.badge)
            .fill(Color.appBorderAdaptive)
            .frame(width: 120, height: 16)
          Spacer(minLength: 0)
        }
      }
    }
    .padding(.horizontal, DetailMetrics.horizontalPadding)
  }
}

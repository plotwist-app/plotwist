//
//  EpisodeDetailView.swift
//  Plotwist

import SwiftUI

struct EpisodeDetailView: View {
  let seriesId: Int
  let seasonName: String
  let seasonPosterPath: String?
  let episode: Episode
  var nextEpisode: Episode?
  var previousEpisode: Episode?
  var allEpisodes: [Episode]?
  var allSeasons: [Season]?
  var backdropURL: URL? = nil

  @ObservedObject private var themeManager = ThemeManager.shared
  @State private var strings = L10n.current
  @State private var userReview: Review?
  @State private var isLoadingUserReview = AuthService.shared.isAuthenticated
  @State private var showReviewSheet = false
  @State private var reviewsRefreshId = UUID()
  @State private var reviewSummary: ReviewSummary?

  // Episode progress state
  @State private var isWatched = false
  @State private var watchedEpisodeId: String?
  @State private var isLoadingWatchedStatus = AuthService.shared.isAuthenticated
  @State private var isTogglingWatched = false

  // Season navigation state
  @State private var nextSeasonDetails: SeasonDetails?
  @State private var previousSeasonDetails: SeasonDetails?
  @State private var isLoadingNextSeason = false
  @State private var isLoadingPreviousSeason = false

  @State private var showLoginPrompt = false

  // Swipe navigation state
  @State private var dragOffset: CGFloat = 0
  @State private var showSwipeIndicator = false
  @State private var navigateToPrevious = false
  @State private var navigateToNext = false
  @State private var navigateToPreviousSeason = false
  @State private var navigateToNextSeason = false

  private let swipeThreshold: CGFloat = 80

  // Check if we need season navigation
  private var needsPreviousSeasonNav: Bool {
    previousEpisode == nil && episode.seasonNumber > 1
  }

  private var needsNextSeasonNav: Bool {
    nextEpisode == nil && hasNextSeason
  }

  private var hasNextSeason: Bool {
    guard let seasons = allSeasons else { return false }
    return seasons.contains { $0.seasonNumber == episode.seasonNumber + 1 }
  }

  private var hasPreviousSeason: Bool {
    guard let seasons = allSeasons else { return false }
    return seasons.contains { $0.seasonNumber == episode.seasonNumber - 1 }
  }

  private var previousSeason: Season? {
    allSeasons?.first { $0.seasonNumber == episode.seasonNumber - 1 }
  }

  private var nextSeason: Season? {
    allSeasons?.first { $0.seasonNumber == episode.seasonNumber + 1 }
  }

  // Swipe action helpers
  private var canSwipeToPrevious: Bool {
    previousEpisode != nil || (needsPreviousSeasonNav && previousSeasonDetails != nil)
  }

  private var canSwipeToNext: Bool {
    nextEpisode != nil || (needsNextSeasonNav && nextSeasonDetails != nil)
  }

  private var swipeAction: SwipeAction? {
    if dragOffset > swipeThreshold && canSwipeToPrevious {
      if previousEpisode != nil {
        return .previousEpisode
      } else if needsPreviousSeasonNav && previousSeasonDetails != nil {
        return .previousSeason
      }
    } else if dragOffset < -swipeThreshold && canSwipeToNext {
      if nextEpisode != nil {
        return .nextEpisode
      } else if needsNextSeasonNav && nextSeasonDetails != nil {
        return .nextSeason
      }
    }
    return nil
  }

  private enum SwipeAction {
    case previousEpisode
    case nextEpisode
    case previousSeason
    case nextSeason

    var title: String {
      switch self {
      case .previousEpisode: return L10n.current.previousEpisode
      case .nextEpisode: return L10n.current.nextEpisode
      case .previousSeason: return L10n.current.previousSeason
      case .nextSeason: return L10n.current.nextSeason
      }
    }

    var icon: String {
      switch self {
      case .previousEpisode, .previousSeason: return "chevron.left"
      case .nextEpisode, .nextSeason: return "chevron.right"
      }
    }

    var isLeft: Bool {
      switch self {
      case .previousEpisode, .previousSeason: return true
      case .nextEpisode, .nextSeason: return false
      }
    }
  }

  private var heroURL: URL? {
    episode.heroURL ?? backdropURL
      ?? seasonPosterPath.flatMap {
        URL(string: "https://image.tmdb.org/t/p/w500\($0)")
      }
  }

  private var metaLines: [String] {
    let facts = [DetailFormat.date(episode.airDate), DetailFormat.runtime(episode.runtime)]
      .compactMap { $0 }
    return [
      "\(seasonName)\u{2002}·\u{2002}E\(episode.episodeNumber)",
      facts.joined(separator: "\u{2002}·\u{2002}"),
    ].filter { !$0.isEmpty }
  }

  var body: some View {
    ZStack {
      Color.appBackgroundAdaptive.ignoresSafeArea()

      DetailScaffold(
        title: episode.name,
        subtitle: seasonName,
        heroRatio: 0.34,
        onTitleTapped: backToSeason,
        hero: { _ in DetailHeroImage(url: heroURL, previewURL: episode.stillURL) },
        content: { _ in content },
        trailing: { Color.clear.frame(width: 44, height: 44) },
        actions: { fixedActions }
      )
      .offset(x: dragOffset * 0.3)
      .gesture(
        DragGesture(minimumDistance: 20)
          .onChanged { value in
            // Vertical drags belong to the scroll.
            guard abs(value.translation.width) > abs(value.translation.height) else { return }
            let translation = value.translation.width

            // Only allow swipe in valid directions
            if translation > 0 && canSwipeToPrevious {
              dragOffset = translation
              showSwipeIndicator = true
            } else if translation < 0 && canSwipeToNext {
              dragOffset = translation
              showSwipeIndicator = true
            } else {
              dragOffset = translation * 0.2  // Resistance when can't swipe
            }
          }
          .onEnded { value in
            let translation = value.translation.width

            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
              showSwipeIndicator = false
              dragOffset = 0
            }

            guard abs(translation) > abs(value.translation.height) else { return }

            // Execute navigation based on swipe direction
            if translation > swipeThreshold && canSwipeToPrevious {
              if previousEpisode != nil {
                navigateToPrevious = true
              } else if needsPreviousSeasonNav && previousSeasonDetails != nil {
                navigateToPreviousSeason = true
              }
            } else if translation < -swipeThreshold && canSwipeToNext {
              if nextEpisode != nil {
                navigateToNext = true
              } else if needsNextSeasonNav && nextSeasonDetails != nil {
                navigateToNextSeason = true
              }
            }
          }
      )

      // Swipe Indicator Overlay
      if showSwipeIndicator, let action = swipeAction {
        swipeIndicatorView(action: action)
      }

      // Hidden NavigationLinks for programmatic navigation
      if let prev = previousEpisode {
        NavigationLink(
          destination: EpisodeDetailView(
            seriesId: seriesId,
            seasonName: seasonName,
            seasonPosterPath: seasonPosterPath,
            episode: prev,
            nextEpisode: episode,
            previousEpisode: getPreviousEpisode(before: prev),
            allEpisodes: allEpisodes,
            allSeasons: allSeasons,
            backdropURL: backdropURL
          ),
          isActive: $navigateToPrevious
        ) { EmptyView() }
      }

      if let next = nextEpisode {
        NavigationLink(
          destination: EpisodeDetailView(
            seriesId: seriesId,
            seasonName: seasonName,
            seasonPosterPath: seasonPosterPath,
            episode: next,
            nextEpisode: getNextEpisode(after: next),
            previousEpisode: episode,
            allEpisodes: allEpisodes,
            allSeasons: allSeasons,
            backdropURL: backdropURL
          ),
          isActive: $navigateToNext
        ) { EmptyView() }
      }

      if let prevSeason = previousSeason,
        let seasonDetails = previousSeasonDetails,
        let lastEpisode = seasonDetails.episodes.last
      {
        NavigationLink(
          destination: EpisodeDetailView(
            seriesId: seriesId,
            seasonName: prevSeason.name,
            seasonPosterPath: prevSeason.posterPath,
            episode: lastEpisode,
            nextEpisode: nil,
            previousEpisode: getEpisodeBefore(lastEpisode, in: seasonDetails.episodes),
            allEpisodes: seasonDetails.episodes,
            allSeasons: allSeasons,
            backdropURL: backdropURL
          ),
          isActive: $navigateToPreviousSeason
        ) { EmptyView() }
      }

      if let nextSeasonData = nextSeason,
        let seasonDetails = nextSeasonDetails,
        let firstEpisode = seasonDetails.episodes.first
      {
        NavigationLink(
          destination: EpisodeDetailView(
            seriesId: seriesId,
            seasonName: nextSeasonData.name,
            seasonPosterPath: nextSeasonData.posterPath,
            episode: firstEpisode,
            nextEpisode: getEpisodeAfter(firstEpisode, in: seasonDetails.episodes),
            previousEpisode: nil,
            allEpisodes: seasonDetails.episodes,
            allSeasons: allSeasons,
            backdropURL: backdropURL
          ),
          isActive: $navigateToNextSeason
        ) { EmptyView() }
      }
    }
    .navigationBarHidden(true)
    .preferredColorScheme(themeManager.current.colorScheme)
    .sheet(isPresented: $showReviewSheet) {
      ReviewSheet(
        mediaId: seriesId,
        mediaType: "tv",
        seasonNumber: episode.seasonNumber,
        episodeNumber: episode.episodeNumber,
        existingReview: userReview,
        mediaTitle: episode.name,
        mediaPosterPath: seasonPosterPath,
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
        isLoadingUserReview = true
        async let reviewTask: () = loadUserReview()
        async let watchedTask: () = loadWatchedStatus()
        _ = await (reviewTask, watchedTask)
      }
    }
    .task {
      if AuthService.shared.isAuthenticated {
        isLoadingUserReview = true
        async let reviewTask: () = loadUserReview()
        async let watchedTask: () = loadWatchedStatus()
        _ = await (reviewTask, watchedTask)
      }

      // Preload adjacent season details for smoother navigation
      if needsPreviousSeasonNav && previousSeasonDetails == nil {
        await loadPreviousSeasonDetails()
      }
      if needsNextSeasonNav && nextSeasonDetails == nil {
        await loadNextSeasonDetails()
      }
    }
    .onReceive(NotificationCenter.default.publisher(for: .languageChanged)) { _ in
      strings = L10n.current
    }
  }

  // MARK: - Get Next Episode
  private func getNextEpisode(after current: Episode) -> Episode? {
    guard let episodes = allEpisodes else { return nil }
    guard
      let currentIndex = episodes.firstIndex(where: {
        $0.seasonNumber == current.seasonNumber && $0.episodeNumber == current.episodeNumber
      })
    else { return nil }
    let nextIndex = currentIndex + 1
    guard nextIndex < episodes.count else { return nil }
    return episodes[nextIndex]
  }

  // MARK: - Get Previous Episode
  private func getPreviousEpisode(before current: Episode) -> Episode? {
    guard let episodes = allEpisodes else { return nil }
    guard
      let currentIndex = episodes.firstIndex(where: {
        $0.seasonNumber == current.seasonNumber && $0.episodeNumber == current.episodeNumber
      })
    else { return nil }
    let prevIndex = currentIndex - 1
    guard prevIndex >= 0 else { return nil }
    return episodes[prevIndex]
  }

  // MARK: - Get Episode Before (in a given episode list)
  private func getEpisodeBefore(_ current: Episode, in episodes: [Episode]) -> Episode? {
    guard
      let currentIndex = episodes.firstIndex(where: {
        $0.seasonNumber == current.seasonNumber && $0.episodeNumber == current.episodeNumber
      })
    else { return nil }
    let prevIndex = currentIndex - 1
    guard prevIndex >= 0 else { return nil }
    return episodes[prevIndex]
  }

  // MARK: - Get Episode After (in a given episode list)
  private func getEpisodeAfter(_ current: Episode, in episodes: [Episode]) -> Episode? {
    guard
      let currentIndex = episodes.firstIndex(where: {
        $0.seasonNumber == current.seasonNumber && $0.episodeNumber == current.episodeNumber
      })
    else { return nil }
    let nextIndex = currentIndex + 1
    guard nextIndex < episodes.count else { return nil }
    return episodes[nextIndex]
  }

  // MARK: - Load Previous Season Details
  private func loadPreviousSeasonDetails() async {
    guard let prevSeason = previousSeason else { return }
    isLoadingPreviousSeason = true
    defer { isLoadingPreviousSeason = false }

    do {
      let details = try await TMDBService.shared.getSeasonDetails(
        seriesId: seriesId,
        seasonNumber: prevSeason.seasonNumber,
        language: Language.current.rawValue
      )
      previousSeasonDetails = details
    } catch {
      print("Error loading previous season details: \(error)")
    }
  }

  // MARK: - Load Next Season Details
  private func loadNextSeasonDetails() async {
    guard let nextSeasonData = nextSeason else { return }
    isLoadingNextSeason = true
    defer { isLoadingNextSeason = false }

    do {
      let details = try await TMDBService.shared.getSeasonDetails(
        seriesId: seriesId,
        seasonNumber: nextSeasonData.seasonNumber,
        language: Language.current.rawValue
      )
      nextSeasonDetails = details
    } catch {
      print("Error loading next season details: \(error)")
    }
  }

  // MARK: - Load Watched Status
  private func loadWatchedStatus() async {
    isLoadingWatchedStatus = true
    defer { isLoadingWatchedStatus = false }

    do {
      let watchedEpisodes = try await UserEpisodeService.shared.getWatchedEpisodes(tmdbId: seriesId)
      let watched = watchedEpisodes.first {
        $0.seasonNumber == episode.seasonNumber && $0.episodeNumber == episode.episodeNumber
      }
      isWatched = watched != nil
      watchedEpisodeId = watched?.id
    } catch {
      print("Error loading watched status: \(error)")
    }
  }

  // MARK: - Toggle Watched Status
  /// The button answers at once and goes back if the request fails.
  private func toggleWatchedStatus() async {
    guard !isTogglingWatched else { return }
    isTogglingWatched = true
    defer { isTogglingWatched = false }

    let wasWatched = isWatched
    withAnimation(.snap) { isWatched.toggle() }
    wasWatched ? Haptics.impact(.light) : Haptics.notification(.success)

    do {
      if wasWatched {
        if let watchedEpisodeId {
          try await UserEpisodeService.shared.unmarkAsWatched(
            id: watchedEpisodeId, tmdbId: seriesId)
        }
        watchedEpisodeId = nil
      } else {
        let saved = try await UserEpisodeService.shared.markAsWatched(
          tmdbId: seriesId, episodes: [episode])
        if let id = saved.first?.id {
          watchedEpisodeId = id
        } else {
          // Already marked elsewhere.
          await loadWatchedStatus()
        }
        offerNext()
      }
    } catch {
      withAnimation(.snap) { isWatched = wasWatched }
      ToastCenter.shared.showError()
    }
  }

  private func offerNext() {
    let message = strings.episodeWatchedToast.replacingOccurrences(of: "%@", with: episode.code)
    if let nextEpisode, nextEpisode.hasAired {
      ToastCenter.shared.show(message, actionTitle: strings.seeNext) { navigateToNext = true }
    } else if nextSeasonDetails?.episodes.first?.hasAired == true {
      ToastCenter.shared.show(message, actionTitle: strings.seeNext) {
        navigateToNextSeason = true
      }
    } else {
      ToastCenter.shared.show(message)
    }
  }

  // MARK: - Swipe Indicator View
  @ViewBuilder
  private func swipeIndicatorView(action: SwipeAction) -> some View {
    let progress = min(abs(dragOffset) / swipeThreshold, 1.0)

    VStack {
      Spacer()

      HStack {
        if !action.isLeft {
          Spacer()
        }

        HStack(spacing: 6) {
          if action.isLeft {
            Image(systemName: action.icon)
              .font(.system(size: 13, weight: .medium))
          }

          Text(action.title)
            .font(.app(.footnote, .medium))

          if !action.isLeft {
            Image(systemName: action.icon)
              .font(.system(size: 13, weight: .medium))
          }
        }
        .foregroundColor(.appForegroundAdaptive)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.appInputFilled)
        .cornerRadius(10)
        .scaleEffect(0.8 + (0.2 * progress))
        .opacity(Double(progress))

        if action.isLeft {
          Spacer()
        }
      }
      .padding(.horizontal, 24)

      Spacer()
    }
    .frame(maxWidth: .infinity)
    .allowsHitTesting(false)
  }

  /// Closes every stacked episode and lands on the season.
  private func backToSeason() {
    NotificationCenter.default.post(name: .dismissEpisodeToSeason, object: nil)
  }

  // MARK: - Content

  @ViewBuilder
  private var content: some View {
    DetailHeader(title: episode.name, lines: metaLines, onFirstLineTapped: backToSeason) {
      EmptyView()
    }

    if let overview = episode.overview, !overview.isEmpty {
      DetailDivider()
      DetailOverview(text: overview, limit: 8)
    }

    if reviewSummary != nil {
      DetailDivider()
    }
    ReviewSectionView(
      mediaId: seriesId,
      mediaType: "tv",
      seasonNumber: episode.seasonNumber,
      episodeNumber: episode.episodeNumber,
      refreshId: reviewsRefreshId,
      onSummaryLoaded: { summary in
        withAnimation(.easeOut(duration: 0.25)) { reviewSummary = summary }
      }
    )

    if let nextEpisode {
      DetailDivider()
      VStack(alignment: .leading, spacing: 20) {
        DetailSectionTitle(text: strings.nextEpisode)
        Button {
          navigateToNext = true
        } label: {
          EpisodeRowView(episode: nextEpisode)
        }
        .buttonStyle(DetailPressStyle())
      }
      .padding(.horizontal, DetailMetrics.horizontalPadding)
    }
  }

  // MARK: - Fixed Actions

  @ViewBuilder
  private var fixedActions: some View {
    DetailActionButton(
      title: isWatched ? strings.watched : strings.markAsWatched,
      icon: isWatched ? "checkmark.circle.fill" : "circle",
      iconColor: isWatched ? .green : nil,
      isProminent: !isWatched && !isLoadingWatchedStatus,
      isLoading: isLoadingWatchedStatus
    ) {
      if AuthService.shared.isAuthenticated {
        Task { await toggleWatchedStatus() }
      } else {
        showLoginPrompt = true
      }
    }

    let reviewTitle =
      userReview.map { "\(strings.reviewed)\u{2002}·\u{2002}\(DetailFormat.rating($0.rating))" }
      ?? strings.review
    DetailActionButton(
      // Only the score while "Mark as watched" needs the room.
      title: isWatched
        ? reviewTitle : userReview.map { DetailFormat.rating($0.rating) } ?? strings.review,
      icon: userReview == nil ? "star" : "star.fill",
      iconColor: userReview == nil ? nil : .appStarYellow,
      isProminent: isWatched && userReview == nil && !isLoadingUserReview,
      isLoading: isLoadingUserReview,
      hugsLabel: !isWatched
    ) {
      if AuthService.shared.isAuthenticated {
        showReviewSheet = true
      } else {
        showLoginPrompt = true
      }
    }
    .accessibilityLabel(reviewTitle)
  }

  // MARK: - Load User Review
  private func loadUserReview() async {
    isLoadingUserReview = true
    defer { isLoadingUserReview = false }

    do {
      userReview = try await ReviewService.shared.getUserReview(
        tmdbId: seriesId,
        mediaType: "TV_SHOW",
        seasonNumber: episode.seasonNumber,
        episodeNumber: episode.episodeNumber
      )
    } catch {
      userReview = nil
    }
  }
}

// MARK: - Notification Names
extension Notification.Name {
  static let dismissEpisodeToSeason = Notification.Name("dismissEpisodeToSeason")
}

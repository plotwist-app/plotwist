//
//  MediaDetailView.swift
//  Plotwist
//

import SwiftUI

// MARK: - Media Detail Cache
class MediaDetailCache {
  static let shared = MediaDetailCache()
  private init() {}

  private var cache: [String: CachedEntry] = [:]
  private let cacheDuration: TimeInterval = 300

  private struct CachedEntry {
    let details: MovieDetails?
    let images: [TMDBImage]
    let collection: MovieCollection?
    let timestamp: Date
  }

  private func key(_ mediaId: Int, _ mediaType: String) -> String {
    "\(mediaType)_\(mediaId)"
  }

  func get(mediaId: Int, mediaType: String) -> (details: MovieDetails?, images: [TMDBImage], collection: MovieCollection?)? {
    let k = key(mediaId, mediaType)
    guard let entry = cache[k],
          Date().timeIntervalSince(entry.timestamp) < cacheDuration else {
      return nil
    }
    return (entry.details, entry.images, entry.collection)
  }

  func set(mediaId: Int, mediaType: String, details: MovieDetails?, images: [TMDBImage], collection: MovieCollection?) {
    let k = key(mediaId, mediaType)
    cache[k] = CachedEntry(details: details, images: images, collection: collection, timestamp: Date())
  }

  func invalidate(mediaId: Int, mediaType: String) {
    cache.removeValue(forKey: key(mediaId, mediaType))
  }
}

struct MediaDetailView: View {
  let mediaId: Int
  let mediaType: String
  /// Image and title already on screen in the list, shown before the request finishes.
  var initialBackdropURL: URL? = nil
  var initialTitle: String? = nil
  var initialPosterURL: URL? = nil
  /// Wide picture on the card that was tapped, when it is not the poster.
  var initialPreviewURL: URL? = nil

  @State private var details: MovieDetails?
  @State private var userReview: Review?
  @State private var userItem: UserItem?
  @State private var isLoadingUserReview = AuthService.shared.isAuthenticated
  @State private var isLoadingUserItem = AuthService.shared.isAuthenticated
  @State private var showReviewSheet = false
  @State private var showStatusSheet = false
  @State private var reviewsRefreshId = UUID()
  @State private var backdropImages: [TMDBImage] = []
  @State private var currentBackdropIndex = 0
  @State private var strings = L10n.current
  @ObservedObject private var themeManager = ThemeManager.shared

  @State private var isFavorite = false
  @State private var isTogglingFavorite = false
  @State private var showRecommendSheet = false
  @State private var showLoginPrompt = false

  // Sections start visible (with a skeleton) and leave if they turn out empty.
  @State private var reviewSummary: ReviewSummary?
  @State private var hasLoadedReviews = false
  @State private var hasReviews = true
  @State private var hasWhereToWatch = true
  @State private var hasRecommendations = true
  @State private var hasCast = true

  @State private var collection: MovieCollection?
  @State private var isCollectionExpanded = false

  @State private var nextEpisode: NextEpisodeState?
  @State private var isNextJustWatched = false
  @State private var isSavingNext = false

  private let reviewsAnchor = "reviews"

  private var title: String {
    details?.displayTitle ?? initialTitle ?? ""
  }

  private var heroURL: URL? {
    initialBackdropURL ?? details?.backdropURL ?? details?.posterURL
  }

  var body: some View {
    DetailScaffold(
      title: title,
      isCovered: isCollectionExpanded,
      hero: { height in hero(height: height) },
      content: { proxy in content(proxy) },
      trailing: { topBarActions },
      actions: { fixedActions }
    )
    .preferredColorScheme(themeManager.current.colorScheme)
    .sheet(isPresented: $showReviewSheet) {
      ReviewSheet(
        mediaId: mediaId,
        mediaType: mediaType,
        existingReview: userReview,
        mediaTitle: details?.displayTitle,
        mediaPosterPath: details?.posterPath,
        mediaYear: details?.year,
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
    .sheet(isPresented: $showStatusSheet) {
      StatusSheet(
        mediaId: mediaId,
        mediaType: mediaType,
        currentStatus: userItem?.statusEnum,
        currentItemId: userItem?.id,
        watchEntries: userItem?.watchEntries ?? [],
        onStatusChanged: { newStatus, _ in
          if newStatus != nil {
            Task { await loadUserItem() }
          } else {
            userItem = nil
          }
        }
      )
    }
    .sheet(isPresented: $showRecommendSheet) {
      RecommendSheet(
        mediaId: mediaId,
        mediaType: mediaType,
        mediaTitle: details?.displayTitle ?? "",
        mediaPosterPath: details?.posterPath,
        mediaOverview: details?.overview
      )
      .floatingSheetPresentation(height: 480)
      .preferredColorScheme(themeManager.current.colorScheme)
    }
    .loginPrompt(isPresented: $showLoginPrompt) {
      // User logged in - reload user-specific data
      Task {
        await loadUserReview()
        await loadUserItem()
        await loadFavoriteStatus()
        await loadNextEpisode()
      }
    }
    .onReceive(NotificationCenter.default.publisher(for: .watchedEpisodesChanged)) { note in
      guard mediaType != "movie", note.object as? Int == mediaId, !isSavingNext else { return }
      Task {
        await loadNextEpisode()
        // The first episode watched also starts the series.
        await loadUserItem()
      }
    }
    .onReceive(NotificationCenter.default.publisher(for: .languageChanged)) { _ in
      strings = L10n.current
    }
    .onAppear { restoreFromCache() }
    .task {
      await loadDetails()

      await withTaskGroup(of: Void.self) { group in
        group.addTask { await loadImages() }
        group.addTask { await loadCollection() }
        if AuthService.shared.isAuthenticated {
          group.addTask { await loadUserReview() }
          group.addTask { await loadUserItem() }
          group.addTask { await loadFavoriteStatus() }
          group.addTask { await loadNextEpisode() }
        }
      }

      saveToCache()
    }
  }

  // MARK: - Hero

  @ViewBuilder
  private func hero(height: CGFloat) -> some View {
    if backdropImages.isEmpty {
      DetailHeroImage(
        url: heroURL, posterURL: initialPosterURL, previewURL: initialPreviewURL)
    } else {
      NavigationLink {
        MediaImagesView(mediaId: mediaId, mediaType: mediaType)
      } label: {
        CarouselBackdropView(
          images: backdropImages,
          height: height,
          currentIndex: $currentBackdropIndex
        )
      }
      .buttonStyle(.plain)
      .overlay(alignment: .bottomTrailing) {
        Text("\(currentBackdropIndex + 1)/\(min(backdropImages.count, 10))")
          .font(.app(.caption, .medium).monospacedDigit())
          .foregroundColor(.white)
          .padding(.horizontal, 10)
          .padding(.vertical, 6)
          .background(Color.black.opacity(0.5))
          .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.badge))
          .padding(.trailing, 16)
          .padding(.bottom, DetailMetrics.cardRadius + 12)
          .allowsHitTesting(false)
      }
      .transition(.opacity)
    }
  }

  // MARK: - Top bar

  @ViewBuilder
  private var topBarActions: some View {
    HStack(spacing: 4) {
      Button {
        requireLogin { showRecommendSheet = true }
      } label: {
        DetailBarIcon(systemName: "paperplane")
      }
      .accessibilityLabel(strings.recommend)

      Button {
        requireLogin { Task { await toggleFavorite() } }
      } label: {
        DetailBarIcon(
          systemName: isFavorite ? "heart.fill" : "heart",
          tint: isFavorite ? .red : .appForegroundAdaptive
        )
      }
      .disabled(isTogglingFavorite)
      .accessibilityLabel(isFavorite ? strings.favorited : strings.favorite)
    }
    .buttonStyle(DetailPressStyle(scale: 0.9))
  }

  // MARK: - Fixed actions

  @ViewBuilder
  private var fixedActions: some View {
    let status = userItem?.statusEnum
    // One action leads at a time: add it first, rate it after watching.
    let canRate = status != nil && status != .watchlist

    DetailActionButton(
      title: status?.choiceName(strings: strings) ?? strings.updateStatus,
      icon: status?.icon ?? "plus",
      iconColor: status?.tint,
      isProminent: status == nil && userReview == nil && !isLoadingUserItem,
      isLoading: isLoadingUserItem
    ) {
      requireLogin { showStatusSheet = true }
    }

    DetailActionButton(
      title: userReview.map { "\(strings.reviewed)\u{2002}·\u{2002}\(DetailFormat.rating($0.rating))" }
        ?? strings.review,
      icon: userReview == nil ? "star" : "star.fill",
      iconColor: userReview == nil ? nil : .appStarYellow,
      isProminent: canRate && userReview == nil && !isLoadingUserReview,
      isLoading: isLoadingUserReview
    ) {
      requireLogin { showReviewSheet = true }
    }
  }

  private func requireLogin(_ action: () -> Void) {
    if AuthService.shared.isAuthenticated {
      action()
    } else {
      showLoginPrompt = true
    }
  }

  // MARK: - Content

  @ViewBuilder
  private func content(_ proxy: ScrollViewProxy) -> some View {
    DetailHeader(title: title, lines: metaLines) {
      ratings {
        withAnimation(.spring(response: 0.55, dampingFraction: 0.9)) {
          // Leaves room for the top bar.
          proxy.scrollTo(reviewsAnchor, anchor: UnitPoint(x: 0.5, y: 0.16))
        }
      }
    }

    if let details {
      sections(details)
    } else {
      overviewSkeleton
        // Leaves at once, so it never shows behind the incoming text.
        .transition(.identity)
    }
  }

  private var metaLines: [String] {
    guard let details else { return [] }
    var facts: [String] = []
    if let year = details.year { facts.append(year) }
    if mediaType == "movie" {
      if let runtime = DetailFormat.runtime(details.runtime) { facts.append(runtime) }
    } else if details.displaySeasons.count > 1 {
      facts.append("\(details.displaySeasons.count) \(strings.tabSeasons.lowercased())")
    }
    let genres = (details.genres ?? []).prefix(3).map(\.name)
    return [facts.joined(separator: "\u{2002}·\u{2002}"), genres.joined(separator: ", ")].filter { !$0.isEmpty }
  }

  @ViewBuilder
  private func ratings(onReviewsTapped: @escaping () -> Void) -> some View {
    HStack(spacing: 16) {
      if let reviewSummary {
        Button(action: onReviewsTapped) {
          HStack(spacing: 5) {
            Image(systemName: "star.fill")
              .font(.system(size: 13))
              .foregroundColor(.appStarYellow)
            Text(DetailFormat.rating(reviewSummary.average))
              .fontWeight(.medium)
            Text(reviewSummary.label)
              .underline()
          }
          .frame(height: 32)
          .contentShape(Rectangle())
        }
        .buttonStyle(DetailPressStyle())
      }

      if let rating = details?.voteAverage, rating > 0 {
        HStack(spacing: 5) {
          Image("tmdb-logo")
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(height: 9)
          Text(DetailFormat.rating(rating))
            .fontWeight(.medium)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("TMDB \(DetailFormat.rating(rating))")
      }
    }
    .font(.app(.subheadline))
    .foregroundColor(.appForegroundAdaptive)
    .frame(height: 32)
    // Both scores appear together, already in place.
    .opacity(hasLoadedReviews ? 1 : 0)
  }

  @ViewBuilder
  private func sections(_ details: MovieDetails) -> some View {
    let isSeries = mediaType != "movie"

    if let overview = details.overview, !overview.isEmpty {
      DetailDivider()
      DetailOverview(text: overview)
    }

    if isSeries, case .next = nextEpisode {
      DetailDivider()
      NextEpisodeSection(
        seriesId: mediaId,
        seasons: details.displaySeasons,
        backdropURL: heroURL,
        state: nextEpisode,
        isJustWatched: isNextJustWatched,
        onMarkWatched: markNextEpisode
      )
    }

    if isSeries && !details.displaySeasons.isEmpty {
      DetailDivider()
      SeasonsSection(
        seasons: details.displaySeasons,
        seriesId: mediaId,
        seriesName: details.displayTitle,
        backdropURL: heroURL
      )
    }

    if hasWhereToWatch {
      DetailDivider()
      WhereToWatchSection(
        mediaId: mediaId,
        mediaType: mediaType,
        onContentLoaded: { hasWhereToWatch = $0 }
      )
    }

    if hasCast {
      DetailDivider()
      CastSection(
        mediaId: mediaId,
        mediaType: mediaType,
        onContentLoaded: { hasCast = $0 }
      )
    }

    if let collection {
      DetailDivider()
      MovieCollectionSection(
        collection: collection,
        isExpanded: $isCollectionExpanded
      )
      .frame(height: 260, alignment: .top)
      .zIndex(1)
    }

    if hasReviews {
      DetailDivider()
    }
    // Stays mounted without reviews so it can react to the first one.
    ReviewSectionView(
      mediaId: mediaId,
      mediaType: mediaType,
      refreshId: reviewsRefreshId,
      mediaTitle: details.displayTitle,
      mediaPosterPath: details.posterPath,
      mediaYear: details.year,
      onSummaryLoaded: { summary in
        withAnimation(.easeOut(duration: 0.25)) {
          reviewSummary = summary
          hasReviews = summary != nil
          hasLoadedReviews = true
        }
      }
    )
    .id(reviewsAnchor)

    if hasRecommendations {
      DetailDivider()
      RelatedSection(
        mediaId: mediaId,
        mediaType: mediaType,
        onContentLoaded: { hasRecommendations = $0 }
      )
    }
  }

  private var overviewSkeleton: some View {
    VStack(alignment: .leading, spacing: 10) {
      ForEach(0..<4, id: \.self) { index in
        RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.badge)
          .fill(Color.appBorderAdaptive)
          .frame(maxWidth: index == 3 ? 200 : .infinity)
          .frame(height: 16)
      }
    }
    .padding(.horizontal, DetailMetrics.horizontalPadding)
    .padding(.vertical, DetailMetrics.sectionSpacing * 2)
  }

  // MARK: - Favorite

  private var apiMediaType: String {
    mediaType == "movie" ? "MOVIE" : "TV_SHOW"
  }

  private func loadFavoriteStatus() async {
    do {
      let result = try await FavoritesService.shared.checkFavorite(
        tmdbId: mediaId, mediaType: apiMediaType
      )
      await MainActor.run { isFavorite = result }
    } catch {}
  }

  private func toggleFavorite() async {
    isTogglingFavorite = true
    defer { isTogglingFavorite = false }

    let previous = isFavorite
    withAnimation(.easeInOut(duration: 0.2)) { isFavorite = !previous }
    isFavorite ? Haptics.notification(.success) : Haptics.impact(.light)

    do {
      let result = try await FavoritesService.shared.toggleFavorite(
        tmdbId: mediaId, mediaType: apiMediaType
      )
      let added = result.action == "added"
      if added != !previous {
        withAnimation(.easeInOut(duration: 0.2)) { isFavorite = added }
      }
    } catch {
      withAnimation(.easeInOut(duration: 0.2)) { isFavorite = previous }
    }
  }

  // MARK: - Cache

  private let detailCache = MediaDetailCache.shared

  private func restoreFromCache() {
    if let cached = detailCache.get(mediaId: mediaId, mediaType: mediaType) {
      if let d = cached.details { details = d }
      if !cached.images.isEmpty { backdropImages = cached.images }
      if let c = cached.collection { collection = c }
    }
  }

  private func saveToCache() {
    detailCache.set(
      mediaId: mediaId,
      mediaType: mediaType,
      details: details,
      images: backdropImages,
      collection: collection
    )
  }

  // MARK: - Data Loading

  private func loadDetails() async {
    // Skip if already loaded
    guard details == nil else { return }

    do {
      var loaded: MovieDetails?
      if mediaType == "movie" {
        loaded = try await TMDBService.shared.getMovieDetails(
          id: mediaId,
          language: Language.current.rawValue
        )
      } else {
        loaded = try await TMDBService.shared.getTVSeriesDetails(
          id: mediaId,
          language: Language.current.rawValue
        )
      }

      withAnimation(.easeOut(duration: 0.3)) {
        details = loaded
      }

      if let details = loaded {
        AnalyticsService.shared.track(.mediaViewed(
          tmdbId: mediaId,
          mediaType: mediaType,
          title: details.displayTitle
        ))
      }
    } catch {
      details = nil
    }
  }

  private func loadUserReview() async {
    isLoadingUserReview = userReview == nil
    defer { isLoadingUserReview = false }

    do {
      userReview = try await ReviewService.shared.getUserReview(
        tmdbId: mediaId,
        mediaType: mediaType == "movie" ? "MOVIE" : "TV_SHOW"
      )
    } catch {
      userReview = nil
    }
  }

  private func loadUserItem() async {
    isLoadingUserItem = userItem == nil
    defer { isLoadingUserItem = false }

    do {
      userItem = try await UserItemService.shared.getUserItem(
        tmdbId: mediaId,
        mediaType: mediaType == "movie" ? "MOVIE" : "TV_SHOW"
      )
    } catch {
      userItem = nil
    }
  }

  private func loadNextEpisode() async {
    guard mediaType != "movie", AuthService.shared.isAuthenticated,
      let seasons = details?.displaySeasons, !seasons.isEmpty,
      let loaded = try? await NextEpisodeService.shared.load(seriesId: mediaId, seasons: seasons),
      loaded != nextEpisode
    else { return }
    withAnimation(.soft) {
      nextEpisode = loaded
      isNextJustWatched = false
    }
  }

  private func markNextEpisode(_ next: NextEpisode) {
    guard !isSavingNext else { return }
    isSavingNext = true
    isNextJustWatched = true
    Haptics.impact(.medium)

    Task {
      do {
        async let pause: () = Task.sleep(for: .milliseconds(550))
        let saved = try await UserEpisodeService.shared.markAsWatched(
          tmdbId: mediaId, episodes: [next.episode])
        // Long enough to see the check before the next episode comes in.
        try? await pause
        isSavingNext = false
        await loadNextEpisode()
        await loadUserItem()

        ToastCenter.shared.show(
          strings.episodeWatchedToast.replacingOccurrences(of: "%@", with: next.episode.code),
          actionTitle: strings.undo
        ) {
          Task {
            do {
              try await UserEpisodeService.shared.unmarkAsWatched(
                ids: saved.map(\.id), tmdbId: mediaId)
            } catch {
              ToastCenter.shared.showError()
            }
          }
        }
      } catch {
        isSavingNext = false
        isNextJustWatched = false
        ToastCenter.shared.showError()
      }
    }
  }

  private func loadImages() async {
    // Skip if already loaded
    guard backdropImages.isEmpty else { return }

    do {
      let images = try await TMDBService.shared.getImages(id: mediaId, mediaType: mediaType)
      // Reset index before setting images to avoid flash
      currentBackdropIndex = 0
      
      // Ensure the main backdrop (from details) is always first in the carousel
      var sorted = images.sortedBackdrops
      if let mainPath = details?.backdropPath,
         let mainIndex = sorted.firstIndex(where: { $0.filePath == mainPath }),
         mainIndex != 0 {
        let mainImage = sorted.remove(at: mainIndex)
        sorted.insert(mainImage, at: 0)
      }
      
      // Pre-warm the cache for the first carousel image so BackdropImage
      // can resolve it synchronously in its init, preventing any flash.
      if let firstURL = sorted.first?.backdropURL,
         ImageCache.shared.image(for: firstURL) == nil {
        _ = await ImageCache.shared.loadImage(from: firstURL, priority: .high)
      }
      
      withAnimation(.easeOut(duration: 0.3)) {
        backdropImages = sorted
      }
    } catch {
      backdropImages = []
    }
  }

  private func loadCollection() async {
    // Only load collection for movies
    guard mediaType == "movie" else { return }
    guard let details = details, let belongsTo = details.belongsToCollection else { return }

    do {
      collection = try await TMDBService.shared.getCollectionDetails(
        id: belongsTo.id,
        language: Language.current.rawValue
      )
    } catch {
      collection = nil
    }
  }

}

// MARK: - TMDB Rating Badge
struct TMDBRatingBadge: View {
  let rating: Double

  private var formattedRating: String {
    if rating == rating.rounded() {
      return String(format: "%.0f", rating)
    }
    return String(format: "%.1f", rating)
  }

  var body: some View {
    HStack(spacing: 4) {
      Image("tmdb-logo")
        .resizable()
        .aspectRatio(contentMode: .fit)
        .frame(height: 10)

      Text(formattedRating)
        .font(.app(.caption))
        .foregroundColor(.appForegroundAdaptive)
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 6)
    .background(Color.appInputFilled)
    .clipShape(RoundedRectangle(cornerRadius: 8))
  }
}

// MARK: - Badge View
struct BadgeView: View {
  let text: String

  var body: some View {
    Text(text)
      .font(.app(.caption))
      .foregroundColor(.appForegroundAdaptive)
      .padding(.horizontal, 10)
      .padding(.vertical, 6)
      .background(Color.appInputFilled)
      .clipShape(RoundedRectangle(cornerRadius: 8))
  }
}

// MARK: - Rounded Corner Shape
struct RoundedCorner: Shape {
  var radius: CGFloat = .infinity
  var corners: UIRectCorner = .allCorners

  func path(in rect: CGRect) -> Path {
    let path = UIBezierPath(
      roundedRect: rect,
      byRoundingCorners: corners,
      cornerRadii: CGSize(width: radius, height: radius)
    )
    return Path(path.cgPath)
  }
}

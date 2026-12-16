//
//  ExploreView.swift
//  Plotwist
//
//  What the search tab shows while nothing is typed: quick filters over a
//  grid of popular titles. Replaces the old Discover tab.
//

import SwiftUI

// MARK: - Quick filters

enum ExploreType: String, CaseIterable {
  case movie, tv
}

/// Genres offered as quick chips. Movies and series use different TMDB ids
/// for some of them, so each one carries both.
enum ExploreGenre: Int, CaseIterable {
  case sciFi = 878
  case drama = 18
  case comedy = 35
  case action = 28
  case crime = 80
  case animation = 16
  case horror = 27
  case adventure = 12
  case fantasy = 14
  case mystery = 9648
  case romance = 10749
  case thriller = 53
  case family = 10751
  case documentary = 99

  /// Shown as chips on the page; the sheet lists every case.
  static let quick: [ExploreGenre] = [.sciFi, .drama, .comedy, .action, .crime, .animation, .horror]

  var tvId: Int? {
    switch self {
    case .sciFi, .fantasy: return 10765
    case .action, .adventure: return 10759
    case .horror, .romance, .thriller: return nil
    default: return rawValue
    }
  }

  var name: String { OnboardingGenre(id: rawValue, name: "").name }
}

struct ExploreFilters: Equatable, Hashable {
  var type: ExploreType?
  var genres: Set<ExploreGenre> = []
  /// 0 means any rating.
  var minRating: Double = 0
  /// nil follows the services saved in preferences.
  var providerIds: Set<Int>?

  var isEmpty: Bool { type == nil && genres.isEmpty && minRating == 0 }
}

/// Keeps the last pages per filter set while the app runs, so going back to
/// the tab never flashes a skeleton.
@MainActor
final class ExploreCache {
  static let shared = ExploreCache()
  struct Entry {
    var items: [SearchResult]
    var page: Int
    var hasMore: Bool
  }
  var entries: [String: Entry] = [:]
  /// The chips survive leaving the tab or typing a search.
  var filters = ExploreFilters()
  func clear() { entries = [:] }
}

// MARK: - View

struct ExploreView: View {
  @ObservedObject private var preferences = UserPreferencesManager.shared
  @State private var strings = L10n.current
  @State private var filters = ExploreCache.shared.filters
  @State private var items: [SearchResult] = []
  @State private var page = 0
  @State private var hasMore = true
  @State private var isLoading = false
  @State private var failed = false
  @State private var showPreferences = false
  @State private var loadTask: Task<Void, Never>?

  private let columns = [
    GridItem(.flexible(), spacing: 16),
    GridItem(.flexible(), spacing: 16),
  ]

  private var activeProviders: Set<Int> {
    guard preferences.watchRegion != nil else { return [] }
    if let ids = filters.providerIds { return ids }
    return preferences.hasStreamingServices ? Set(preferences.watchProvidersIds) : []
  }

  private var providersParam: String {
    activeProviders.sorted().map(String.init).joined(separator: "|")
  }

  private var activeCount: Int {
    (filters.type == nil ? 0 : 1) + filters.genres.count + (filters.minRating > 0 ? 1 : 0)
      + (activeProviders.isEmpty ? 0 : 1)
  }

  private var cacheKey: String {
    let f = filters
    let g = f.genres.map { String($0.rawValue) }.sorted().joined(separator: ",")
    return "\(Language.current.rawValue)|\(f.type?.rawValue ?? "all")|\(g)|\(f.minRating)|\(preferences.watchRegion ?? "")|\(providersParam)"
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      chips
        .padding(.top, 4)
        .padding(.bottom, 20)

      Text(strings.trendingNow)
        .font(.app(.subheadline))
        .foregroundColor(.appMutedForegroundAdaptive)
        .padding(.horizontal, 24)
        .padding(.bottom, 16)

      content
    }
    .padding(.bottom, 100)
    .sheet(isPresented: $showPreferences) {
      ExploreFilterSheet(
        filters: filters,
        providers: activeProviders,
        region: preferences.watchRegion
      ) { applied in
        withAnimation(.snap) { filters = applied }
      }
    }
    .onAppear {
      if items.isEmpty { restoreOrLoad() }
    }
    .onChange(of: cacheKey) { _, _ in
      restoreOrLoad(animated: true)
    }
    .onChange(of: filters) { _, value in
      ExploreCache.shared.filters = value
    }
    .onReceive(NotificationCenter.default.publisher(for: .languageChanged)) { _ in
      strings = L10n.current
    }
    .onReceive(NotificationCenter.default.publisher(for: .profileUpdated)) { _ in
      ExploreCache.shared.clear()
      restoreOrLoad()
    }
  }

  // MARK: Chips

  private var chips: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 8) {
        Button {
          showPreferences = true
        } label: {
          HStack(spacing: 6) {
            Image(systemName: "slider.horizontal.3")
              .font(.system(size: 14, weight: .medium))
            if activeCount > 0 {
              Text("\(activeCount)")
                .font(.app(size: 12, weight: .medium))
                .foregroundColor(.appBackgroundAdaptive)
                .frame(minWidth: 18, minHeight: 18)
                .background(Capsule().fill(Color.appForegroundAdaptive))
            } else {
              Text(strings.filters)
            }
          }
          .chipStyle(selected: activeCount > 0)
        }
        .buttonStyle(DetailPressStyle())
        .accessibilityLabel(strings.filters)

        chip(strings.movies, selected: filters.type == .movie) { toggle(.movie) }
        chip(strings.tvSeries, selected: filters.type == .tv) { toggle(.tv) }

        ForEach(ExploreGenre.quick, id: \.self) { genre in
          chip(genre.name, selected: filters.genres.contains(genre)) { toggle(genre) }
        }
      }
      .padding(.horizontal, 24)
    }
    .scrollClipDisabled()
  }

  private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title).chipStyle(selected: selected)
    }
    .buttonStyle(DetailPressStyle())
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

  private func toggle(_ type: ExploreType) {
    withAnimation(.snap) { filters.type = filters.type == type ? nil : type }
  }

  private func toggle(_ genre: ExploreGenre) {
    withAnimation(.snap) {
      if filters.genres.contains(genre) {
        filters.genres.remove(genre)
      } else {
        filters.genres.insert(genre)
      }
    }
  }

  // MARK: Grid

  @ViewBuilder
  private var content: some View {
    if items.isEmpty && (isLoading || !failed) && hasMore {
      skeleton
    } else if items.isEmpty {
      VStack(spacing: 8) {
        Text(failed ? strings.noResults : strings.nothingWithFilters)
          .font(.app(.headline, .medium))
          .foregroundColor(.appForegroundAdaptive)
        if !filters.isEmpty {
          Button {
            withAnimation(.snap) { filters = ExploreFilters() }
          } label: {
            Text(strings.clearFilters)
              .font(.app(.subheadline, .medium))
              .underline()
              .foregroundColor(.appForegroundAdaptive)
              .frame(minHeight: 44)
          }
        }
      }
      .frame(maxWidth: .infinity)
      .padding(.top, 48)
    } else {
      LazyVGrid(columns: columns, alignment: .leading, spacing: 24) {
        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
          ExploreCard(item: item)
            .onAppear {
              if index >= items.count - 4 { loadMore() }
            }
        }
      }
      .padding(.horizontal, 24)
      .id(cacheKey)
      .transition(.asymmetric(
        insertion: .opacity.combined(with: .offset(y: 24)),
        removal: .opacity
      ))
    }
  }

  private var skeleton: some View {
    LazyVGrid(columns: columns, alignment: .leading, spacing: 24) {
      ForEach(0..<4, id: \.self) { _ in
        VStack(alignment: .leading, spacing: 8) {
          RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.poster)
            .fill(Color.appBorderAdaptive)
            .aspectRatio(2 / 3, contentMode: .fit)
          RoundedRectangle(cornerRadius: 4)
            .fill(Color.appBorderAdaptive)
            .frame(width: 110, height: 12)
        }
        .modifier(ShimmerEffect())
      }
    }
    .padding(.horizontal, 24)
  }

  // MARK: Loading

  private func restoreOrLoad(animated: Bool = false) {
    loadTask?.cancel()
    if let cached = ExploreCache.shared.entries[cacheKey] {
      apply(cached.items, page: cached.page, hasMore: cached.hasMore, animated: animated)
      return
    }
    if animated {
      withAnimation(.soft) { items = [] }
    } else {
      items = []
    }
    page = 0
    hasMore = true
    failed = false
    loadTask = Task { await load(page: 1, animated: animated) }
  }

  private func loadMore() {
    guard !isLoading, hasMore, !items.isEmpty else { return }
    let next = page + 1
    loadTask = Task { await load(page: next, animated: false) }
  }

  private func apply(_ list: [SearchResult], page: Int, hasMore: Bool, animated: Bool) {
    self.page = page
    self.hasMore = hasMore
    if animated {
      withAnimation(.soft) { items = list }
    } else {
      items = list
    }
  }

  private func load(page: Int, animated: Bool) async {
    let key = cacheKey
    let f = filters
    let providerList = providersParam
    isLoading = true
    defer { isLoading = false }

    do {
      let (newItems, more) = try await fetch(f, providerList: providerList, page: page)
      guard !Task.isCancelled, key == cacheKey else { return }
      var seen = Set(items.map(\.id))
      let merged = (page == 1 ? [] : items) + newItems.filter { seen.insert($0.id).inserted }
      apply(merged, page: page, hasMore: more && !newItems.isEmpty, animated: animated && page == 1)
      ExploreCache.shared.entries[key] = .init(items: merged, page: page, hasMore: self.hasMore)
    } catch {
      guard !Task.isCancelled, key == cacheKey else { return }
      failed = true
      hasMore = false
    }
  }

  private func fetch(_ f: ExploreFilters, providerList: String, page: Int) async throws -> ([SearchResult], Bool) {
    let language = Language.current.rawValue
    let region = preferences.watchRegion
    let providers = providerList.isEmpty ? nil : providerList
    let minRating = f.minRating > 0 ? f.minRating : nil
    let movieGenres = f.genres.map { String($0.rawValue) }.sorted().joined(separator: "|")
    let tvIds = f.genres.compactMap(\.tvId)
    let tvGenres = Set(tvIds).map(String.init).sorted().joined(separator: "|")
    // A series filter with only movie-only genres (horror) has nothing to ask for.
    let tvImpossible = !f.genres.isEmpty && tvIds.isEmpty

    // Nothing picked: what everyone is watching this week.
    if f.isEmpty && providers == nil {
      let trending = try await TMDBService.shared.getTrending(
        mediaType: "all", timeWindow: "week", language: language)
      let titles = trending.filter { $0.mediaType == "movie" || $0.mediaType == "tv" }
      return (titles, false)
    }

    func movies() async throws -> PaginatedResult {
      try await TMDBService.shared.discoverMovies(
        language: language, page: page, watchRegion: region,
        withWatchProviders: providers, withGenres: movieGenres.isEmpty ? nil : movieGenres,
        voteCountGte: 50, voteAverageGte: minRating)
    }
    func series() async throws -> PaginatedResult {
      try await TMDBService.shared.discoverTV(
        language: language, page: page, watchRegion: region,
        withWatchProviders: providers, withGenres: tvGenres.isEmpty ? nil : tvGenres,
        voteCountGte: 50, voteAverageGte: minRating)
    }

    switch f.type {
    case .movie:
      let r = try await movies()
      return (r.results, r.hasMorePages)
    case .tv:
      if tvImpossible { return ([], false) }
      let r = try await series()
      return (r.results, r.hasMorePages)
    case nil:
      async let m = movies()
      if tvImpossible {
        let r = try await m
        return (r.results, r.hasMorePages)
      }
      async let t = series()
      let (a, b) = try await (m, t)
      return (interleave(a.results, b.results), a.hasMorePages || b.hasMorePages)
    }
  }

  private func interleave(_ a: [SearchResult], _ b: [SearchResult]) -> [SearchResult] {
    var out: [SearchResult] = []
    for i in 0..<max(a.count, b.count) {
      if i < a.count { out.append(a[i]) }
      if i < b.count { out.append(b[i]) }
    }
    return out
  }
}

// MARK: - Card

struct ExploreCard: View {
  let item: SearchResult

  private var subtitle: String {
    var parts: [String] = []
    if let year = item.year { parts.append(year) }
    if let vote = item.voteAverage, vote > 0 {
      let value = vote.formatted(
        .number.precision(.fractionLength(1)).locale(Locale(identifier: Language.current.rawValue)))
      parts.append("TMDB \(value)")
    }
    return parts.joined(separator: " · ")
  }

  var body: some View {
    MediaLink(
      mediaId: item.id, mediaType: item.mediaType ?? "movie", title: item.displayTitle,
      backdropURL: item.hdBackdropURL ?? item.backdropURL, posterURL: item.imageURL,
      cornerRadius: 0
    ) {
      VStack(alignment: .leading, spacing: 2) {
        PosterCard(result: item)
          .padding(.bottom, 8)
        Text(item.displayTitle)
          .font(.app(.subheadline, .medium))
          .foregroundColor(.appForegroundAdaptive)
          .lineLimit(1)
        if !subtitle.isEmpty {
          Text(subtitle)
            .font(.app(.caption))
            .foregroundColor(.appMutedForegroundAdaptive)
            .lineLimit(1)
        }
      }
      .contentShape(Rectangle())
    }
  }
}

// MARK: - Chip style

extension View {
  func chipStyle(selected: Bool, height: CGFloat = 38) -> some View {
    self
      .font(.app(.subheadline, selected ? .medium : .regular))
      .foregroundColor(.appForegroundAdaptive)
      .padding(.horizontal, height > 40 ? 18 : 16)
      .frame(height: height)
      .background(Capsule().fill(selected ? Color.appInputFilled : Color.clear))
      .overlay(
        Capsule().strokeBorder(
          selected ? Color.appForegroundAdaptive : Color.appBorderAdaptive,
          lineWidth: selected ? 1.5 : 1)
      )
      .contentShape(Capsule())
  }
}

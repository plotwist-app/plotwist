//
//  ProfileCollectionView.swift
//  Plotwist
//

import SwiftUI

enum ProfileCollectionFilter: Hashable, CaseIterable {
  case watched, watching, watchlist, favorites, dropped

  var status: UserItemStatus? {
    switch self {
    case .watched: return .watched
    case .watching: return .watching
    case .watchlist: return .watchlist
    case .dropped: return .dropped
    case .favorites: return nil
    }
  }

  func title(strings: Strings) -> String {
    status?.choiceName(strings: strings) ?? strings.favorites
  }

  var icon: String { status?.icon ?? "heart.fill" }
}

/// Every title of a person, one list at a time, with favorites as one of the lists.
struct ProfileCollectionView: View {
  let userId: String
  let isOwnProfile: Bool

  @State private var strings = L10n.current
  @State private var filter: ProfileCollectionFilter = .watched
  @State private var lists: [ProfileCollectionFilter: [UserItemSummary]] = [:]
  @State private var hasError = false

  private let cache = CollectionCache.shared
  private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 3)

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      header

      if let items = lists[filter] {
        if items.isEmpty {
          emptyState
        } else {
          grid(items)
            .id(filter)
            .transition(.opacity)
        }
      } else if hasError {
        ProfileEmptyState(
          title: strings.somethingWentWrong,
          actionTitle: strings.tryAgain,
          action: { Task { await load(filter) } }
        )
      } else {
        skeleton
      }
    }
    .onAppear {
      guard isOwnProfile, lists[.watched] == nil,
        let cached = cache.getItems(userId: userId, status: UserItemStatus.watched.rawValue)
      else { return }
      lists[.watched] = cached
    }
    .task(id: filter) { await load(filter) }
    .onReceive(NotificationCenter.default.publisher(for: .languageChanged)) { _ in
      strings = L10n.current
    }
    .onReceive(NotificationCenter.default.publisher(for: .collectionCacheInvalidated)) { _ in
      guard isOwnProfile else { return }
      // The other lists reload when they are opened.
      lists = lists.filter { $0.key == filter }
      Task { await load(filter) }
    }
  }

  // MARK: - Header

  private var header: some View {
    HStack {
      Menu {
        Picker(strings.collection, selection: $filter.animation(.snap)) {
          ForEach(ProfileCollectionFilter.allCases, id: \.self) { option in
            Label(option.title(strings: strings), systemImage: option.icon).tag(option)
          }
        }
      } label: {
        ProfileMenuTitle(text: filter.title(strings: strings))
      }

      Spacer()

      if let count = lists[filter]?.count, count > 0 {
        Text("\(count)")
          .font(.app(.subheadline))
          .foregroundColor(.appMutedForegroundAdaptive)
          .contentTransition(.numericText())
      }
    }
    .padding(.horizontal, DetailMetrics.horizontalPadding)
  }

  // MARK: - States

  private func grid(_ items: [UserItemSummary]) -> some View {
    LazyVGrid(columns: columns, spacing: 12) {
      ForEach(items) { item in
        card(item)
          .transition(.scale(scale: 0.8).combined(with: .opacity))
      }
    }
    .padding(.horizontal, DetailMetrics.horizontalPadding)
  }

  private var skeleton: some View {
    LazyVGrid(columns: columns, spacing: 12) {
      ForEach(0..<6, id: \.self) { _ in
        RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.poster)
          .fill(Color.appBorderAdaptive)
          .aspectRatio(2 / 3, contentMode: .fit)
      }
    }
    .padding(.horizontal, DetailMetrics.horizontalPadding)
  }

  private var emptyState: some View {
    let subtitle: String = if filter == .favorites {
      isOwnProfile ? strings.favoritesEmptyOwn : strings.favoritesEmptyOther
    } else {
      isOwnProfile ? strings.collectionEmptyOwn : strings.collectionEmptyOther
    }
    return ProfileEmptyState(
      title: strings.collectionEmptyTitle,
      subtitle: subtitle,
      actionTitle: isOwnProfile ? strings.discover : nil,
      action: { NotificationCenter.default.post(name: .navigateToSearch, object: nil) }
    )
  }

  // MARK: - Card

  @ViewBuilder
  private func card(_ item: UserItemSummary) -> some View {
    let card = ProfileMediaCard(tmdbId: item.tmdbId, mediaType: item.mediaType)

    if isOwnProfile {
      card.contextMenu {
        menu(for: item)
      } preview: {
        CachedPosterPreview(tmdbId: item.tmdbId, mediaType: item.mediaType, width: 200)
      }
    } else {
      card
    }
  }

  @ViewBuilder
  private func menu(for item: UserItemSummary) -> some View {
    if let current = filter.status {
      ForEach(UserItemStatus.allCases, id: \.self) { status in
        Button {
          Task { await change(item, to: status) }
        } label: {
          Label(
            status.choiceName(strings: strings),
            systemImage: status == current ? "checkmark" : status.icon)
        }
        .disabled(status == current)
      }

      Divider()

      Button(role: .destructive) {
        Task { await remove(item) }
      } label: {
        Label(strings.removeFromCollection, systemImage: "trash")
      }
    } else {
      Button(role: .destructive) {
        Task { await removeFavorite(item) }
      } label: {
        Label(strings.removeFromFavorites, systemImage: "heart.slash")
      }
    }
  }

  // MARK: - Data

  private func load(_ filter: ProfileCollectionFilter) async {
    hasError = false
    do {
      let items: [UserItemSummary]
      if let status = filter.status {
        if isOwnProfile, let cached = cache.getItems(userId: userId, status: status.rawValue) {
          items = cached
        } else {
          items = try await UserItemService.shared.getAllUserItems(
            userId: userId, status: status.rawValue)
          if isOwnProfile { cache.setItems(items, userId: userId, status: status.rawValue) }
        }
      } else {
        items = try await FavoritesService.shared.getFavorites(userId: userId).map {
          UserItemSummary(id: $0.id, mediaType: $0.mediaType, tmdbId: $0.tmdbId)
        }
      }
      guard lists[filter] != items else { return }
      withAnimation(.soft) { lists[filter] = items }
    } catch {
      guard !Task.isCancelled, lists[filter] == nil else { return }
      hasError = true
    }
  }

  /// Takes the poster out at once and puts it back if the server refuses.
  private func takeOut(
    _ item: UserItemSummary, request: () async throws -> Void
  ) async -> Bool {
    let source = filter
    let before = lists[source]
    withAnimation(.soft) { lists[source]?.removeAll { $0.id == item.id } }
    do {
      try await request()
      Haptics.notification(.success)
      return true
    } catch {
      withAnimation(.soft) { lists[source] = before }
      ToastCenter.shared.showError()
      return false
    }
  }

  private func change(_ item: UserItemSummary, to status: UserItemStatus) async {
    let done = await takeOut(item) {
      _ = try await UserItemService.shared.upsertUserItem(
        tmdbId: item.tmdbId, mediaType: item.mediaType, status: status)
    }
    guard done else { return }
    AnalyticsService.shared.track(.mediaStatusChanged(
      tmdbId: item.tmdbId,
      mediaType: item.detailType,
      status: status.rawValue,
      source: "collection_context_menu"
    ))
    cache.invalidateCache()
  }

  private func remove(_ item: UserItemSummary) async {
    let done = await takeOut(item) {
      try await UserItemService.shared.deleteUserItem(
        id: item.id, tmdbId: item.tmdbId, mediaType: item.detailType)
    }
    guard done else { return }
    AnalyticsService.shared.track(.mediaStatusRemoved(
      tmdbId: item.tmdbId, mediaType: item.detailType))
    cache.invalidateCache()
  }

  private func removeFavorite(_ item: UserItemSummary) async {
    _ = await takeOut(item) {
      _ = try await FavoritesService.shared.toggleFavorite(
        tmdbId: item.tmdbId, mediaType: item.mediaType)
    }
  }
}

extension UserItemSummary {
  var detailType: String { mediaType == "MOVIE" ? "movie" : "tv" }
}

/// Poster that grows into the title page.
struct ProfileMediaCard: View {
  let tmdbId: Int
  let mediaType: String

  @State private var loaded: MovieDetails?

  private var details: MovieDetails? {
    loaded ?? PosterImageStore.shared.getDetails(tmdbId: tmdbId, mediaType: mediaType)
  }

  var body: some View {
    MediaLink(
      mediaId: tmdbId,
      mediaType: mediaType == "MOVIE" ? "movie" : "tv",
      title: details?.title ?? details?.name,
      backdropURL: details?.backdropURL,
      posterURL: details?.posterURL
    ) {
      ProfileItemCard(tmdbId: tmdbId, mediaType: mediaType) { loaded = $0 }
        .accessibilityLabel(details?.title ?? details?.name ?? "")
    }
  }
}

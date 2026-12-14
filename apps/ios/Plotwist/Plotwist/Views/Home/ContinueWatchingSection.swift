//
//  ContinueWatchingSection.swift
//  Plotwist
//

import SwiftUI

private enum ContinueMetrics {
  static let width: CGFloat = 318
  static let imageHeight: CGFloat = 179
  static let cornerRadius: CGFloat = 20
}

// MARK: - Section

/// What the user is in the middle of. Each series shows its next episode,
/// which can be checked off without leaving Home.
struct ContinueWatchingSection: View {
  let items: [SearchResult]
  let title: String

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text(title)
        .sectionTitleStyle()
        .foregroundColor(.appForegroundAdaptive)
        .padding(.horizontal, 24)

      ScrollView(.horizontal, showsIndicators: false) {
        HStack(alignment: .top, spacing: 14) {
          ForEach(items) { item in
            ContinueWatchingCard(item: item)
          }
        }
        .scrollTargetLayout()
        .padding(.horizontal, 24)
      }
      .scrollTargetBehavior(.viewAligned)
      .scrollClipDisabled()
    }
  }
}

// MARK: - Card

struct ContinueWatchingCard: View {
  let item: SearchResult

  @State private var state: NextEpisodeState?
  /// Shown checked for a moment before the next episode takes its place.
  @State private var justWatched = false
  @State private var isSaving = false

  private var isSeries: Bool { item.mediaType == "tv" }

  private var next: NextEpisode? {
    if case .next(let next) = state { return next }
    return nil
  }

  private var subtitle: String {
    guard isSeries else { return item.year ?? "" }
    switch state {
    case .next(let next): return "\(next.episode.code)\u{2002}·\u{2002}\(next.episode.name)"
    case .upToDate: return L10n.current.upToDate
    case nil: return " "
    }
  }

  private var progress: Double {
    guard let next else { return state == .upToDate ? 1 : 0 }
    let extra = justWatched ? 1.0 / Double(max(1, next.seasonEpisodes.count)) : 0
    return min(1, next.progress + extra)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      MediaLink(
        mediaId: item.id,
        mediaType: item.mediaType ?? "movie",
        title: item.displayTitle,
        backdropURL: item.hdBackdropURL ?? item.backdropURL,
        posterURL: item.imageURL,
        previewURL: imageURL,
        cornerRadius: ContinueMetrics.cornerRadius
      ) {
        image
      }

      HStack(spacing: 8) {
        VStack(alignment: .leading, spacing: 2) {
          Text(item.displayTitle)
            .font(.app(.headline, .medium))
            .foregroundColor(.appForegroundAdaptive)
          Text(subtitle)
            .font(.app(.subheadline))
            .foregroundColor(.appMutedForegroundAdaptive)
            .id(subtitle)
            .transition(
              .asymmetric(
                insertion: .move(edge: .bottom).combined(with: .opacity),
                removal: .move(edge: .top).combined(with: .opacity)))
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .clipped()

        if next != nil {
          WatchedCheck(isWatched: justWatched, size: 32, action: markNext)
            .padding(.trailing, -8)
            .transition(.scale.combined(with: .opacity))
        }
      }
    }
    .frame(width: ContinueMetrics.width)
    .onAppear {
      if state == nil { state = NextEpisodeService.shared.cached(seriesId: item.id) }
    }
    .task(id: item.id) { await reload() }
    .onReceive(NotificationCenter.default.publisher(for: .watchedEpisodesChanged)) { note in
      guard note.object as? Int == item.id, !isSaving else { return }
      Task { await reload() }
    }
    .onReceive(NotificationCenter.default.publisher(for: .languageChanged)) { _ in
      Task { await reload() }
    }
  }

  private var imageURL: URL? { next?.episode.stillURL ?? item.backdropURL }

  private var image: some View {
    Color.appBorderAdaptive
      .overlay {
        CachedAsyncImage(url: imageURL) { image in
          image
            .resizable()
            .aspectRatio(contentMode: .fill)
        } placeholder: {
          Color.appBorderAdaptive
        }
        .id(imageURL)
        .transition(.opacity)
      }
      .frame(width: ContinueMetrics.width, height: ContinueMetrics.imageHeight)
      .overlay(alignment: .bottom) {
        if isSeries && progress > 0 {
          progressBar
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: ContinueMetrics.cornerRadius))
      .posterBorder(cornerRadius: ContinueMetrics.cornerRadius)
  }

  private var progressBar: some View {
    GeometryReader { geometry in
      ZStack(alignment: .leading) {
        Capsule().fill(Color.white.opacity(0.35))
        Capsule().fill(Color.white)
          .frame(width: geometry.size.width * progress)
      }
    }
    .frame(height: 4)
    .padding(.horizontal, 16)
    .padding(.bottom, 14)
    .padding(.top, 32)
    .background(
      LinearGradient(
        colors: [.black.opacity(0), .black.opacity(0.45)], startPoint: .top, endPoint: .bottom)
    )
    .animation(.soft, value: progress)
    .accessibilityHidden(true)
  }

  // MARK: Actions

  private func reload() async {
    guard isSeries, AuthService.shared.isAuthenticated else { return }
    guard let loaded = try? await NextEpisodeService.shared.load(seriesId: item.id) else { return }
    guard loaded != state else { return }
    withAnimation(state == nil ? .easeOut(duration: 0.2) : .soft) {
      state = loaded
      justWatched = false
    }
  }

  private func markNext() {
    guard let next, !isSaving else { return }
    isSaving = true
    justWatched = true
    Haptics.impact(.medium)

    Task {
      do {
        async let pause: () = Task.sleep(for: .milliseconds(550))
        let saved = try await UserEpisodeService.shared.markAsWatched(
          tmdbId: item.id, episodes: [next.episode])
        // Long enough to see the check before the next episode comes in.
        try? await pause
        isSaving = false
        await reload()

        ToastCenter.shared.show(
          L10n.current.episodeWatchedToast.replacingOccurrences(of: "%@", with: next.episode.code),
          actionTitle: L10n.current.undo
        ) {
          undo(saved)
        }
      } catch {
        isSaving = false
        justWatched = false
        ToastCenter.shared.showError()
      }
    }
  }

  private func undo(_ saved: [UserEpisode]) {
    Task {
      do {
        try await UserEpisodeService.shared.unmarkAsWatched(
          ids: saved.map(\.id), tmdbId: item.id)
      } catch {
        ToastCenter.shared.showError()
      }
    }
  }
}

// MARK: - Skeleton

struct ContinueWatchingSkeleton: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.badge)
        .fill(Color.appBorderAdaptive)
        .frame(width: 190, height: 22)
      HStack(spacing: 14) {
        ForEach(0..<2, id: \.self) { _ in
          RoundedRectangle(cornerRadius: ContinueMetrics.cornerRadius)
            .fill(Color.appBorderAdaptive)
            .frame(width: ContinueMetrics.width, height: ContinueMetrics.imageHeight)
        }
      }
    }
    .padding(.horizontal, 24)
    .padding(.bottom, 54)
    .frame(maxWidth: UIScreen.main.bounds.width, alignment: .leading)
    .clipped()
  }
}

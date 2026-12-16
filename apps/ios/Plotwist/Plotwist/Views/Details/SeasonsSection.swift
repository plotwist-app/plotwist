//
//  SeasonsSection.swift
//  Plotwist
//

import SwiftUI

struct SeasonsSection: View {
  let seasons: [Season]
  let seriesId: Int
  let seriesName: String
  var backdropURL: URL? = nil

  @State private var watched: [UserEpisode] = []
  @Namespace private var posterTransition

  private let strings = L10n.current

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      if !seasons.isEmpty {
        // Title with navigation
        NavigationLink {
          SeasonsListView(
            seasons: seasons, seriesId: seriesId, seriesName: seriesName, backdropURL: backdropURL)
        } label: {
          HStack(spacing: 6) {
            DetailSectionTitle(text: strings.tabSeasons)

            Spacer()

            Image(systemName: "arrow.right")
              .font(.system(size: 13, weight: .medium))
              .foregroundColor(.appForegroundAdaptive)
              .frame(width: 32, height: 32)
              .background(Color.appInputFilled)
              .clipShape(Circle())
          }
          .padding(.horizontal, 24)
        }
        .buttonStyle(.plain)

        // Horizontal scroll of seasons (posters only)
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 12) {
            ForEach(seasons) { season in
              VStack(alignment: .leading, spacing: 10) {
                NavigationLink {
                  SeasonDetailView(
                    seriesId: seriesId, seriesName: seriesName, season: season,
                    allSeasons: seasons, backdropURL: backdropURL
                  )
                  .navigationTransition(.zoom(sourceID: season.id, in: posterTransition))
                } label: {
                  SeasonPosterCard(season: season)
                }
                .buttonStyle(DetailPressStyle())
                .matchedTransitionSource(id: season.id, in: posterTransition) { source in
                  source.clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.poster))
                }

                VStack(alignment: .leading, spacing: 2) {
                  Text(season.name)
                    .font(.app(.subheadline, .medium))
                    .foregroundColor(.appForegroundAdaptive)
                  Text(progress(of: season))
                    .font(.app(.footnote))
                    .foregroundColor(.appMutedForegroundAdaptive)
                }
                .lineLimit(1)
                .frame(width: 120, alignment: .leading)
              }
            }
          }
          .padding(.horizontal, 24)
          .padding(.vertical, 4)
        }
        .scrollClipDisabled()
      }
    }
    .task { await loadWatched() }
    .onReceive(NotificationCenter.default.publisher(for: .watchedEpisodesChanged)) { note in
      guard note.object as? Int == seriesId else { return }
      Task { await loadWatched() }
    }
  }

  private func progress(of season: Season) -> String {
    let count = watched.filter { $0.seasonNumber == season.seasonNumber }.count
    if count == 0 {
      guard season.episodeCount > 1 else { return season.year ?? "" }
      return strings.episodesCount.replacingOccurrences(of: "%d", with: "\(season.episodeCount)")
    }
    return strings.episodesWatchedCount
      .replacingOccurrences(of: "%d", with: "\(count)")
      .replacingOccurrences(of: "%total", with: "\(season.episodeCount)")
  }

  private func loadWatched() async {
    guard AuthService.shared.isAuthenticated,
      let loaded = try? await UserEpisodeService.shared.getWatchedEpisodes(tmdbId: seriesId)
    else { return }
    watched = loaded
  }
}

// MARK: - Season Poster Card
struct SeasonPosterCard: View {
  let season: Season

  var body: some View {
    CachedAsyncImage(url: season.posterURL) { image in
      image
        .resizable()
        .aspectRatio(contentMode: .fill)
    } placeholder: {
      RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.poster)
        .fill(Color.appBorderAdaptive)
        .overlay(
          VStack(spacing: 4) {
            Image(systemName: "photo")
              .font(.title2)
              .foregroundColor(.appMutedForegroundAdaptive)
            Text(season.name)
              .font(.app(.caption2))
              .foregroundColor(.appMutedForegroundAdaptive)
              .multilineTextAlignment(.center)
              .lineLimit(2)
              .padding(.horizontal, 4)
          }
        )
    }
    .frame(width: 120, height: 180)
    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.poster))
    .posterBorder()
    .posterShadow()
  }
}

// MARK: - Seasons Section Skeleton
struct SeasonsSectionSkeleton: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      RoundedRectangle(cornerRadius: 4)
        .fill(Color.appBorderAdaptive)
        .frame(width: 100, height: 20)
        .padding(.horizontal, 24)

      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 12) {
          ForEach(0..<4, id: \.self) { _ in
            RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.poster)
              .fill(Color.appBorderAdaptive)
              .frame(width: 120, height: 180)
          }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 4)
      }
      .scrollClipDisabled()
    }
  }
}

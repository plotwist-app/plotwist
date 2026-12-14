//
//  NextEpisodeSection.swift
//  Plotwist
//

import SwiftUI

/// The episode to watch next, on the series page.
struct NextEpisodeSection: View {
  let seriesId: Int
  let seasons: [Season]
  var backdropURL: URL? = nil
  let state: NextEpisodeState?
  let isJustWatched: Bool
  let onMarkWatched: (NextEpisode) -> Void

  @Namespace private var transition

  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      DetailSectionTitle(text: L10n.current.nextEpisode)

      if case .next(let next) = state {
        NavigationLink {
          EpisodeDetailView(
            seriesId: seriesId,
            seasonName: next.season.name,
            seasonPosterPath: next.season.posterPath,
            episode: next.episode,
            nextEpisode: next.episode(after: next.episode),
            previousEpisode: next.episode(before: next.episode),
            allEpisodes: next.seasonEpisodes,
            allSeasons: seasons,
            backdropURL: backdropURL
          )
          .navigationTransition(.zoom(sourceID: next.episode.id, in: transition))
        } label: {
          EpisodeRowView(
            episode: next.episode,
            isWatched: isJustWatched,
            onToggleWatched: { onMarkWatched(next) },
            showsCode: true,
            showsOverview: false,
            transition: transition
          )
        }
        .buttonStyle(DetailPressStyle())
        .id(next.episode.id)
        .transition(
          .asymmetric(
            insertion: .move(edge: .trailing).combined(with: .opacity),
            removal: .move(edge: .leading).combined(with: .opacity)))
      }
    }
    .padding(.horizontal, DetailMetrics.horizontalPadding)
  }
}

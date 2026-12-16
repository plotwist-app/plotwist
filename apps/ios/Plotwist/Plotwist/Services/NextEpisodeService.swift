//
//  NextEpisodeService.swift
//  Plotwist
//

import Foundation

/// The episode to watch next, with what its screen needs to open.
struct NextEpisode: Equatable {
  let episode: Episode
  let season: Season
  let seasonEpisodes: [Episode]
  let allSeasons: [Season]
  /// Watched episodes of this season.
  let watchedCount: Int

  var progress: Double {
    seasonEpisodes.isEmpty ? 0 : Double(watchedCount) / Double(seasonEpisodes.count)
  }

  func episode(after current: Episode) -> Episode? {
    neighbor(of: current, offset: 1)
  }

  func episode(before current: Episode) -> Episode? {
    neighbor(of: current, offset: -1)
  }

  private func neighbor(of current: Episode, offset: Int) -> Episode? {
    guard let index = seasonEpisodes.firstIndex(where: { $0.id == current.id }) else { return nil }
    let target = index + offset
    return seasonEpisodes.indices.contains(target) ? seasonEpisodes[target] : nil
  }

  static func == (lhs: NextEpisode, rhs: NextEpisode) -> Bool {
    lhs.episode.id == rhs.episode.id && lhs.watchedCount == rhs.watchedCount
  }
}

enum NextEpisodeState: Equatable {
  case next(NextEpisode)
  /// Everything that has aired is watched.
  case upToDate
}

@MainActor
final class NextEpisodeService {
  static let shared = NextEpisodeService()

  private var states: [Int: NextEpisodeState] = [:]
  private var seasons: [Int: [Season]] = [:]
  private var seasonDetails: [String: [Episode]] = [:]

  private init() {
    // Names come translated from TMDB; watched state belongs to one account.
    for name in [Notification.Name.languageChanged, .authChanged] {
      NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
        Task { @MainActor in NextEpisodeService.shared.clear() }
      }
    }
  }

  func cached(seriesId: Int) -> NextEpisodeState? { states[seriesId] }

  private func clear() {
    states = [:]
    seasons = [:]
    seasonDetails = [:]
  }

  func load(seriesId: Int, seasons known: [Season]? = nil) async throws -> NextEpisodeState {
    let allSeasons = try await loadSeasons(seriesId: seriesId, known: known)
    let watched = try await UserEpisodeService.shared.getWatchedEpisodes(tmdbId: seriesId)
      .filter { $0.seasonNumber > 0 }

    let state = try await findNext(seriesId: seriesId, seasons: allSeasons, watched: watched)
    states[seriesId] = state
    return state
  }

  /// First unwatched episode after the furthest one watched, so a skipped
  /// episode in the past never pulls the user back.
  private func findNext(seriesId: Int, seasons: [Season], watched: [UserEpisode]) async throws
    -> NextEpisodeState
  {
    let last = watched.max {
      ($0.seasonNumber, $0.episodeNumber) < ($1.seasonNumber, $1.episodeNumber)
    }
    let ordered = seasons.sorted { $0.seasonNumber < $1.seasonNumber }

    for season in ordered where season.seasonNumber >= (last?.seasonNumber ?? 0) {
      let episodes = try await loadEpisodes(seriesId: seriesId, season: season.seasonNumber)
      let seen = Set(
        watched.filter { $0.seasonNumber == season.seasonNumber }.map(\.episodeNumber))
      let isLastSeason = season.seasonNumber == last?.seasonNumber
      let candidate = episodes.first {
        !isLastSeason || $0.episodeNumber > (last?.episodeNumber ?? 0)
      }
      if let candidate {
        guard candidate.hasAired else { return .upToDate }
        return .next(
          NextEpisode(
            episode: candidate, season: season, seasonEpisodes: episodes, allSeasons: seasons,
            watchedCount: seen.count))
      }
    }
    return .upToDate
  }

  private func loadSeasons(seriesId: Int, known: [Season]?) async throws -> [Season] {
    if let known { seasons[seriesId] = known }
    if let cached = seasons[seriesId] { return cached }
    let details = try await TMDBService.shared.getTVSeriesDetails(
      id: seriesId, language: Language.current.rawValue)
    seasons[seriesId] = details.displaySeasons
    return details.displaySeasons
  }

  private func loadEpisodes(seriesId: Int, season: Int) async throws -> [Episode] {
    let key = "\(seriesId)-\(season)"
    if let cached = seasonDetails[key] { return cached }
    let details = try await TMDBService.shared.getSeasonDetails(
      seriesId: seriesId, seasonNumber: season, language: Language.current.rawValue)
    seasonDetails[key] = details.episodes
    return details.episodes
  }
}

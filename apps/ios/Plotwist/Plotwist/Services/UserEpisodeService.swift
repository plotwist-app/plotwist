//
//  UserEpisodeService.swift
//  Plotwist
//

import Foundation

// MARK: - User Episode Models
struct UserEpisode: Codable, Identifiable {
  let id: String
  let userId: String
  let tmdbId: Int
  let seasonNumber: Int
  let episodeNumber: Int
  let watchedAt: String
}

struct CreateUserEpisodeData: Codable {
  let tmdbId: Int
  let seasonNumber: Int
  let episodeNumber: Int
  let runtime: Int?
}

struct DeleteUserEpisodesData: Codable {
  let ids: [String]
}

// MARK: - User Episode Service
/// On the main actor because several cards load at once and share the caches below.
@MainActor
class UserEpisodeService {
  static let shared = UserEpisodeService()
  private init() {}

  // MARK: - Cache
  private var episodeCache: [String: [UserEpisode]] = [:]
  private let cacheDuration: TimeInterval = 300 // 5 minutes
  private var cacheTimestamps: [String: Date] = [:]

  private func cacheKey(tmdbId: Int) -> String {
    return "\(tmdbId)"
  }

  func invalidateCache(tmdbId: Int) {
    let key = cacheKey(tmdbId: tmdbId)
    episodeCache.removeValue(forKey: key)
    cacheTimestamps.removeValue(forKey: key)
  }

  // MARK: - Get Watched Episodes
  func getWatchedEpisodes(tmdbId: Int) async throws -> [UserEpisode] {
    let key = cacheKey(tmdbId: tmdbId)

    // Check cache
    if let cached = episodeCache[key],
       let timestamp = cacheTimestamps[key],
       Date().timeIntervalSince(timestamp) < cacheDuration {
      return cached
    }

    guard let url = URL(string: "\(API.baseURL)/user/episodes?tmdbId=\(tmdbId)"),
          let token = UserDefaults.standard.string(forKey: "token")
    else {
      throw UserEpisodeError.invalidURL
    }

    var request = URLRequest(url: url)
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

    let (data, response) = try await URLSession.shared.data(for: request)

    guard let http = response as? HTTPURLResponse else {
      throw UserEpisodeError.invalidResponse
    }

    // Empty array is valid when no episodes are watched
    if http.statusCode == 200 {
      let decoder = JSONDecoder()
      let episodes = try decoder.decode([UserEpisode].self, from: data)

      // Cache result
      episodeCache[key] = episodes
      cacheTimestamps[key] = Date()

      return episodes
    }

    throw UserEpisodeError.invalidResponse
  }

  // MARK: - Mark as Watched
  func markAsWatched(tmdbId: Int, seasonNumber: Int, episodeNumber: Int, runtime: Int? = nil)
    async throws -> UserEpisode
  {
    let saved = try await markAsWatched(
      tmdbId: tmdbId,
      data: [
        CreateUserEpisodeData(
          tmdbId: tmdbId, seasonNumber: seasonNumber, episodeNumber: episodeNumber, runtime: runtime)
      ])
    // The server skips episodes that were already marked.
    guard let episode = saved.first else { throw UserEpisodeError.alreadyExists }
    return episode
  }

  /// Marks several episodes in one request.
  @discardableResult
  func markAsWatched(tmdbId: Int, episodes: [Episode]) async throws -> [UserEpisode] {
    guard !episodes.isEmpty else { return [] }
    return try await markAsWatched(
      tmdbId: tmdbId,
      data: episodes.map {
        CreateUserEpisodeData(
          tmdbId: tmdbId, seasonNumber: $0.seasonNumber, episodeNumber: $0.episodeNumber,
          runtime: $0.runtime)
      })
  }

  private func markAsWatched(tmdbId: Int, data: [CreateUserEpisodeData]) async throws
    -> [UserEpisode]
  {
    let (body, status) = try await send("POST", body: JSONEncoder().encode(data))
    if status == 409 { throw UserEpisodeError.alreadyExists }
    guard status == 201 else { throw failure(status) }

    let saved = try JSONDecoder().decode([UserEpisode].self, from: body)
    for episode in saved {
      AnalyticsService.shared.track(
        .episodeCheckin(
          showId: tmdbId, season: episode.seasonNumber, episode: episode.episodeNumber))
    }

    invalidateCache(tmdbId: tmdbId)
    await startWatchingIfNeeded(tmdbId: tmdbId)
    await notifyChange(tmdbId: tmdbId)
    return saved
  }

  // MARK: - Unmark as Watched
  func unmarkAsWatched(id: String, tmdbId: Int) async throws {
    try await unmarkAsWatched(ids: [id], tmdbId: tmdbId)
  }

  func unmarkAsWatched(ids: [String], tmdbId: Int) async throws {
    guard !ids.isEmpty else { return }
    let (_, status) = try await send(
      "DELETE", body: JSONEncoder().encode(DeleteUserEpisodesData(ids: ids)))
    guard status == 204 else { throw failure(status) }

    invalidateCache(tmdbId: tmdbId)
    await notifyChange(tmdbId: tmdbId)
  }

  // MARK: - Helpers

  private func send(_ method: String, body: Data) async throws -> (Data, Int) {
    guard let url = URL(string: "\(API.baseURL)/user/episodes"),
      let token = UserDefaults.standard.string(forKey: "token")
    else {
      throw UserEpisodeError.invalidURL
    }

    var request = URLRequest(url: url)
    request.httpMethod = method
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = body

    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse else {
      throw UserEpisodeError.invalidResponse
    }
    return (data, http.statusCode)
  }

  private func failure(_ status: Int) -> UserEpisodeError {
    AnalyticsService.trackAPIError(endpoint: "/user/episodes", statusCode: status)
    return .invalidResponse
  }

  /// Watching an episode starts the series, unless the user already gave it a status.
  private func startWatchingIfNeeded(tmdbId: Int) async {
    do {
      let item = try await UserItemService.shared.getUserItem(
        tmdbId: tmdbId, mediaType: "TV_SHOW")
      guard item == nil || item?.statusEnum == .watchlist else { return }
      _ = try await UserItemService.shared.upsertUserItem(
        tmdbId: tmdbId, mediaType: "TV_SHOW", status: .watching)
    } catch {
      // Unknown status: leave it alone rather than overwrite it.
    }
  }

  @MainActor
  private func notifyChange(tmdbId: Int) {
    NotificationCenter.default.post(name: .watchedEpisodesChanged, object: tmdbId)
    NotificationCenter.default.post(name: .collectionCacheInvalidated, object: nil)
  }
}

extension Notification.Name {
  /// `object` is the TMDB id of the series.
  static let watchedEpisodesChanged = Notification.Name("watchedEpisodesChanged")
}

// MARK: - Error Types
enum UserEpisodeError: Error {
  case invalidURL
  case invalidResponse
  case alreadyExists
}

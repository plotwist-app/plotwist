//
//  TogetherService.swift
//  Plotwist
//
//  Rooms for picking a movie as a group. The backend is shared with the
//  Together web app, so friends without the app join through its link.
//

import Foundation

enum TogetherMood: String, Codable, CaseIterable {
  case any = "ANY"
  case comfort = "COMFORT"
  case fun = "FUN"
  case suspense = "SUSPENSE"

  /// TMDB genres that fit the mood, joined with "|" (any of them).
  var genres: String? {
    switch self {
    case .any: return nil
    case .comfort: return "16|10751|35|10749|14"
    case .fun: return "35"
    case .suspense: return "53|80|9648|27"
    }
  }
}

enum TogetherDecision: String, Codable {
  case like = "LIKE"
  case pass = "PASS"
  case maybe = "MAYBE"
}

struct TogetherRoom: Codable {
  let id: String
  let code: String
  let watchProviderIds: [Int]?
  let watchRegion: String
  let maxRuntime: Int?
  let mood: TogetherMood
  /// What the group wrote in their own words, and the movies Claude found for it.
  let prompt: String?
  let pickIds: [Int]?
}

/// What Claude understood from the group's own words.
struct TogetherReading: Codable {
  struct Pick: Codable, Identifiable, Equatable {
    let tmdbId: Int
    let title: String
    let posterPath: String?
    let releaseDate: String?
    /// References only: the whole group has seen it, so it stays out of the deck.
    var excluded: Bool? = nil

    var id: Int { tmdbId }
    var posterURL: URL? {
      posterPath.flatMap { URL(string: "https://image.tmdb.org/t/p/w342\($0)") }
    }
  }
  let chips: [String]
  let references: [Pick]
  let picks: [Pick]
  /// They asked for a series; Together only deals movies for now.
  var askedForSeries: Bool? = nil
}

struct TogetherParticipant: Codable, Identifiable, Equatable {
  let id: String
  let displayName: String
  let userId: String?

  var initial: String { String(displayName.prefix(1)).uppercased() }
}

struct TogetherSession: Codable {
  let room: TogetherRoom
  let participant: TogetherParticipant
  let participantToken: String
}

struct TogetherTaste: Codable {
  struct Want: Codable {
    let tmdbId: Int
    let participantIds: [String]
  }
  let seen: [Int]
  let wanted: [Want]
}

struct TogetherRoomState: Codable {
  struct Me: Codable { let id: String; let displayName: String }
  struct Swiped: Codable { let tmdbId: Int; let mediaType: String }

  let room: TogetherRoom
  let participants: [TogetherParticipant]
  let me: Me?
  let swipedIds: [Swiped]
  let taste: TogetherTaste?
}

struct TogetherMatch: Codable, Identifiable, Equatable {
  let tmdbId: Int
  let mediaType: String
  let title: String
  let posterPath: String?
  let voteAverage: Double?
  let releaseDate: String?
  let overview: String?
  let likeCount: Int
  let maybeCount: Int
  let interestCount: Int
  let matchPercent: Int
  /// Who said yes or maybe.
  var participantIds: [String]? = nil

  var id: Int { tmdbId }

  var posterURL: URL? {
    guard let posterPath else { return nil }
    return URL(string: "https://image.tmdb.org/t/p/w500\(posterPath)")
  }
}

private struct TogetherSwipeResponse: Codable {
  let match: TogetherMatch?
}

private struct TogetherMatchesResponse: Codable {
  let matches: [TogetherMatch]
}

enum TogetherError: Error {
  case invalidURL
  case notFound
  case full
  case failed
}

@MainActor
final class TogetherService {
  static let shared = TogetherService()
  private init() {}

  /// Where people without the app open an invite.
  static let webURL = "https://together.plotwist.app"

  func inviteURL(code: String) -> URL? {
    URL(string: "\(Self.webURL)/\(code)")
  }

  // MARK: - Tokens

  private func tokenKey(_ code: String) -> String { "together.token.\(code.uppercased())" }

  func token(for code: String) -> String? {
    UserDefaults.standard.string(forKey: tokenKey(code))
  }

  private func save(_ session: TogetherSession) {
    UserDefaults.standard.set(session.participantToken, forKey: tokenKey(session.room.code))
  }

  // MARK: - Requests

  func createRoom(
    displayName: String, providerIds: [Int], region: String, maxRuntime: Int?,
    mood: TogetherMood, reading: (prompt: String, picks: [Int])? = nil
  ) async throws -> TogetherSession {
    var body: [String: Any] = [
      "displayName": displayName,
      "watchProviderIds": providerIds,
      "watchRegion": region,
      "mood": mood.rawValue,
    ]
    if let maxRuntime { body["maxRuntime"] = maxRuntime }
    if let reading {
      body["prompt"] = reading.prompt
      body["pickIds"] = reading.picks
    }
    let session: TogetherSession = try await send(
      "POST", "/together/rooms", body: body, signedIn: true)
    save(session)
    return session
  }

  /// Turns "something with social critique, we already saw Parasite" into a deck.
  func interpret(_ text: String) async throws -> TogetherReading {
    try await send(
      "POST", "/together/interpret",
      body: ["text": text, "language": Language.current.rawValue])
  }

  func joinRoom(code: String, displayName: String) async throws -> TogetherSession {
    let session: TogetherSession = try await send(
      "POST", "/together/rooms/\(code.uppercased())/join", body: ["displayName": displayName],
      signedIn: true, roomToken: token(for: code))
    save(session)
    return session
  }

  func room(code: String) async throws -> TogetherRoomState {
    try await send("GET", "/together/rooms/\(code)", roomToken: token(for: code))
  }

  func vote(code: String, movie: SearchResult, decision: TogetherDecision) async throws
    -> TogetherMatch?
  {
    var body: [String: Any] = [
      "tmdbId": movie.id,
      "mediaType": "MOVIE",
      "decision": decision.rawValue,
      "title": movie.displayTitle,
    ]
    if let v = movie.posterPath { body["posterPath"] = v }
    if let v = movie.voteAverage { body["voteAverage"] = v }
    if let v = movie.releaseDate { body["releaseDate"] = v }
    if let v = movie.overview { body["overview"] = v }
    let result: TogetherSwipeResponse = try await send(
      "POST", "/together/rooms/\(code)/swipes", body: body, roomToken: token(for: code))
    return result.match
  }

  func matches(code: String) async throws -> [TogetherMatch] {
    let result: TogetherMatchesResponse = try await send(
      "GET", "/together/rooms/\(code)/matches", roomToken: token(for: code))
    return result.matches
  }

  private func send<T: Decodable>(
    _ method: String, _ path: String, body: [String: Any]? = nil, signedIn: Bool = false,
    roomToken: String? = nil
  ) async throws -> T {
    guard let url = URL(string: "\(API.baseURL)\(path)") else { throw TogetherError.invalidURL }
    var request = URLRequest(url: url)
    request.httpMethod = method
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    if let body {
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = try JSONSerialization.data(withJSONObject: body)
    }
    // Linking the seat to the account is what lets the room use its history.
    if signedIn, let jwt = UserDefaults.standard.string(forKey: "token") {
      request.setValue("Bearer \(jwt)", forHTTPHeaderField: "Authorization")
    }
    if let roomToken { request.setValue(roomToken, forHTTPHeaderField: "x-together-token") }

    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse else { throw TogetherError.failed }
    switch http.statusCode {
    case 200, 201: return try JSONDecoder().decode(T.self, from: data)
    case 404: throw TogetherError.notFound
    case 400: throw TogetherError.full
    default: throw TogetherError.failed
    }
  }
}

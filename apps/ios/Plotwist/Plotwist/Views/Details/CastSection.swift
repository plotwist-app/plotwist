//
//  CastSection.swift
//  Plotwist
//

import SwiftUI

struct CastSection: View {
  let mediaId: Int
  let mediaType: String
  var onContentLoaded: ((Bool) -> Void)?

  @State private var cast: [CastMember] = []
  @State private var keyCrew: [KeyCrewMember] = []
  @State private var isLoading = true
  @State private var hasLoaded = false
  @State private var isCrewExpanded = false

  private let collapsedCrewLimit = 3

  private static let highlightedJobs: Set<String> = [
    "Director", "Writer", "Screenplay", "Story",
    "Novel", "Director of Photography",
    "Original Music Composer", "Music", "Editor"
  ]

  private var hasContent: Bool {
    !cast.isEmpty || !keyCrew.isEmpty
  }

  private var visibleCrew: [KeyCrewMember] {
    isCrewExpanded ? keyCrew : Array(keyCrew.prefix(collapsedCrewLimit))
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      if isLoading {
        CastSectionSkeleton()
      } else if hasContent {
        DetailSectionTitle(text: L10n.current.tabCredits)
          .padding(.horizontal, DetailMetrics.horizontalPadding)

        if !cast.isEmpty {
          ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 12) {
              ForEach(cast.prefix(15)) { member in
                NavigationLink {
                  PersonDetailView(personId: member.id)
                } label: {
                  CastCard(member: member)
                }
                .buttonStyle(DetailPressStyle())
              }
            }
            .padding(.horizontal, DetailMetrics.horizontalPadding)
          }
        }

        if !keyCrew.isEmpty {
          VStack(spacing: 0) {
            ForEach(Array(visibleCrew.enumerated()), id: \.element.id) { index, member in
              NavigationLink {
                PersonDetailView(personId: member.id)
              } label: {
                CrewRow(
                  member: member,
                  showsRole: index == 0 || visibleCrew[index - 1].role != member.role)
              }
              .buttonStyle(DetailPressStyle())
              .transition(.opacity)
            }

            if keyCrew.count > collapsedCrewLimit && !isCrewExpanded {
              Button {
                withAnimation(.snap) { isCrewExpanded = true }
              } label: {
                DetailMoreLabel(
                  text: "\(L10n.current.showMore) (\(keyCrew.count - collapsedCrewLimit))")
              }
              .buttonStyle(DetailPressStyle())
              .padding(.top, 12)
            }
          }
          .padding(.horizontal, DetailMetrics.horizontalPadding)
        }
      }
    }
    .task {
      await loadCredits()
    }
  }

  // MARK: - Data Loading

  private func loadCredits() async {
    guard !hasLoaded else {
      isLoading = false
      onContentLoaded?(hasContent)
      return
    }

    isLoading = true

    do {
      let credits = try await TMDBService.shared.getCredits(
        id: mediaId,
        mediaType: mediaType,
        language: Language.current.rawValue
      )
      cast = credits.cast.sorted { ($0.order ?? 999) < ($1.order ?? 999) }
      keyCrew = Self.extractKeyCrew(credits.crew ?? [])
      isLoading = false
      hasLoaded = true
      onContentLoaded?(hasContent)
    } catch {
      cast = []
      keyCrew = []
      isLoading = false
      hasLoaded = true
      onContentLoaded?(false)
    }
  }

  // MARK: - Crew Extraction

  private static let jobPriority: [String: Int] = [
    "Director": 0,
    "Writer": 1, "Screenplay": 1, "Story": 1, "Novel": 1,
    "Director of Photography": 2,
    "Original Music Composer": 3, "Music": 3,
    "Editor": 4,
  ]

  private static func localizedJob(_ job: String) -> String {
    let strings = L10n.current
    switch job {
    case "Director": return strings.crewDirection
    case "Writer", "Screenplay", "Story", "Novel": return strings.crewWriting
    case "Director of Photography": return strings.crewPhotography
    case "Original Music Composer", "Music": return strings.crewMusic
    case "Editor": return strings.crewEditing
    default: return job
    }
  }

  private static func extractKeyCrew(_ crew: [CrewMember]) -> [KeyCrewMember] {
    var seen = Set<Int>()
    return crew
      .filter { member in
        guard let job = member.job, highlightedJobs.contains(job) else { return false }
        return seen.insert(member.id).inserted
      }
      .sorted { a, b in
        let pa = jobPriority[a.job ?? ""] ?? 99
        let pb = jobPriority[b.job ?? ""] ?? 99
        return pa < pb
      }
      .map { member in
        KeyCrewMember(
          id: member.id,
          name: member.name,
          role: localizedJob(member.job ?? ""),
          profileURL: member.profileURL
        )
      }
  }
}

// MARK: - Models

struct KeyCrewMember: Identifiable {
  let id: Int
  let name: String
  let role: String
  let profileURL: URL?
}

// MARK: - Cast Card

private struct CastCard: View {
  let member: CastMember

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      CachedAsyncImage(url: member.profileURL) { image in
        image
          .resizable()
          .aspectRatio(contentMode: .fill)
      } placeholder: {
        Color.appBorderAdaptive
          .overlay {
            Image(systemName: "person.fill")
              .font(.title2)
              .foregroundColor(.appMutedForegroundAdaptive)
          }
      }
      .frame(width: 104, height: 130)
      .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.input))

      VStack(alignment: .leading, spacing: 2) {
        Text(member.name)
          .font(.app(.subheadline, .medium))
          .foregroundColor(.appForegroundAdaptive)
        if let character = member.character, !character.isEmpty {
          Text(character)
            .font(.app(.footnote))
            .foregroundColor(.appMutedForegroundAdaptive)
        }
      }
      .lineLimit(2)
      .multilineTextAlignment(.leading)
    }
    .frame(width: 104, alignment: .leading)
  }
}

// MARK: - Crew Row

private struct CrewRow: View {
  let member: KeyCrewMember
  /// Consecutive people with the same role show it once.
  let showsRole: Bool

  var body: some View {
    HStack(spacing: 12) {
      Text(member.role)
        .foregroundColor(.appMutedForegroundAdaptive)
        .opacity(showsRole ? 1 : 0)
      Spacer()
      Text(member.name)
        .fontWeight(.medium)
        .foregroundColor(.appForegroundAdaptive)
    }
    .font(.app(.callout))
    .lineLimit(1)
    .frame(height: 44)
    .contentShape(Rectangle())
  }
}

// MARK: - Cast Section Skeleton

private struct CastSectionSkeleton: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.badge)
        .fill(Color.appBorderAdaptive)
        .frame(width: 100, height: 24)

      HStack(spacing: 12) {
        ForEach(0..<4, id: \.self) { _ in
          RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.input)
            .fill(Color.appBorderAdaptive)
            .frame(width: 104, height: 130)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .clipped()
    }
    .padding(.leading, DetailMetrics.horizontalPadding)
  }
}

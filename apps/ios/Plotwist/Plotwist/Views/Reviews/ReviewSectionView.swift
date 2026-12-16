//
//  ReviewSectionView.swift
//  Plotwist
//

import SwiftUI

struct ReviewSummary: Equatable {
  let average: Double
  let count: Int
}

// MARK: - Review Section
/// Reviews of a movie or series. Pass `seasonNumber` / `episodeNumber` to narrow it down.
struct ReviewSectionView: View {
  let mediaId: Int
  let mediaType: String
  var seasonNumber: Int? = nil
  var episodeNumber: Int? = nil
  let refreshId: UUID
  var mediaTitle: String? = nil
  var mediaPosterPath: String? = nil
  var mediaYear: String? = nil
  var onSummaryLoaded: ((ReviewSummary?) -> Void)?

  @State private var reviews: [ReviewListItem] = []
  @State private var isLoading = true
  @State private var hasLoaded = false

  private let reviewsCache = MediaReviewsCache.shared

  private var apiMediaType: String {
    mediaType == "movie" ? "MOVIE" : "TV_SHOW"
  }

  /// The cache and the full list screen only know whole titles.
  private var isWholeTitle: Bool {
    seasonNumber == nil && episodeNumber == nil
  }

  private var summary: ReviewSummary? {
    guard !reviews.isEmpty else { return nil }
    let total = reviews.reduce(0) { $0 + $1.rating }
    return ReviewSummary(average: total / Double(reviews.count), count: reviews.count)
  }

  private var reviewsWithText: [ReviewListItem] {
    reviews.filter { !$0.review.isEmpty }
  }

  var body: some View {
    Group {
      if isLoading {
        // Most seasons and episodes have none, so nothing is promised there.
        if isWholeTitle { ReviewSectionSkeleton() }
      } else if let summary {
        VStack(alignment: .leading, spacing: 20) {
          HStack(spacing: 8) {
            Image(systemName: "star.fill")
              .font(.system(size: 17))
              .foregroundColor(.appStarYellow)
            DetailSectionTitle(text: "\(DetailFormat.rating(summary.average))\u{2002}·\u{2002}\(summary.label)")
          }
          .padding(.horizontal, DetailMetrics.horizontalPadding)

          if !reviewsWithText.isEmpty {
            reviewsCarousel
          }

          if isWholeTitle && reviews.count >= 3 {
            NavigationLink {
              allReviews()
            } label: {
              DetailMoreLabel(text: L10n.current.seeAll)
            }
            .buttonStyle(DetailPressStyle())
            .padding(.horizontal, DetailMetrics.horizontalPadding)
          }
        }
      }
    }
    .onAppear { restoreFromCache() }
    .task {
      await loadReviews()
    }
    .onChange(of: refreshId) { _, _ in
      Task {
        await loadReviews(forceReload: true)
      }
    }
  }

  private var reviewsCarousel: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(alignment: .top, spacing: 24) {
        ForEach(Array(reviewsWithText.prefix(10).enumerated()), id: \.element.id) { index, review in
          if index > 0 {
            Rectangle()
              .fill(Color.appDividerAdaptive)
              .frame(width: 1)
          }

          Group {
            if isWholeTitle {
              NavigationLink {
                allReviews(highlighting: review.id)
              } label: {
                ReviewItemView(review: review, lineLimit: 3)
              }
              .buttonStyle(DetailPressStyle())
            } else {
              ReviewItemView(review: review, lineLimit: 3)
            }
          }
          .frame(width: 280)
        }
      }
      .fixedSize(horizontal: false, vertical: true)
      .padding(.horizontal, DetailMetrics.horizontalPadding)
    }
  }

  private func allReviews(highlighting id: String? = nil) -> AllReviewsView {
    AllReviewsView(
      mediaId: mediaId,
      mediaType: mediaType,
      mediaTitle: mediaTitle,
      mediaPosterPath: mediaPosterPath,
      mediaYear: mediaYear,
      highlightedReviewId: id
    )
  }

  // MARK: - Data

  private func restoreFromCache() {
    guard isWholeTitle,
      let cached = reviewsCache.get(mediaId: mediaId, mediaType: apiMediaType)
    else { return }
    reviews = cached
    isLoading = false
    hasLoaded = true
    onSummaryLoaded?(summary)
  }

  private func loadReviews(forceReload: Bool = false) async {
    guard !hasLoaded || forceReload else { return }

    do {
      let loaded = try await ReviewService.shared.getReviews(
        tmdbId: mediaId,
        mediaType: apiMediaType,
        seasonNumber: seasonNumber,
        episodeNumber: episodeNumber
      )
      withAnimation(.easeOut(duration: 0.25)) {
        reviews = loaded
        isLoading = false
      }
      if isWholeTitle {
        reviewsCache.set(mediaId: mediaId, mediaType: apiMediaType, reviews: loaded)
      }
    } catch {
      isLoading = false
    }
    hasLoaded = true
    onSummaryLoaded?(summary)
  }
}

extension ReviewSummary {
  /// "4 reviews", localized.
  var label: String {
    let word = count == 1 ? L10n.current.reviewSingular : L10n.current.tabReviews
    return "\(count) \(word.lowercased())"
  }
}

// MARK: - Skeleton
private struct ReviewSectionSkeleton: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.badge)
        .fill(Color.appBorderAdaptive)
        .frame(width: 170, height: 24)

      HStack(spacing: 10) {
        Circle()
          .fill(Color.appBorderAdaptive)
          .frame(width: 44, height: 44)
        RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.badge)
          .fill(Color.appBorderAdaptive)
          .frame(width: 110, height: 16)
      }

      RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.badge)
        .fill(Color.appBorderAdaptive)
        .frame(height: 60)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, DetailMetrics.horizontalPadding)
  }
}

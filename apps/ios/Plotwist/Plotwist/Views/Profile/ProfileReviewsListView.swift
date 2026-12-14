//
//  ProfileReviewsListView.swift
//  Plotwist
//

import SwiftUI

// MARK: - Reviews Cache
@MainActor
class ProfileReviewsCache {
  static let shared = ProfileReviewsCache()
  private init() {}
  
  private var cache: [String: CachedReviews] = [:]
  private let cacheDuration: TimeInterval = 300 // 5 minutes
  
  private struct CachedReviews {
    let reviews: [DetailedReview]
    let hasMore: Bool
    let currentPage: Int
    let timestamp: Date
  }
  
  func get(userId: String) -> (reviews: [DetailedReview], hasMore: Bool, currentPage: Int)? {
    guard let cached = cache[userId],
          Date().timeIntervalSince(cached.timestamp) < cacheDuration else {
      return nil
    }
    return (cached.reviews, cached.hasMore, cached.currentPage)
  }
  
  func set(userId: String, reviews: [DetailedReview], hasMore: Bool, currentPage: Int) {
    cache[userId] = CachedReviews(reviews: reviews, hasMore: hasMore, currentPage: currentPage, timestamp: Date())
  }
  
  func invalidate(userId: String) {
    cache.removeValue(forKey: userId)
  }
  
  func invalidateAll() {
    cache.removeAll()
  }
}

struct ProfileReviewsListView: View {
  let userId: String
  
  @State private var reviews: [DetailedReview]
  @State private var isLoading: Bool
  @State private var isLoadingMore = false
  @State private var hasError = false
  @State private var strings = L10n.current
  @State private var currentPage: Int
  @State private var hasMore: Bool
  @State private var reviewToShare: DetailedReview?
  
  private let pageSize = 20
  private let cache = ProfileReviewsCache.shared
  
  init(userId: String) {
    self.userId = userId
    let cache = ProfileReviewsCache.shared
    if let cached = cache.get(userId: userId) {
      _reviews = State(initialValue: cached.reviews)
      _isLoading = State(initialValue: false)
      _hasMore = State(initialValue: cached.hasMore)
      _currentPage = State(initialValue: cached.currentPage)
    } else {
      _reviews = State(initialValue: [])
      _isLoading = State(initialValue: true)
      _hasMore = State(initialValue: true)
      _currentPage = State(initialValue: 1)
    }
  }
  
  var body: some View {
    Group {
      if isLoading && reviews.isEmpty {
        VStack(spacing: 0) {
          ForEach(0..<4, id: \.self) { _ in ProfileReviewSkeletonItem() }
        }
      } else if reviews.isEmpty {
        if hasError {
          ProfileEmptyState(
            title: strings.somethingWentWrong,
            actionTitle: strings.tryAgain,
            action: { Task { await loadReviews() } }
          )
        } else {
          ProfileEmptyState(
            title: strings.profileNoReviewsTitle,
            subtitle: strings.profileNoReviewsSubtitle
          )
        }
      } else {
        LazyVStack(spacing: 0) {
          ForEach(reviews) { review in
            NavigationLink {
              AllReviewsView(
                mediaId: review.tmdbId,
                mediaType: review.mediaType == "MOVIE" ? "movie" : "tv",
                mediaTitle: review.title,
                mediaPosterPath: review.posterPath,
                highlightedReviewId: review.id
              )
            } label: {
              ProfileReviewItem(review: review, strings: strings)
            }
            .buttonStyle(DetailPressStyle())
            .contextMenu {
              Button {
                reviewToShare = review
              } label: {
                Label(strings.shareMyStats, systemImage: "square.and.arrow.up")
              }
            }
            .onAppear {
              if review.id == reviews.last?.id && hasMore && !isLoadingMore {
                Task { await loadMoreReviews() }
              }
            }
          }

          if isLoadingMore {
            ProgressView().padding(.vertical, 16)
          }
        }
      }
    }
    .padding(.top, -12)
    .task {
      await loadReviews()
    }
    .onReceive(NotificationCenter.default.publisher(for: .languageChanged)) { _ in
      strings = L10n.current
    }
    .sheet(item: $reviewToShare) { review in
      ShareReviewSheet(
        review: review.toReviewListItem(),
        mediaTitle: review.title,
        mediaPosterPath: review.posterPath,
        mediaYear: nil
      )
    }
  }
  
  private func loadReviews() async {
    // The cache is dropped after any change to a review, so a hit is always current.
    if let cached = cache.get(userId: userId) {
      reviews = cached.reviews
      hasMore = cached.hasMore
      currentPage = cached.currentPage
      isLoading = false
      return
    }

    hasError = false
    isLoading = true
    defer { isLoading = false }
    
    do {
      let response = try await ReviewService.shared.getUserDetailedReviews(
        userId: userId,
        page: 1,
        limit: pageSize
      )
      reviews = response.reviews
      currentPage = 1
      hasMore = response.pagination.hasMore
      cache.set(userId: userId, reviews: reviews, hasMore: hasMore, currentPage: currentPage)
    } catch {
      hasError = true
    }
  }
  
  private func loadMoreReviews() async {
    guard hasMore && !isLoadingMore else { return }
    
    isLoadingMore = true
    defer { isLoadingMore = false }
    
    let nextPage = currentPage + 1
    
    do {
      let response = try await ReviewService.shared.getUserDetailedReviews(
        userId: userId,
        page: nextPage,
        limit: pageSize
      )
      
      // Filter out duplicates
      let existingIds = Set(reviews.map { $0.id })
      let uniqueNewReviews = response.reviews.filter { !existingIds.contains($0.id) }
      
      reviews.append(contentsOf: uniqueNewReviews)
      currentPage = nextPage
      hasMore = response.pagination.hasMore
      cache.set(userId: userId, reviews: reviews, hasMore: hasMore, currentPage: currentPage)
    } catch {
      // Silently fail for pagination errors
      hasMore = false
    }
  }
}

// MARK: - Profile Review Item
struct ProfileReviewItem: View {
  let review: DetailedReview
  let strings: Strings

  /// "T1 E3", or only "T1" when the review is about the whole season.
  private var place: String? {
    guard review.mediaType == "TV_SHOW", let season = review.seasonNumber else { return nil }
    let full = strings.seasonEpisodeShort.replacingOccurrences(of: "%s", with: "\(season)")
    if let episode = review.episodeNumber {
      return full.replacingOccurrences(of: "%e", with: "\(episode)")
    }
    return full.components(separatedBy: " ").first
  }

  private var details: String {
    [place, DetailFormat.relative(review.createdAt)].compactMap { $0 }.joined(separator: " · ")
  }

  var body: some View {
    HStack(alignment: .top, spacing: 16) {
      CachedAsyncImage(url: review.posterURL) { image in
        image
          .resizable()
          .aspectRatio(contentMode: .fill)
      } placeholder: {
        Rectangle().fill(Color.appBorderAdaptive)
      }
      .frame(width: 72, height: 108)
      .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.input))

      VStack(alignment: .leading, spacing: 6) {
        Text(review.title)
          .font(.app(.body, .medium))
          .foregroundColor(.appForegroundAdaptive)
          .lineLimit(2)

        HStack(spacing: 6) {
          Image(systemName: "star.fill")
            .font(.system(size: 12))
            .foregroundColor(.appStarYellow)
          Text(DetailFormat.rating(review.rating))
            .font(.app(.subheadline, .medium))
            .foregroundColor(.appForegroundAdaptive)
          Text(details)
            .font(.app(.subheadline))
            .foregroundColor(.appMutedForegroundAdaptive)
            .lineLimit(1)
        }

        if review.hasSpoilers && !review.review.isEmpty {
          Text(strings.containSpoilers)
            .font(.app(.subheadline))
            .foregroundColor(.appMutedForegroundAdaptive)
        } else if !review.review.isEmpty {
          Text(review.review)
            .font(.app(.subheadline))
            .foregroundColor(.appForegroundAdaptive)
            .lineSpacing(3)
            .lineLimit(4)
        }
      }
      .multilineTextAlignment(.leading)
      .padding(.top, 6)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, DetailMetrics.horizontalPadding)
    .padding(.vertical, 12)
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
  }
}

// MARK: - Skeleton Item
struct ProfileReviewSkeletonItem: View {
  var body: some View {
    HStack(alignment: .top, spacing: 16) {
      RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.input)
        .frame(width: 72, height: 108)

      VStack(alignment: .leading, spacing: 10) {
        bar(width: 170, height: 16)
        bar(width: 110, height: 13)
        bar(width: nil, height: 13)
      }
      .padding(.top, 8)
    }
    .foregroundColor(.appBorderAdaptive)
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, DetailMetrics.horizontalPadding)
    .padding(.vertical, 12)
  }

  private func bar(width: CGFloat?, height: CGFloat) -> some View {
    RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.badge)
      .frame(width: width, height: height)
  }
}

#Preview {
  NavigationStack {
    ProfileReviewsListView(userId: "test-user-id")
  }
}

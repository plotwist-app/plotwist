//
//  ProfileTabView+DataLoading.swift
//  Plotwist
//

import SwiftUI

extension ProfileTabView {
  // MARK: - Cache Restore
  func restoreFromCache() {
    if let cachedUser = cache.user {
      user = cachedUser
    }
    if let cached = cache.getQuickStats() {
      numbers.movies = cached.moviesCount
      numbers.series = cached.seriesCount
      numbers.followers = cached.followersCount
      numbers.following = cached.followingCount
      numbers.reviews = cache.getReviewsCount() ?? 0
      isLoadingNumbers = false
    }
  }

  // MARK: - Load All Data
  func loadData() async {
    if cache.isDataAvailable {
      isInitialLoad = false
    }

    await loadUser()

    if let userId = user?.id {
      ProfilePrefetchService.shared.prefetchReviewsAndStats(userId: userId)
    }

    await loadNumbers()
    isInitialLoad = false
  }

  func refresh() async {
    ProfileReviewsCache.shared.invalidateAll()
    ProfileStatsCache.shared.invalidateAll()
    if let userId = user?.id {
      FavoritesService.shared.invalidateCache(userId: userId)
    }
    await loadUser(forceRefresh: true)
    // Also reloads the numbers and the open list.
    cache.invalidateCache()
  }

  // MARK: - Load User
  func loadUser(forceRefresh: Bool = false) async {
    if !forceRefresh, let cachedUser = cache.user {
      user = cachedUser
      return
    }

    do {
      let fetchedUser = try await AuthService.shared.getCurrentUser()
      // Preserve local avatar if there's a pending upload (placeholder URL)
      let localAvatar = user?.avatarUrl
      let isPending = localAvatar?.contains("avatar-pending") == true
      user = fetchedUser
      if isPending {
        user?.avatarUrl = localAvatar
      }
      cache.setUser(fetchedUser)
      AnalyticsService.shared.track(.profileViewed(userId: fetchedUser.id, isOwnProfile: true))
    } catch {
      // A failed refresh keeps the profile that is already on screen.
      print("Error loading user: \(error)")
    }
  }

  // MARK: - Load Numbers
  func loadNumbers(forceRefresh: Bool = false) async {
    guard let userId = user?.id else { return }

    var fresh = numbers
    if !forceRefresh, let cached = cache.getQuickStats() {
      fresh.movies = cached.moviesCount
      fresh.series = cached.seriesCount
      fresh.followers = cached.followersCount
      fresh.following = cached.followingCount
    } else if let stats = try? await UserStatsService.shared.getUserStats(userId: userId) {
      fresh.movies = stats.watchedMoviesCount
      fresh.series = stats.watchedSeriesCount
      fresh.followers = stats.followersCount
      fresh.following = stats.followingCount
      cache.setQuickStats(
        moviesCount: fresh.movies, seriesCount: fresh.series,
        followersCount: fresh.followers, followingCount: fresh.following)
    }

    if !forceRefresh, let cached = cache.getReviewsCount() {
      fresh.reviews = cached
    } else if let count = try? await ReviewService.shared.getUserReviewsCount(userId: userId) {
      fresh.reviews = count
      cache.setReviewsCount(count)
    }

    withAnimation(.soft) {
      numbers = fresh
      isLoadingNumbers = false
    }
  }
}

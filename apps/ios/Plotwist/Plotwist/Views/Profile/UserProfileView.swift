//
//  UserProfileView.swift
//  Plotwist
//

import SwiftUI

// MARK: - User Profile View (Public)
struct UserProfileView: View {
  let userId: String
  let initialUsername: String
  let initialAvatarUrl: String?

  @Environment(\.dismiss) private var dismiss
  @State private var user: User?
  @State private var isLoading = true
  @State private var strings = L10n.current
  @State private var numbers = ProfileNumbers()
  @State private var isLoadingNumbers = true
  @State private var selectedFollowerUser: FollowerUser?
  @ObservedObject private var themeManager = ThemeManager.shared

  private var isOwnProfile: Bool {
    CollectionCache.shared.user?.id == userId
  }

  var body: some View {
    ZStack {
      Color.appBackgroundAdaptive.ignoresSafeArea()

      if let user {
        profile(user)
      } else {
        Group {
          if isLoading {
            ProgressView()
          } else {
            ProfileEmptyState(
              title: strings.couldNotLoadProfile,
              actionTitle: strings.tryAgain,
              action: { Task { await loadData() } }
            )
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .topLeading) {
          backButton.padding(.horizontal, 22)
        }
      }
    }
    .navigationBarHidden(true)
    .preferredColorScheme(themeManager.current.colorScheme)
    .navigationDestination(item: $selectedFollowerUser) { follower in
      UserProfileView(
        userId: follower.id,
        initialUsername: follower.username,
        initialAvatarUrl: follower.avatarUrl
      )
    }
    .task { await loadData() }
    .onReceive(NotificationCenter.default.publisher(for: .languageChanged)) { _ in
      strings = L10n.current
    }
  }

  private var backButton: some View {
    Button { dismiss() } label: {
      ProfileBarIcon(systemName: "chevron.left")
    }
    .buttonStyle(DetailPressStyle())
  }

  private func profile(_ user: User) -> some View {
    ProfilePage(
      user: user,
      isPro: user.isPro,
      isOwnProfile: isOwnProfile,
      numbers: $numbers,
      isLoadingNumbers: isLoadingNumbers,
      strings: strings,
      onUserSelected: { selectedFollowerUser = $0 },
      onRefresh: {
        ProfileReviewsCache.shared.invalidate(userId: userId)
        ProfileStatsCache.shared.invalidate(userId: userId)
        FavoritesService.shared.invalidateCache(userId: userId)
        await loadData()
      },
      barLeading: { backButton },
      barTrailing: { EmptyView() },
      actions: {
        if AuthService.shared.isAuthenticated && !isOwnProfile {
          FollowButton(userId: user.id, followersCount: $numbers.followers)
            .padding(.top, 8)
            .padding(.bottom, 8)
        }
      }
    )
  }

  // MARK: - Data Loading
  private func loadData() async {
    isLoading = true
    defer { isLoading = false }

    do {
      user = try await AuthService.shared.getUserById(userId)
    } catch {
      print("Error loading user profile: \(error)")
      return
    }

    async let statsTask = try? UserStatsService.shared.getUserStats(userId: userId)
    async let reviewsTask = try? ReviewService.shared.getUserReviewsCount(userId: userId)
    let (stats, reviews) = await (statsTask, reviewsTask)

    var fresh = numbers
    if let stats {
      fresh.movies = stats.watchedMoviesCount
      fresh.series = stats.watchedSeriesCount
      fresh.followers = stats.followersCount
      fresh.following = stats.followingCount
    }
    if let reviews { fresh.reviews = reviews }
    withAnimation(.soft) {
      numbers = fresh
      isLoadingNumbers = false
    }
  }
}

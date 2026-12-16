//
//  ProfileTabView.swift
//  Plotwist
//

import SwiftUI

// MARK: - Profile Tab View
struct ProfileTabView: View {
  @State var user: User?
  @State var isInitialLoad = true
  @State var strings = L10n.current
  @State var numbers = ProfileNumbers()
  @State var isLoadingNumbers = true
  @State var hasAppeared = false
  @State private var selectedFollowerUser: FollowerUser?
  @State var isGuestMode = !AuthService.shared.isAuthenticated && UserDefaults.standard.bool(forKey: "isGuestMode")
  @ObservedObject private var subscriptionService = SubscriptionService.shared

  let cache = CollectionCache.shared

  private var showLoading: Bool {
    isInitialLoad && cache.shouldShowSkeleton && user == nil && !isGuestMode
  }

  var body: some View {
    NavigationStack {
      ZStack {
        Color.appBackgroundAdaptive.ignoresSafeArea()
        mainContentView
      }
      .onAppear {
        if !hasAppeared {
          hasAppeared = true
          if !isGuestMode {
            restoreFromCache()
          }
        }
      }
      .task(id: isGuestMode) {
        if !isGuestMode {
          await loadData()
        }
      }
      .modifier(ProfileNotificationModifier(
        onLanguageChanged: {
          strings = L10n.current
        },
        onProfileUpdated: { notification in
          if let avatarUrl = notification.userInfo?["avatarUrl"] as? String {
            user?.avatarUrl = avatarUrl
          }
          Task { await loadUser(forceRefresh: true) }
        },
        onCollectionCacheInvalidated: {
          ProfileStatsCache.shared.invalidateAll()
          Task { await loadNumbers(forceRefresh: true) }
        },
        onAuthChanged: {
          isGuestMode = !AuthService.shared.isAuthenticated && UserDefaults.standard.bool(forKey: "isGuestMode")
          if AuthService.shared.isAuthenticated {
            Task { await loadData() }
          } else {
            user = nil
            numbers = ProfileNumbers()
            isLoadingNumbers = true
            isInitialLoad = true
          }
        },
        onSubscriptionChanged: {
          Task { await loadUser(forceRefresh: true) }
        }
      ))
      .navigationBarHidden(true)
      .navigationDestination(item: $selectedFollowerUser) { follower in
        UserProfileView(
          userId: follower.id,
          initialUsername: follower.username,
          initialAvatarUrl: follower.avatarUrl
        )
      }
    }
  }

  // Type-erased conditional content to reduce generic type nesting depth.
  // Without AnyView, the body produces deeply nested _ConditionalContent types
  // that cause a stack overflow in Swift runtime type metadata resolution on device.
  private var mainContentView: AnyView {
    if isGuestMode {
      AnyView(guestModeView)
    } else if showLoading {
      AnyView(loadingView)
    } else if let user {
      AnyView(profileContentView(user: user))
    } else {
      AnyView(errorView)
    }
  }

  // MARK: - Loading View
  private var loadingView: some View {
    VStack {
      Spacer()
      ProgressView()
      Spacer()
    }
  }

  // MARK: - Guest Mode View
  private var guestModeView: some View {
    VStack(spacing: 24) {
      Spacer()

      Image(systemName: "person.crop.circle")
        .font(.system(size: 64))
        .foregroundColor(.appMutedForegroundAdaptive)

      VStack(spacing: 8) {
        Text(strings.signInToAccessProfile)
          .font(.app(.title3, .medium))
          .foregroundColor(.appForegroundAdaptive)
          .multilineTextAlignment(.center)

        Text(strings.signInToAccessProfileDescription)
          .font(.app(.subheadline))
          .foregroundColor(.appMutedForegroundAdaptive)
          .multilineTextAlignment(.center)
          .padding(.horizontal, 32)
      }

      Button {
        UserDefaults.standard.set(false, forKey: "isGuestMode")
        NotificationCenter.default.post(name: .authChanged, object: nil)
      } label: {
        Text(strings.accessButton)
          .font(.app(size: 16, weight: .medium))
          .foregroundColor(.appBackgroundAdaptive)
          .frame(maxWidth: .infinity)
          .frame(height: 52)
          .background(Color.appForegroundAdaptive)
          .cornerRadius(12)
      }
      .padding(.horizontal, 24)
      .frame(maxWidth: 400)

      Spacer()
    }
  }

  // MARK: - Error View
  private var errorView: some View {
    VStack(spacing: 16) {
      Spacer()
      ProfileEmptyState(
        title: strings.couldNotLoadProfile,
        actionTitle: strings.tryAgain,
        action: { Task { await loadData() } }
      )

      #if DEBUG
      Button {
        AuthService.shared.signOut()
      } label: {
        Text("Logout")
          .font(.app(.subheadline, .medium))
          .foregroundColor(.appDestructive)
      }
      .padding(.top, 8)
      #endif

      Spacer()
    }
  }

  // MARK: - Profile Content View
  private func profileContentView(user: User) -> some View {
    ProfilePage(
      user: user,
      isPro: user.isPro || subscriptionService.isPro,
      isOwnProfile: true,
      numbers: $numbers,
      isLoadingNumbers: isLoadingNumbers,
      strings: strings,
      largeTitle: strings.profile,
      onUserSelected: { selectedFollowerUser = $0 },
      onRefresh: refresh,
      barLeading: { EmptyView() },
      barTrailing: {
        NavigationLink(destination: EditProfileView(user: user)) {
          ProfileBarIcon(systemName: "gearshape")
        }
        .buttonStyle(DetailPressStyle())
        .accessibilityLabel(strings.settings)
      },
      actions: { EmptyView() }
    )
  }
}

// MARK: - Notification Handler Modifier
private struct ProfileNotificationModifier: ViewModifier {
  let onLanguageChanged: () -> Void
  let onProfileUpdated: (Notification) -> Void
  let onCollectionCacheInvalidated: () -> Void
  let onAuthChanged: () -> Void
  let onSubscriptionChanged: () -> Void

  func body(content: Content) -> some View {
    content
      .onReceive(NotificationCenter.default.publisher(for: .languageChanged)) { _ in onLanguageChanged() }
      .onReceive(NotificationCenter.default.publisher(for: .profileUpdated)) { onProfileUpdated($0) }
      .onReceive(NotificationCenter.default.publisher(for: .collectionCacheInvalidated)) { _ in onCollectionCacheInvalidated() }
      .onReceive(NotificationCenter.default.publisher(for: .authChanged)) { _ in onAuthChanged() }
      .onReceive(NotificationCenter.default.publisher(for: .subscriptionChanged)) { _ in onSubscriptionChanged() }
  }
}

#Preview {
  ProfileTabView()
}

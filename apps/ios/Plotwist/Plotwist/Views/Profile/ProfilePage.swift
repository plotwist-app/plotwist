//
//  ProfilePage.swift
//  Plotwist
//

import SwiftUI

struct ProfileNumbers: Equatable {
  var movies = 0
  var series = 0
  var reviews = 0
  var followers = 0
  var following = 0
}

/// Layout shared by the own profile and the profile of other people.
struct ProfilePage<BarLeading: View, BarTrailing: View, Actions: View>: View {
  let user: User
  let isPro: Bool
  let isOwnProfile: Bool
  @Binding var numbers: ProfileNumbers
  let isLoadingNumbers: Bool
  let strings: Strings
  let onUserSelected: (FollowerUser) -> Void
  let onRefresh: () async -> Void
  @ViewBuilder let barLeading: () -> BarLeading
  @ViewBuilder let barTrailing: () -> BarTrailing
  @ViewBuilder let actions: () -> Actions

  @ObservedObject private var themeManager = ThemeManager.shared
  @State private var selectedTab: ProfileMainTab = .collection
  @State private var followList: FollowListVariant?
  @State private var infoHeight: CGFloat = 0
  @State private var pageHeight: CGFloat = 0
  @State private var showsBarTitle = false
  @State private var isPinned = false
  @State private var refreshCount = 0

  private let contentAnchor = "profileContent"
  private let avatarSize: CGFloat = 96

  private var name: String {
    if let displayName = user.displayName, !displayName.isEmpty { return displayName }
    return user.username
  }

  var body: some View {
    ScrollViewReader { proxy in
      ScrollView(showsIndicators: false) {
        LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
          info
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { infoHeight = $0 }

          Section {
            tabContent
              .padding(.top, 24)
              .padding(.bottom, 100)
              // A short tab must not pull the page down when it replaces a long one.
              .frame(maxWidth: .infinity, minHeight: pageHeight, alignment: .top)
              .id("\(selectedTab)-\(refreshCount)")
              // The old tab leaves before the new one arrives, so they never overlap.
              .transition(.asymmetric(
                insertion: .opacity.animation(.easeOut(duration: 0.25).delay(0.1)),
                removal: .opacity.animation(.easeOut(duration: 0.1))
              ))
          } header: {
            UnderlineTabBar(selectedTab: $selectedTab) {
              Haptics.selection()
              guard isPinned else { return }
              withAnimation(.snap) { proxy.scrollTo(contentAnchor, anchor: .top) }
            }
            .background(Color.appBackgroundAdaptive)
          }
          .id(contentAnchor)
        }
      }
      .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { pageHeight = $0 }
      .onScrollGeometryChange(for: CGFloat.self) { scroll in
        scroll.contentOffset.y + scroll.contentInsets.top
      } action: { _, offset in
        let isPast = offset > avatarSize + 40
        if isPast != showsBarTitle { withAnimation(.snap) { showsBarTitle = isPast } }
        isPinned = infoHeight > 0 && offset >= infoHeight
      }
      .refreshable {
        await onRefresh()
        refreshCount += 1
      }
    }
    .safeAreaInset(edge: .top, spacing: 0) { bar }
    .sheet(item: $followList) { variant in
      FollowersListView(
        userId: user.id,
        variant: variant,
        count: variant == .followers ? numbers.followers : numbers.following,
        isOwnProfile: isOwnProfile,
        onUserSelected: onUserSelected
      )
      .floatingSheetPresentation(detents: [.medium, .large])
      .preferredColorScheme(themeManager.current.colorScheme)
    }
  }

  // MARK: - Bar

  private var bar: some View {
    HStack(spacing: 12) {
      barLeading()
      Spacer(minLength: 0)
      barTrailing()
    }
    .frame(height: DetailMetrics.topBarHeight)
    .overlay {
      if showsBarTitle {
        HStack(spacing: 8) {
          ProfileAvatar(avatarURL: user.avatarImageURL, username: user.username, size: 28)
          Text(name)
            .font(.app(.headline, .medium))
            .foregroundColor(.appForegroundAdaptive)
            .lineLimit(1)
        }
        .padding(.horizontal, 56)
        .transition(.opacity.combined(with: .offset(y: 8)))
      }
    }
    .padding(.horizontal, 22)
    .background(Color.appBackgroundAdaptive)
  }

  // MARK: - Info

  private var info: some View {
    VStack(spacing: 0) {
      ProfileAvatar(avatarURL: user.avatarImageURL, username: user.username, size: avatarSize)
        .padding(.bottom, 16)

      HStack(spacing: 8) {
        Text(name)
          .pageTitleStyle()
          .foregroundColor(.appForegroundAdaptive)
          .multilineTextAlignment(.center)
          .accessibilityAddTraits(.isHeader)
        if isPro { ProBadge() }
      }

      Text("@\(user.username)")
        .font(.app(.subheadline))
        .foregroundColor(.appMutedForegroundAdaptive)
        .padding(.top, 4)

      if let biography = user.biography, !biography.isEmpty {
        Text(biography)
          .font(.app(.body))
          .foregroundColor(.appForegroundAdaptive)
          .lineSpacing(4)
          .multilineTextAlignment(.center)
          .frame(maxWidth: 300)
          .padding(.top, 14)
      }

      HStack(spacing: 4) {
        followButton(.followers, count: numbers.followers, label: strings.followersLabel)
        followButton(.following, count: numbers.following, label: strings.followingLabel)
      }
      .padding(.top, 6)

      actions()

      HStack(alignment: .top, spacing: 0) {
        number(numbers.movies, label: strings.movies)
        number(numbers.series, label: strings.series)
        number(numbers.reviews, label: strings.reviews)
      }
      .padding(.top, 18)
      .padding(.bottom, 20)
    }
    .padding(.horizontal, DetailMetrics.horizontalPadding)
    .frame(maxWidth: .infinity)
  }

  private func followButton(_ variant: FollowListVariant, count: Int, label: String) -> some View {
    Button { followList = variant } label: {
      HStack(spacing: 5) {
        Text("\(count)")
          .font(.app(.subheadline, .medium))
          .foregroundColor(.appForegroundAdaptive)
          .contentTransition(.numericText())
        Text(label)
          .font(.app(.subheadline))
          .foregroundColor(.appMutedForegroundAdaptive)
      }
      .padding(.horizontal, 8)
      .frame(minHeight: 44)
      .contentShape(Rectangle())
    }
    .buttonStyle(DetailPressStyle())
    .redacted(reason: isLoadingNumbers ? .placeholder : [])
  }

  private func number(_ value: Int, label: String) -> some View {
    VStack(spacing: 2) {
      Text("\(value)")
        .font(.app(.title2, .medium))
        .foregroundColor(.appForegroundAdaptive)
        .contentTransition(.numericText())
      Text(label)
        .font(.app(.footnote))
        .foregroundColor(.appMutedForegroundAdaptive)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
    .frame(maxWidth: .infinity)
    .redacted(reason: isLoadingNumbers ? .placeholder : [])
    .accessibilityElement(children: .combine)
  }

  // MARK: - Tabs

  @ViewBuilder
  private var tabContent: some View {
    switch selectedTab {
    case .collection:
      ProfileCollectionView(userId: user.id, isOwnProfile: isOwnProfile)
    case .reviews:
      ProfileReviewsListView(userId: user.id)
    case .stats:
      ProfileStatsView(userId: user.id, isPro: isPro, isOwnProfile: isOwnProfile)
    }
  }
}

/// Round button of the profile and settings bars.
struct ProfileBarIcon: View {
  let systemName: String

  var body: some View {
    Image(systemName: systemName)
      .font(.system(size: 16, weight: .medium))
      .foregroundColor(.appForegroundAdaptive)
      .frame(width: 40, height: 40)
      .background(Color.appInputFilled, in: Circle())
      .frame(width: 44, height: 44)
      .contentShape(Rectangle())
  }
}

/// Section title that opens a menu of alternatives.
struct ProfileMenuTitle: View {
  let text: String

  var body: some View {
    HStack(spacing: 6) {
      Text(text)
        .sectionTitleStyle()
        .lineLimit(1)
      Image(systemName: "chevron.down")
        .font(.system(size: 13, weight: .semibold))
    }
    .foregroundColor(.appForegroundAdaptive)
    .frame(minHeight: 44)
    .contentShape(Rectangle())
  }
}

/// Short message for a list that has nothing to show.
struct ProfileEmptyState: View {
  let title: String
  var subtitle: String?
  var actionTitle: String?
  var action: (() -> Void)?

  var body: some View {
    VStack(spacing: 6) {
      Text(title)
        .sectionTitleStyle()
        .foregroundColor(.appForegroundAdaptive)
      if let subtitle {
        Text(subtitle)
          .font(.app(.subheadline))
          .foregroundColor(.appMutedForegroundAdaptive)
          .lineSpacing(3)
          .frame(maxWidth: 290)
      }
      if let actionTitle, let action {
        Button(action: action) {
          DetailMoreLabel(text: actionTitle)
            .frame(maxWidth: 220)
        }
        .buttonStyle(DetailPressStyle())
        .padding(.top, 14)
      }
    }
    .multilineTextAlignment(.center)
    .frame(maxWidth: .infinity)
    .padding(.horizontal, DetailMetrics.horizontalPadding)
    .padding(.top, 48)
  }
}

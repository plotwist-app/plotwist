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
  var largeTitle: String?
  let onUserSelected: (FollowerUser) -> Void
  let onRefresh: () async -> Void
  @ViewBuilder let barLeading: () -> BarLeading
  @ViewBuilder let barTrailing: () -> BarTrailing
  @ViewBuilder let actions: () -> Actions

  @ObservedObject private var themeManager = ThemeManager.shared
  @State private var followList: FollowListVariant?
  @State private var showsBarTitle = false
  @State private var refreshCount = 0
  @State private var preview = ProfileOverview()

  private let avatarSize: CGFloat = 96

  private var name: String {
    if let displayName = user.displayName, !displayName.isEmpty { return displayName }
    return user.username
  }

  var body: some View {
    ScrollView(showsIndicators: false) {
      VStack(alignment: .leading, spacing: 12) {
        identityCard

        if let biography = user.biography, !biography.isEmpty {
          Text(biography)
            .font(.app(.body))
            .foregroundColor(.appForegroundAdaptive)
            .lineSpacing(4)
            .padding(.horizontal, 4)
            .padding(.top, 4)
        }

        actions()

        HStack(spacing: 12) {
          tile(.collection) { CollectionTileArt(items: preview.posters) }
          tile(.reviews) { RatingTileArt(average: preview.averageRating, count: numbers.reviews) }
        }
        .padding(.top, 4)

        statsTile

        VStack(spacing: 0) {
          followRow(.followers, count: numbers.followers, label: strings.followersLabel)
          Hairline()
          followRow(.following, count: numbers.following, label: strings.followingLabel)
        }
        .padding(.top, 8)
      }
      .padding(.horizontal, DetailMetrics.horizontalPadding)
      .padding(.top, 8)
      .padding(.bottom, 120)
    }
    .onScrollGeometryChange(for: CGFloat.self) { scroll in
      scroll.contentOffset.y + scroll.contentInsets.top
    } action: { _, offset in
      let isPast = offset > avatarSize + 60
      if isPast != showsBarTitle { withAnimation(.snap) { showsBarTitle = isPast } }
    }
    .refreshable {
      await onRefresh()
      refreshCount += 1
    }
    .safeAreaInset(edge: .top, spacing: 0) { bar }
    .task(id: refreshCount) { await loadOverview() }
    .onReceive(NotificationCenter.default.publisher(for: .collectionCacheInvalidated)) { _ in
      guard isOwnProfile else { return }
      refreshCount += 1
    }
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
      if let largeTitle {
        Text(largeTitle)
          .pageTitleStyle()
          .foregroundColor(.appForegroundAdaptive)
          .accessibilityAddTraits(.isHeader)
          .opacity(showsBarTitle ? 0 : 1)
      }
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

  // MARK: - Identity card

  private var identityCard: some View {
    HStack(spacing: 20) {
      VStack(spacing: 10) {
        ProfileAvatar(avatarURL: user.avatarImageURL, username: user.username, size: avatarSize)
        VStack(spacing: 2) {
          Text(name)
            .font(.app(.title2, .medium))
            .tracking(-0.4)
            .foregroundColor(.appForegroundAdaptive)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
          Text("@\(user.username)")
            .font(.app(.footnote))
            .foregroundColor(.appMutedForegroundAdaptive)
            .lineLimit(1)
          if isPro { ProBadge().padding(.top, 4) }
        }
      }
      .frame(maxWidth: .infinity)

      VStack(alignment: .leading, spacing: 0) {
        number(numbers.movies, label: strings.movies)
        Hairline()
        number(numbers.series, label: strings.series)
        Hairline()
        number(numbers.reviews, label: strings.reviews)
      }
      .frame(width: 120)
    }
    .padding(.vertical, 24)
    .padding(.horizontal, 20)
    .profileCard(radius: DetailMetrics.cardRadius)
  }

  private func number(_ value: Int, label: String) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      Text("\(value)")
        .font(.app(.title3, .medium))
        .foregroundColor(.appForegroundAdaptive)
        .contentTransition(.numericText())
      Text(label)
        .font(.app(.caption, .medium))
        .foregroundColor(.appForegroundAdaptive)
        .lineLimit(1)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.vertical, 10)
    .redacted(reason: isLoadingNumbers ? .placeholder : [])
    .accessibilityElement(children: .combine)
  }

  // MARK: - Tiles

  private func tile<Art: View>(_ section: ProfileMainTab, @ViewBuilder art: () -> Art) -> some View {
    NavigationLink {
      destination(section)
    } label: {
      VStack(spacing: 14) {
        art()
          .frame(height: 86)
        Text(section.title)
          .font(.app(.callout, .medium))
          .foregroundColor(.appForegroundAdaptive)
      }
      .frame(maxWidth: .infinity)
      .padding(.top, 22)
      .padding(.bottom, 18)
      .profileCard(radius: 24)
    }
    .buttonStyle(DetailPressStyle())
  }

  private var statsTile: some View {
    NavigationLink {
      destination(.stats)
    } label: {
      HStack(spacing: 16) {
        StatsTileBars(values: preview.monthlyHours)
          .frame(width: 72, height: 44)
        VStack(alignment: .leading, spacing: 2) {
          Text(strings.stats)
            .font(.app(.callout, .medium))
            .foregroundColor(.appForegroundAdaptive)
          if let hours = preview.totalHours {
            Text("\(Int(hours)) \(strings.hoursWatched)")
              .font(.app(.subheadline))
              .foregroundColor(.appMutedForegroundAdaptive)
              .contentTransition(.numericText())
          }
        }
        Spacer(minLength: 0)
        Image(systemName: "chevron.right")
          .font(.system(size: 13, weight: .medium))
          .foregroundColor(.appMutedForegroundAdaptive)
      }
      .padding(.vertical, 18)
      .padding(.horizontal, 20)
      .profileCard(radius: 24)
    }
    .buttonStyle(DetailPressStyle())
  }

  @ViewBuilder
  private func destination(_ section: ProfileMainTab) -> some View {
    ProfileSectionScreen(title: section.title) {
      switch section {
      case .collection:
        ProfileCollectionView(userId: user.id, isOwnProfile: isOwnProfile)
      case .reviews:
        ProfileReviewsListView(userId: user.id)
      case .stats:
        ProfileStatsView(userId: user.id, isPro: isPro, isOwnProfile: isOwnProfile)
      }
    }
  }

  private func followRow(_ variant: FollowListVariant, count: Int, label: String) -> some View {
    Button { followList = variant } label: {
      HStack(spacing: 12) {
        Text(label)
          .font(.app(.body))
          .foregroundColor(.appForegroundAdaptive)
        Spacer(minLength: 0)
        Text("\(count)")
          .font(.app(.body))
          .foregroundColor(.appMutedForegroundAdaptive)
          .contentTransition(.numericText())
          .redacted(reason: isLoadingNumbers ? .placeholder : [])
        Image(systemName: "chevron.right")
          .font(.system(size: 13, weight: .medium))
          .foregroundColor(.appMutedForegroundAdaptive)
      }
      .frame(minHeight: 52)
      .padding(.horizontal, 4)
      .contentShape(Rectangle())
    }
    .buttonStyle(DetailPressStyle())
  }

  // MARK: - Data

  private func loadOverview() async {
    let userId = user.id
    let watched = UserItemStatus.watched.rawValue
    if isOwnProfile, let cached = CollectionCache.shared.getItems(userId: userId, status: watched) {
      preview.posters = Array(cached.prefix(3))
    }
    async let itemsTask = try? UserItemService.shared.getAllUserItems(userId: userId, status: watched)
    async let ratingTask = try? UserStatsService.shared.getRatingInsights(userId: userId)
    async let hoursTask = try? UserStatsService.shared.getTotalHours(userId: userId)
    let (items, rating, hours) = await (itemsTask, ratingTask, hoursTask)

    var fresh = preview
    if let items { fresh.posters = Array(items.prefix(3)) }
    if let rating, rating.totalReviews > 0 { fresh.averageRating = rating.averageRating }
    if let hours {
      fresh.totalHours = hours.totalHours
      fresh.monthlyHours = hours.monthlyHours.suffix(5).map(\.hours)
    }
    withAnimation(.soft) { preview = fresh }
  }
}

/// What the tiles of a profile show before they are opened.
private struct ProfileOverview {
  var posters: [UserItemSummary] = []
  var averageRating: Double?
  var totalHours: Double?
  var monthlyHours: [Double] = []
}

// MARK: - Tile art

/// Three posters fanned like cards in a hand.
private struct CollectionTileArt: View {
  let items: [UserItemSummary]

  private let angles: [Double] = [-10, 10, 0]
  private let offsets: [CGFloat] = [-26, 26, 0]

  var body: some View {
    ZStack {
      ForEach(Array(fanned.enumerated()), id: \.offset) { index, item in
        Group {
          if let item {
            ProfileItemCard(tmdbId: item.tmdbId, mediaType: item.mediaType)
          } else {
            RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.thumbnail)
              .fill(Color.appInputFilled)
              .aspectRatio(2 / 3, contentMode: .fit)
          }
        }
        .frame(width: 54)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.thumbnail))
        .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
        .rotationEffect(.degrees(angles[index]))
        .offset(x: offsets[index], y: index == 2 ? -4 : 4)
      }
    }
  }

  /// Back cards first, so the middle one sits on top.
  private var fanned: [UserItemSummary?] {
    let padded: [UserItemSummary?] = items.map { $0 } + Array(repeating: nil, count: max(0, 3 - items.count))
    return [padded[1], padded[2], padded[0]]
  }
}

private struct RatingTileArt: View {
  let average: Double?
  let count: Int

  var body: some View {
    VStack(spacing: 6) {
      Text(average.map { $0.formatted(.number.precision(.fractionLength(1))) } ?? "\(count)")
        .font(.app(size: 42, weight: .medium))
        .tracking(-1)
        .foregroundColor(.appForegroundAdaptive)
        .contentTransition(.numericText())
      HStack(spacing: 3) {
        ForEach(0..<5, id: \.self) { index in
          Image(systemName: star(index))
            .font(.system(size: 13, weight: .medium))
        }
      }
      .foregroundColor(.appForegroundAdaptive)
    }
  }

  private func star(_ index: Int) -> String {
    guard let average else { return "star" }
    let value = average - Double(index)
    if value >= 0.75 { return "star.fill" }
    if value >= 0.25 { return "star.leadinghalf.filled" }
    return "star"
  }
}

/// Small bar chart of the last months, the latest one in full ink.
private struct StatsTileBars: View {
  let values: [Double]

  var body: some View {
    // With too little history the bars only hint at a chart.
    let bars = values.filter { $0 > 0 }.count < 3 ? [0.4, 0.7, 0.5, 1, 0.8] : values
    let top = max(bars.max() ?? 1, 0.001)
    HStack(alignment: .bottom, spacing: 5) {
      ForEach(Array(bars.enumerated()), id: \.offset) { index, value in
        RoundedRectangle(cornerRadius: 3, style: .continuous)
          .fill(index == bars.count - 1 ? Color.appForegroundAdaptive : Color.appBorderAdaptive)
          .frame(width: 10, height: max(6, 44 * value / top))
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
  }
}

// MARK: - Card surface

private struct ProfileCardSurface: ViewModifier {
  let radius: CGFloat
  @Environment(\.colorScheme) private var colorScheme

  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
    content
      .background(Color.appSurfaceAdaptive, in: shape)
      .overlay(shape.strokeBorder(Color.appDividerAdaptive, lineWidth: 1))
      .shadow(color: .black.opacity(colorScheme == .dark ? 0 : 0.07), radius: 14, y: 6)
  }
}

private extension View {
  func profileCard(radius: CGFloat) -> some View {
    modifier(ProfileCardSurface(radius: radius))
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
        .font(.system(size: 13, weight: .medium))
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

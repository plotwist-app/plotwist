//
//  OnboardingView.swift
//  Plotwist
//
//  First launch in two screens: a welcome with a way in for people who
//  already have an account, then a grid of posters to pick from. The
//  picks become the guest's first list and their content preferences.
//

import SwiftUI

struct OnboardingView: View {
  @State private var showTaste = false
  @State private var showLogin = false
  @ObservedObject private var themeManager = ThemeManager.shared

  var body: some View {
    ZStack {
      Color.appBackgroundAdaptive.ignoresSafeArea()

      if showTaste {
        OnboardingTasteView(onBack: { go(taste: false) })
          .transition(.asymmetric(
            insertion: .move(edge: .trailing).combined(with: .opacity),
            removal: .move(edge: .trailing).combined(with: .opacity)
          ))
      } else {
        OnboardingWelcomeView(
          onStart: { go(taste: true) },
          onLogin: { showLogin = true }
        )
        .transition(.opacity)
      }
    }
    .sheet(isPresented: $showLogin, onDismiss: {
      if AuthService.shared.isAuthenticated {
        NotificationCenter.default.post(name: .authChanged, object: nil)
      }
    }) {
      LoginFormSheet()
        .floatingSheetDynamicPresentation()
        .preferredColorScheme(themeManager.current.colorScheme)
    }
    .onAppear {
      AnalyticsService.shared.track(.onboardingStart)
    }
  }

  private func go(taste: Bool) {
    withAnimation(.soft) { showTaste = taste }
  }
}

// MARK: - Welcome

struct OnboardingWelcomeView: View {
  let onStart: () -> Void
  let onLogin: () -> Void

  @State private var strings = L10n.current
  @State private var appeared = false

  var body: some View {
    GeometryReader { geo in
      ZStack(alignment: .bottom) {
        // An overlay, so the wider, tilted wall never widens the layout.
        Color.clear
          .overlay(alignment: .top) {
            PosterWall(posters: PopularPoster.featured)
              .frame(width: geo.size.width + 60, height: geo.size.height * 0.7)
              .rotationEffect(.degrees(-6))
              .offset(y: -50)
              .mask(
                LinearGradient(
                  stops: [.init(color: .black, location: 0.5), .init(color: .clear, location: 0.95)],
                  startPoint: .top, endPoint: .bottom)
              )
          }
          .ignoresSafeArea()
          .allowsHitTesting(false)
          .accessibilityHidden(true)

        VStack(alignment: .leading, spacing: 12) {
          Text(strings.obWelcomeTitle)
            .font(.app(size: 32, weight: .medium))
            .tracking(-0.6)
            .foregroundColor(.appForegroundAdaptive)
            .fixedSize(horizontal: false, vertical: true)

          Text(strings.obWelcomeSubtitle)
            .font(.app(.body))
            .foregroundColor(.appMutedForegroundAdaptive)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.bottom, 12)

          Button(action: onStart) {
            Text(strings.onboardingGetStarted)
              .font(.app(.body, .medium))
              .foregroundColor(.appBackgroundAdaptive)
              .frame(maxWidth: .infinity)
              .frame(height: 54)
              .background(
                RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.input)
                  .fill(Color.appForegroundAdaptive))
          }
          .buttonStyle(DetailPressStyle())

          Button(action: onLogin) {
            Text(strings.obHaveAccount)
              .font(.app(.body, .medium))
              .underline()
              .foregroundColor(.appForegroundAdaptive)
              .frame(maxWidth: .infinity, minHeight: 48)
          }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 8)
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 30)
      }
    }
    .task {
      try? await Task.sleep(nanoseconds: 120_000_000)
      withAnimation(.soft) { appeared = true }
    }
    .onReceive(NotificationCenter.default.publisher(for: .languageChanged)) { _ in
      strings = L10n.current
    }
  }
}

/// Three columns of posters drifting upward, endlessly and slowly.
private struct PosterWall: View {
  let posters: [PopularPoster]
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    HStack(alignment: .top, spacing: 12) {
      ForEach(0..<3, id: \.self) { column in
        let list = posters.enumerated().filter { $0.offset % 3 == column }.map(\.element)
        DriftingColumn(
          posters: list,
          duration: [46, 38, 52][column],
          startHalf: column == 1,
          animated: !reduceMotion)
      }
    }
    .padding(.horizontal, -30)
  }
}

private struct DriftingColumn: View {
  let posters: [PopularPoster]
  let duration: Double
  let startHalf: Bool
  let animated: Bool

  var body: some View {
    GeometryReader { geo in
      let width = geo.size.width
      let cell = width * 1.5 + 12
      let loop = cell * CGFloat(posters.count)
      TimelineView(.animation(paused: !animated)) { context in
        let t = context.date.timeIntervalSinceReferenceDate
        let phase = animated ? CGFloat((t / duration).truncatingRemainder(dividingBy: 1)) : 0
        let start: CGFloat = startHalf ? loop / 2 : 0
        let y = -((start + phase * loop).truncatingRemainder(dividingBy: loop))
        VStack(spacing: 12) {
          ForEach(Array((posters + posters + posters).enumerated()), id: \.offset) { _, poster in
            CachedAsyncImage(url: poster.posterURL) { image in
              image.resizable().aspectRatio(contentMode: .fill)
            } placeholder: {
              Color.appBorderAdaptive
            }
            .frame(width: width, height: width * 1.5)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.poster))
          }
        }
        .offset(y: y)
      }
    }
    .clipped()
  }
}

// MARK: - Taste

struct OnboardingTasteView: View {
  let onBack: () -> Void

  @ObservedObject private var onboarding = OnboardingService.shared
  @State private var strings = L10n.current
  @State private var items: [SearchResult] = []
  @State private var picked: [Int: SearchResult] = [:]
  @State private var failed = false

  private let minimum = 3
  private let columns = [
    GridItem(.flexible(), spacing: 12),
    GridItem(.flexible(), spacing: 12),
    GridItem(.flexible(), spacing: 12),
  ]

  private var buttonTitle: String {
    picked.count >= minimum
      ? String(format: strings.obContinueWith, picked.count)
      : String(format: strings.obPickMore, minimum - picked.count)
  }

  var body: some View {
    ZStack(alignment: .bottom) {
      ScrollView(showsIndicators: false) {
        VStack(alignment: .leading, spacing: 0) {
          Text(strings.obTasteTitle)
            .font(.app(size: 28, weight: .medium))
            .tracking(-0.5)
            .foregroundColor(.appForegroundAdaptive)
            .fixedSize(horizontal: false, vertical: true)

          Text(strings.obTasteSubtitle)
            .font(.app(.body))
            .foregroundColor(.appMutedForegroundAdaptive)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 8)
            .padding(.bottom, 22)

          if items.isEmpty && !failed {
            LazyVGrid(columns: columns, spacing: 12) {
              ForEach(0..<12, id: \.self) { _ in
                RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.poster)
                  .fill(Color.appBorderAdaptive)
                  .aspectRatio(2 / 3, contentMode: .fit)
                  .modifier(ShimmerEffect())
              }
            }
          } else {
            LazyVGrid(columns: columns, spacing: 12) {
              ForEach(items) { item in
                TastePoster(item: item, selected: picked[item.id] != nil) {
                  toggle(item)
                }
              }
            }
          }
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 140)
      }
      .safeAreaInset(edge: .top) { header }

      footer
    }
    .task { await load() }
    .onReceive(NotificationCenter.default.publisher(for: .languageChanged)) { _ in
      strings = L10n.current
    }
  }

  private var header: some View {
    HStack {
      Button(action: onBack) {
        Image(systemName: "chevron.left")
          .font(.system(size: 18, weight: .semibold))
          .foregroundColor(.appForegroundAdaptive)
          .frame(width: 44, height: 44)
      }
      Spacer()
      Button { finish() } label: {
        Text(strings.obSkip)
          .font(.app(.body, .medium))
          .foregroundColor(.appForegroundAdaptive)
          .frame(minHeight: 44)
      }
    }
    .padding(.leading, 12)
    .padding(.trailing, 24)
    .background(Color.appBackgroundAdaptive)
  }

  private var footer: some View {
    Button { finish() } label: {
      Text(buttonTitle)
        .font(.app(.body, .medium))
        .foregroundColor(.appBackgroundAdaptive)
        .contentTransition(.numericText())
        .frame(maxWidth: .infinity)
        .frame(height: 54)
        .background(
          RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.input)
            .fill(Color.appForegroundAdaptive)
            .opacity(picked.count >= minimum ? 1 : 0.35))
    }
    .buttonStyle(DetailPressStyle())
    .disabled(picked.count < minimum)
    .padding(.horizontal, 24)
    .padding(.top, 24)
    .padding(.bottom, 8)
    .background(
      LinearGradient(
        stops: [
          .init(color: Color.appBackgroundAdaptive.opacity(0), location: 0),
          .init(color: Color.appBackgroundAdaptive, location: 0.35),
        ],
        startPoint: .top, endPoint: .bottom)
      .ignoresSafeArea())
  }

  private func toggle(_ item: SearchResult) {
    withAnimation(.snap) {
      if picked[item.id] != nil {
        picked[item.id] = nil
      } else {
        picked[item.id] = item
      }
    }
  }

  private func load() async {
    guard items.isEmpty else { return }
    let language = Language.current.rawValue
    do {
      // Titles most people recognise come first, this week's after them.
      async let famousMovies = TMDBService.shared.discoverMovies(
        language: language, sortBy: "vote_count.desc")
      async let famousSeries = TMDBService.shared.discoverTV(
        language: language, sortBy: "vote_count.desc")
      async let trendingMovies = TMDBService.shared.getTrending(
        mediaType: "movie", timeWindow: "week", language: language)
      async let trendingSeries = TMDBService.shared.getTrending(
        mediaType: "tv", timeWindow: "week", language: language)
      let (fm, fs) = try await (famousMovies, famousSeries)
      let trending = interleave(
        (try? await trendingSeries) ?? [], (try? await trendingMovies) ?? [])
      let mixed = interleave(fs.results, fm.results) + trending
      var seen = Set<Int>()
      items = mixed.filter { $0.posterPath != nil && seen.insert($0.id).inserted }
    } catch {
      failed = true
    }
  }

  private func interleave(_ a: [SearchResult], _ b: [SearchResult]) -> [SearchResult] {
    var out: [SearchResult] = []
    for i in 0..<max(a.count, b.count) {
      if i < a.count { out.append(a[i]) }
      if i < b.count { out.append(b[i]) }
    }
    return out
  }

  /// Saves the picks as the guest's watchlist, derives content types and
  /// genres from them, and opens Home.
  private func finish() {
    let picks = Array(picked.values)
    for item in picks {
      let type = item.mediaType ?? "movie"
      onboarding.addLocalTitle(
        tmdbId: item.id, mediaType: type, title: item.displayTitle,
        posterPath: item.posterPath, status: "WATCHLIST")
    }

    if !picks.isEmpty {
      var types = Set<ContentTypePreference>()
      for item in picks {
        let isAnimation = item.genreIds?.contains(16) ?? false
        if item.mediaType == "tv" {
          types.insert(isAnimation ? .anime : .series)
        } else {
          types.insert(.movies)
        }
      }
      onboarding.setContentTypes(types)

      var counts: [Int: Int] = [:]
      for id in picks.flatMap({ $0.genreIds ?? [] }) { counts[id, default: 0] += 1 }
      let top = counts.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
        .prefix(5).map { OnboardingGenre(id: $0.key, name: "") }
      onboarding.setSelectedGenres(top)
    }

    // Start loading Home while the screen changes.
    HomePrefetchService.shared.prefetchHomeData()
    onboarding.completeOnboarding()

    if !picks.isEmpty {
      let message = String(format: strings.obAddedToast, picks.count)
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
        ToastCenter.shared.show(message)
      }
    }
  }
}

private struct TastePoster: View {
  let item: SearchResult
  let selected: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      CachedAsyncImage(url: item.imageURL) { image in
        image.resizable().aspectRatio(contentMode: .fill)
      } placeholder: {
        Color.appBorderAdaptive
      }
      .aspectRatio(2 / 3, contentMode: .fit)
      .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.poster))
      .overlay(alignment: .topTrailing) {
        Image(systemName: "checkmark")
          .font(.system(size: 12, weight: .bold))
          .foregroundColor(.appBackgroundAdaptive)
          .frame(width: 26, height: 26)
          .background(Circle().fill(Color.appForegroundAdaptive))
          .padding(8)
          .scaleEffect(selected ? 1 : 0.5)
          .opacity(selected ? 1 : 0)
      }
      .padding(selected ? 4 : 0)
      .overlay(
        RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.poster + 4)
          .strokeBorder(Color.appForegroundAdaptive, lineWidth: 2)
          .opacity(selected ? 1 : 0)
      )
      .scaleEffect(selected ? 0.97 : 1)
    }
    .buttonStyle(DetailPressStyle())
    .accessibilityLabel(item.displayTitle)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

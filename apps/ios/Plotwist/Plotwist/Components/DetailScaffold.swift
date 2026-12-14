//
//  DetailScaffold.swift
//  Plotwist
//
//  Shared anatomy for movie, series, season and episode screens:
//  hero image, content card, a top bar that forms on scroll and fixed actions.

import SwiftUI

// MARK: - Metrics

enum DetailMetrics {
  static let horizontalPadding: CGFloat = 24
  static let sectionSpacing: CGFloat = 32
  static let cardRadius: CGFloat = 28
  static let topBarHeight: CGFloat = 52
  static let actionHeight: CGFloat = 48
}

// MARK: - Scaffold

struct DetailScaffold<Hero: View, Content: View, Trailing: View, Actions: View>: View {
  let title: String
  var subtitle: String? = nil
  var heroRatio: CGFloat = 0.42
  /// Locks scrolling and hides the chrome while something covers the screen.
  var isCovered: Bool = false
  var onTitleTapped: (() -> Void)? = nil
  @ViewBuilder let hero: (CGFloat) -> Hero
  @ViewBuilder let content: (ScrollViewProxy) -> Content
  @ViewBuilder let trailing: () -> Trailing
  @ViewBuilder let actions: () -> Actions

  @Environment(\.dismiss) private var dismiss
  @State private var barProgress: CGFloat = 0
  @State private var showsBarTitle = false

  var body: some View {
    GeometryReader { geometry in
      let safeTop = geometry.safeAreaInsets.top
      let safeBottom = geometry.safeAreaInsets.bottom
      let fullHeight = geometry.size.height + safeTop + safeBottom
      let heroHeight = (fullHeight * heroRatio).rounded()
      let barHeight = safeTop + DetailMetrics.topBarHeight
      // The bar is solid by the time the content card reaches it.
      let barEnd = heroHeight - barHeight

      ZStack(alignment: .top) {
        ScrollViewReader { proxy in
          ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
              hero(heroHeight + DetailMetrics.cardRadius)
                .frame(width: geometry.size.width, height: heroHeight + DetailMetrics.cardRadius)
                .clipped()
                .visualEffect { view, effect in
                  // Pulling down stretches the image instead of revealing a gap.
                  let pull = max(0, effect.frame(in: .scrollView).minY)
                  return view.scaleEffect(1 + pull / effect.size.height, anchor: .bottom)
                }

              VStack(alignment: .leading, spacing: 0) {
                content(proxy)
              }
              // Fixed width: a wide child must never stretch the whole screen.
              .frame(width: geometry.size.width, alignment: .leading)
              .padding(.bottom, DetailMetrics.actionHeight + 24 + safeBottom + 24)
              .background(
                Color.appBackgroundAdaptive
                  .clipShape(
                    RoundedCorner(
                      radius: DetailMetrics.cardRadius, corners: [.topLeft, .topRight]))
              )
              .padding(.top, -DetailMetrics.cardRadius)
            }
          }
          .scrollClipDisabled(isCovered)
          .scrollDisabled(isCovered)
          .ignoresSafeArea()
          .onScrollGeometryChange(for: CGFloat.self) { scroll in
            let offset = scroll.contentOffset.y + scroll.contentInsets.top
            return min(1, max(0, (offset - barEnd + 32) / 32))
          } action: { _, progress in
            barProgress = progress
          }
          .onScrollGeometryChange(for: Bool.self) { scroll in
            // Title has gone under the bar.
            scroll.contentOffset.y + scroll.contentInsets.top > barEnd + 64
          } action: { _, isPast in
            withAnimation(.snap) { showsBarTitle = isPast }
          }
        }

        if !isCovered {
          // Keeps the clock readable over bright images.
          LinearGradient(
            colors: [Color.appBackgroundAdaptive.opacity(0.55), Color.appBackgroundAdaptive.opacity(0)],
            startPoint: .top,
            endPoint: .bottom
          )
          .frame(height: safeTop + 24)
          .ignoresSafeArea(edges: .top)
          .offset(y: -safeTop)
          .allowsHitTesting(false)

          topBar(safeTop: safeTop)
            .transition(.opacity)
        }
      }
      .overlay(alignment: .bottom) {
        if !isCovered {
          actionBar(safeBottom: safeBottom)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
      }
      .animation(.snap, value: isCovered)
    }
    .background(Color.appBackgroundAdaptive.ignoresSafeArea())
    .navigationBarBackButtonHidden(true)
    .toolbar(.hidden, for: .navigationBar)
    .toolbar(.hidden, for: .tabBar)
    .background { ForceHideNavigationBar() }
  }

  // MARK: Top bar

  private func topBar(safeTop: CGFloat) -> some View {
    HStack(spacing: 8) {
      Button {
        dismiss()
      } label: {
        DetailBarIcon(systemName: "chevron.left", barProgress: barProgress)
      }
      .buttonStyle(DetailPressStyle(scale: 0.9))

      Spacer(minLength: 0)

      trailing()
        .environment(\.detailBarProgress, barProgress)
    }
    .padding(.horizontal, 16)
    .frame(height: DetailMetrics.topBarHeight)
    .overlay {
      // Centered on the screen, whatever sits on each side.
      Group {
        if let onTitleTapped {
          Button(action: onTitleTapped) { barTitle }
            .buttonStyle(.plain)
        } else {
          barTitle
        }
      }
      .padding(.horizontal, 112)
      .opacity(showsBarTitle ? 1 : 0)
      .offset(y: showsBarTitle ? 0 : 8)
      .allowsHitTesting(showsBarTitle)
      .accessibilityHidden(!showsBarTitle)
    }
    .background(alignment: .bottom) {
      Color.appBackgroundAdaptive
        .overlay(alignment: .bottom) {
          Rectangle()
            .fill(Color.appDividerAdaptive)
            .frame(height: 1)
        }
        .padding(.top, -safeTop)
        .opacity(barProgress)
    }
  }

  private var barTitle: some View {
    VStack(spacing: 1) {
      Text(title)
        .font(.app(.subheadline, .medium))
        .foregroundColor(.appForegroundAdaptive)
      if let subtitle {
        Text(subtitle)
          .font(.app(.caption))
          .foregroundColor(.appMutedForegroundAdaptive)
          .contentTransition(.numericText())
      }
    }
    .lineLimit(1)
  }

  // MARK: Action bar

  private func actionBar(safeBottom: CGFloat) -> some View {
    HStack(spacing: 12) {
      actions()
    }
    .padding(.horizontal, DetailMetrics.horizontalPadding)
    .padding(.top, 12)
    .padding(.bottom, 4)
    .background {
      Color.appBackgroundAdaptive
        .overlay(alignment: .top) {
          Rectangle()
            .fill(Color.appDividerAdaptive)
            .frame(height: 1)
        }
        .ignoresSafeArea(edges: .bottom)
    }
  }
}

// MARK: - Top bar icon

private struct DetailBarProgressKey: EnvironmentKey {
  static let defaultValue: CGFloat = 0
}

extension EnvironmentValues {
  var detailBarProgress: CGFloat {
    get { self[DetailBarProgressKey.self] }
    set { self[DetailBarProgressKey.self] = newValue }
  }
}

/// Round over the image, plain once the bar is solid.
struct DetailBarIcon: View {
  let systemName: String
  var tint: Color = .appForegroundAdaptive
  var barProgress: CGFloat? = nil

  @Environment(\.detailBarProgress) private var environmentProgress

  var body: some View {
    Image(systemName: systemName)
      .font(.system(size: 16, weight: .medium))
      .foregroundColor(tint)
      .contentTransition(.symbolEffect(.replace))
      .frame(width: 40, height: 40)
      .background {
        Circle()
          .fill(.regularMaterial)
          .opacity(1 - (barProgress ?? environmentProgress))
      }
      .frame(width: 44, height: 44)
      .contentShape(Rectangle())
  }
}

// MARK: - Press feedback

struct DetailPressStyle: ButtonStyle {
  var scale: CGFloat = 0.97
  var pressedOpacity: Double = 0.85

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1)
      .opacity(configuration.isPressed ? pressedOpacity : 1)
      .animation(.spring(response: 0.25, dampingFraction: 0.8), value: configuration.isPressed)
  }
}

// MARK: - Fixed action

struct DetailActionButton: View {
  let title: String
  let icon: String
  var iconColor: Color? = nil
  var isProminent: Bool = false
  var isLoading: Bool = false
  /// Takes only the width of its label, leaving the rest to the button beside it.
  var hugsLabel: Bool = false
  let action: () -> Void

  private var foreground: Color {
    isProminent ? .appBackgroundAdaptive : .appForegroundAdaptive
  }

  var body: some View {
    Button(action: action) {
      HStack(spacing: 8) {
        Image(systemName: icon)
          .font(.system(size: 15, weight: .medium))
          .foregroundColor(iconColor ?? foreground)
        Text(title)
          .font(.app(.callout, .medium))
          .foregroundColor(foreground)
          .lineLimit(1)
          .minimumScaleFactor(0.8)
      }
      // Blank until the real state is known, so the label never changes under the finger.
      .opacity(isLoading ? 0 : 1)
      .padding(.horizontal, hugsLabel ? 20 : 12)
      .frame(maxWidth: hugsLabel ? nil : .infinity)
      .frame(height: DetailMetrics.actionHeight)
      .background(isProminent ? Color.appForegroundAdaptive : Color.appInputFilled)
      .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.input))
    }
    .fixedSize(horizontal: hugsLabel, vertical: false)
    .buttonStyle(DetailPressStyle())
    .disabled(isLoading)
    .animation(.easeOut(duration: 0.2), value: isProminent)
    .animation(.easeOut(duration: 0.2), value: isLoading)
  }
}

// MARK: - Content pieces

/// Centered title block that opens every detail screen.
struct DetailHeader<Footer: View>: View {
  let title: String
  let lines: [String]
  /// Makes the first line a link, e.g. from an episode to its season.
  var onFirstLineTapped: (() -> Void)? = nil
  @ViewBuilder let footer: () -> Footer

  var body: some View {
    VStack(spacing: 12) {
      Text(title)
        .pageTitleStyle()
        .foregroundColor(.appForegroundAdaptive)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityAddTraits(.isHeader)

      if !lines.isEmpty {
        VStack(spacing: 4) {
          ForEach(lines, id: \.self) { line in
            if let onFirstLineTapped, line == lines.first {
              Button(action: onFirstLineTapped) {
                Text(line)
                  .font(.app(.subheadline, .medium))
                  .underline()
                  .foregroundColor(.appForegroundAdaptive)
                  .padding(12)
                  .contentShape(Rectangle())
              }
              .buttonStyle(DetailPressStyle())
              .padding(-12)
            } else {
              Text(line)
                .font(.app(.subheadline))
                .foregroundColor(.appMutedForegroundAdaptive)
            }
          }
        }
      }

      footer()
    }
    .multilineTextAlignment(.center)
    .frame(maxWidth: .infinity)
    .padding(.horizontal, DetailMetrics.horizontalPadding)
    .padding(.top, 28)
  }
}

struct DetailSectionTitle: View {
  let text: String

  var body: some View {
    Text(text)
      .sectionTitleStyle()
      .foregroundColor(.appForegroundAdaptive)
      .accessibilityAddTraits(.isHeader)
  }
}

/// The only horizontal line in the app; `Divider()` is for menus.
struct Hairline: View {
  var body: some View {
    Rectangle()
      .fill(Color.appDividerAdaptive)
      .frame(height: 1)
  }
}

struct DetailDivider: View {
  var body: some View {
    Hairline()
      .padding(.horizontal, DetailMetrics.horizontalPadding)
      .padding(.vertical, DetailMetrics.sectionSpacing)
  }
}

/// Full-width secondary button that closes a section ("See all", "Show more").
struct DetailMoreLabel: View {
  let text: String

  var body: some View {
    Text(text)
      .font(.app(.subheadline, .medium))
      .foregroundColor(.appForegroundAdaptive)
      .frame(maxWidth: .infinity)
      .frame(height: 44)
      .background(Color.appInputFilled)
      .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.input))
      .contentShape(Rectangle())
  }
}

/// Overview text that folds after a few lines.
struct DetailOverview: View {
  let text: String
  var limit: Int = 4

  @State private var isExpanded = false
  @State private var fullHeight: CGFloat = 0
  @State private var foldedHeight: CGFloat = 0

  private var isFoldable: Bool { fullHeight > foldedHeight + 1 }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      styled(text)
        .lineLimit(isExpanded ? nil : limit)
        .background {
          // Measures both heights without affecting layout.
          ZStack {
            styled(text)
              .lineLimit(limit)
              .fixedSize(horizontal: false, vertical: true)
              .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { foldedHeight = $0 }
            styled(text)
              .fixedSize(horizontal: false, vertical: true)
              .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fullHeight = $0 }
          }
          .hidden()
          .accessibilityHidden(true)
        }

      if isFoldable {
        Button {
          withAnimation(.snap) { isExpanded.toggle() }
        } label: {
          Text(isExpanded ? L10n.current.showLess : L10n.current.showMore)
            .font(.app(.callout, .medium))
            .underline()
            .foregroundColor(.appForegroundAdaptive)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, DetailMetrics.horizontalPadding)
  }

  private func styled(_ text: String) -> some View {
    Text(text)
      .font(.app(.callout))
      .foregroundColor(.appForegroundAdaptive)
      .lineSpacing(5)
      .frame(maxWidth: .infinity, alignment: .leading)
  }
}

// MARK: - Hero image

/// Single image hero. While the full image downloads, the picture that was just
/// tapped (already in memory) holds its place: sharp when it is the same wide
/// picture, blurred when it is a poster.
struct DetailHeroImage: View {
  let url: URL?
  var posterURL: URL? = nil
  var previewURL: URL? = nil

  @State private var loaded: UIImage?

  private var image: UIImage? {
    loaded ?? url.flatMap { ImageCache.shared.image(for: $0) }
  }

  var body: some View {
    Color.appBorderAdaptive
      .overlay {
        if let previewURL, let preview = ImageCache.shared.image(for: previewURL) {
          Image(uiImage: preview)
            .resizable()
            .aspectRatio(contentMode: .fill)
        } else if let posterURL, let poster = ImageCache.shared.image(for: posterURL) {
          Image(uiImage: poster)
            .resizable()
            .aspectRatio(contentMode: .fill)
            .scaleEffect(1.2)
            .blur(radius: 28, opaque: true)
        }
      }
      .overlay {
        if let image {
          Image(uiImage: image)
            .resizable()
            .aspectRatio(contentMode: .fill)
            .transition(.opacity)
        }
      }
      .clipped()
      .task(id: url) {
        guard let url, image == nil else { return }
        let result = await ImageCache.shared.loadImage(from: url, priority: .high)
        withAnimation(.easeOut(duration: 0.3)) { loaded = result }
      }
  }
}

// MARK: - Formatting

enum DetailFormat {
  private static var locale: Locale {
    Locale(identifier: Language.current.rawValue)
  }

  static func rating(_ value: Double) -> String {
    value.formatted(.number.precision(.fractionLength(1)).locale(locale))
  }

  static func runtime(_ minutes: Int?) -> String? {
    guard let minutes, minutes > 0 else { return nil }
    let hours = minutes / 60
    let rest = minutes % 60
    if hours == 0 { return "\(rest)min" }
    return rest > 0 ? "\(hours)h \(rest)min" : "\(hours)h"
  }

  static func date(_ value: String?) -> String? {
    guard let value else { return nil }
    let input = DateFormatter()
    input.locale = Locale(identifier: "en_US_POSIX")
    input.dateFormat = "yyyy-MM-dd"
    guard let date = input.date(from: value) else { return nil }
    return date.formatted(.dateTime.day().month(.wide).year().locale(locale))
  }

  static func relative(_ iso: String) -> String {
    let parser = ISO8601DateFormatter()
    parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    guard let date = parser.date(from: iso) else { return "" }
    let seconds = Date().timeIntervalSince(date)
    if seconds >= 0 && seconds < 60 { return L10n.current.justNow }
    let formatter = RelativeDateTimeFormatter()
    formatter.unitsStyle = .abbreviated
    formatter.locale = locale
    return formatter.localizedString(for: date, relativeTo: Date())
  }
}

extension UserItemStatus {
  var tint: Color {
    switch self {
    case .watched: return .green
    case .watching: return .blue
    case .watchlist: return .orange
    case .dropped: return .red
    }
  }
}

extension UserItemStatus {
  /// What the user is saying when they pick it ("Want to watch" instead of "List").
  func choiceName(strings: Strings) -> String {
    self == .watchlist ? strings.onboardingWantToWatch : displayName(strings: strings)
  }

  func hint(strings: Strings) -> String {
    switch self {
    case .watchlist: return strings.statusWatchlistHint
    case .watching: return strings.statusWatchingHint
    case .watched: return strings.statusWatchedHint
    case .dropped: return strings.statusDroppedHint
    }
  }
}

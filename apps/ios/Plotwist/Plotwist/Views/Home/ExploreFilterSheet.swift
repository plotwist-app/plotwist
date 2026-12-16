//
//  ExploreFilterSheet.swift
//  Plotwist
//
//  Every Explore filter in one sheet: type, minimum rating, genre and
//  where to watch. Edits a draft and applies it only on "Show results".
//

import SwiftUI

struct ExploreFilterSheet: View {
  let region: String?
  let onApply: (ExploreFilters) -> Void

  @Environment(\.dismiss) private var dismiss
  @ObservedObject private var preferences = UserPreferencesManager.shared
  @State private var draft: ExploreFilters
  @State private var selectedProviders: Set<Int>
  @State private var available: [StreamingProvider] = []
  @State private var strings = L10n.current

  /// Popular services worldwide, shown first when the region offers them.
  private static let popularProviders = [8, 119, 9, 337, 1899, 384, 350, 307, 531, 283, 619]
  private static let ratingRange: ClosedRange<Double> = 6...9

  init(
    filters: ExploreFilters, providers: Set<Int>, region: String?,
    onApply: @escaping (ExploreFilters) -> Void
  ) {
    self.region = region
    self.onApply = onApply
    _draft = State(initialValue: filters)
    _selectedProviders = State(initialValue: providers)
  }

  private var genres: [ExploreGenre] {
    ExploreGenre.allCases.sorted {
      $0.name.localizedCompare($1.name) == .orderedAscending
    }
  }

  /// The services already chosen, then the popular ones, at most twelve.
  private var shownProviders: [StreamingProvider] {
    let chosen = available.filter { selectedProviders.contains($0.providerId) }
    let popular = Self.popularProviders.compactMap { id in
      available.first { $0.providerId == id && !selectedProviders.contains(id) }
    }
    return Array((chosen + popular).prefix(12))
  }

  private var ratingLabel: String {
    guard draft.minRating > 0 else { return strings.anyRating }
    let value = draft.minRating.formatted(
      .number.precision(.fractionLength(1)).locale(Locale(identifier: Language.current.rawValue)))
    return String(format: strings.ratingOrMore, value)
  }

  var body: some View {
    VStack(spacing: 0) {
      Text(strings.filters)
        .font(.app(.headline, .medium))
        .foregroundColor(.appForegroundAdaptive)
        .padding(.top, 24)
        .padding(.bottom, 8)

      ScrollView(showsIndicators: false) {
        VStack(alignment: .leading, spacing: 0) {
          section(strings.filterType) {
            FlowLayout(spacing: 10) {
              chip(strings.filterAll, selected: draft.type == nil) { draft.type = nil }
              chip(strings.movies, selected: draft.type == .movie) { draft.type = .movie }
              chip(strings.tvSeries, selected: draft.type == .tv) { draft.type = .tv }
            }
          }

          Hairline()

          section(strings.minimumRating, trailing: ratingLabel) {
            Slider(
              value: Binding(
                get: { max(draft.minRating, Self.ratingRange.lowerBound) },
                set: { draft.minRating = $0 <= Self.ratingRange.lowerBound ? 0 : $0 }
              ),
              in: Self.ratingRange,
              step: 0.5
            )
            .tint(.appForegroundAdaptive)
            .accessibilityValue(ratingLabel)
          }

          Hairline()

          section(strings.genres) {
            FlowLayout(spacing: 10) {
              ForEach(genres, id: \.self) { genre in
                chip(genre.name, selected: draft.genres.contains(genre)) {
                  if draft.genres.contains(genre) {
                    draft.genres.remove(genre)
                  } else {
                    draft.genres.insert(genre)
                  }
                }
              }
            }
          }

          if region != nil && !shownProviders.isEmpty {
            Hairline()

            section(strings.whereToWatchFilter) {
              FlowLayout(spacing: 10) {
                ForEach(shownProviders) { provider in
                  providerChip(provider)
                }
              }
            }
          }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 24)
      }

      footer
    }
    .background(Color.appSheetBackgroundAdaptive.ignoresSafeArea())
    .presentationDetents([.large])
    .presentationDragIndicator(.visible)
    .presentationCornerRadius(32)
    .task { await loadProviders() }
    .onReceive(NotificationCenter.default.publisher(for: .languageChanged)) { _ in
      strings = L10n.current
    }
  }

  // MARK: Parts

  private func section<Content: View>(
    _ title: String, trailing: String? = nil, @ViewBuilder content: () -> Content
  ) -> some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Text(title)
          .sectionTitleStyle()
          .foregroundColor(.appForegroundAdaptive)
        Spacer()
        if let trailing {
          Text(trailing)
            .font(.app(.subheadline, .medium))
            .foregroundColor(.appForegroundAdaptive)
            .contentTransition(.numericText())
            .animation(.snap, value: trailing)
        }
      }
      content()
    }
    .padding(.vertical, 24)
  }

  private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
    Button {
      withAnimation(.snap) { action() }
    } label: {
      Text(title).chipStyle(selected: selected, height: 44)
    }
    .buttonStyle(DetailPressStyle())
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

  private func providerChip(_ provider: StreamingProvider) -> some View {
    let selected = selectedProviders.contains(provider.providerId)
    return Button {
      withAnimation(.snap) {
        if selected {
          selectedProviders.remove(provider.providerId)
        } else {
          selectedProviders.insert(provider.providerId)
        }
      }
    } label: {
      HStack(spacing: 8) {
        CachedAsyncImage(url: provider.logoURL) { image in
          image.resizable().aspectRatio(contentMode: .fill)
        } placeholder: {
          Color.appBorderAdaptive
        }
        .frame(width: 22, height: 22)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.badge))

        Text(provider.providerName)
          .lineLimit(1)
      }
      .chipStyle(selected: selected, height: 44)
    }
    .buttonStyle(DetailPressStyle())
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

  private var footer: some View {
    VStack(spacing: 0) {
      Hairline()
      HStack(spacing: 20) {
        Button {
          withAnimation(.snap) {
            draft = ExploreFilters()
            selectedProviders = []
          }
        } label: {
          Text(strings.clearShort)
            .font(.app(.body, .medium))
            .underline()
            .foregroundColor(.appForegroundAdaptive)
            .frame(minHeight: 44)
        }

        Button {
          var result = draft
          result.providerIds = selectedProviders
          onApply(result)
          dismiss()
        } label: {
          Text(strings.showResults)
            .font(.app(.body, .medium))
            .foregroundColor(.appBackgroundAdaptive)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(
              RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.input)
                .fill(Color.appForegroundAdaptive)
            )
        }
        .buttonStyle(DetailPressStyle())
      }
      .padding(.horizontal, 24)
      .padding(.top, 14)
      .padding(.bottom, 8)
    }
  }

  private func loadProviders() async {
    guard let region else { return }
    available = (try? await TMDBService.shared.getStreamingProviders(
      watchRegion: region, language: Language.current.rawValue)) ?? []
  }
}

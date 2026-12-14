//
//  WhereToWatchSection.swift
//  Plotwist
//

import SwiftUI

struct WhereToWatchSection: View {
  let mediaId: Int
  let mediaType: String
  var onContentLoaded: ((Bool) -> Void)?

  @State private var offers: [WatchOffer] = []
  @State private var isLoading = true
  @State private var hasLoaded = false
  @State private var isExpanded = false

  private let collapsedLimit = 3

  private var visibleOffers: [WatchOffer] {
    isExpanded ? offers : Array(offers.prefix(collapsedLimit))
  }

  var body: some View {
    Group {
      if isLoading || !offers.isEmpty {
        VStack(alignment: .leading, spacing: 20) {
          DetailSectionTitle(text: L10n.current.tabWhereToWatch)

          VStack(alignment: .leading, spacing: 16) {
            if isLoading {
              ForEach(0..<2, id: \.self) { _ in WatchOfferRowSkeleton() }
            } else {
              ForEach(visibleOffers) { offer in
                WatchOfferRow(offer: offer)
                  .transition(.opacity)
              }
            }
          }

          if offers.count > collapsedLimit && !isExpanded {
            Button {
              withAnimation(.snap) { isExpanded = true }
            } label: {
              DetailMoreLabel(text: "\(L10n.current.showMore) (\(offers.count - collapsedLimit))")
            }
            .buttonStyle(DetailPressStyle())
          }
        }
        .padding(.horizontal, DetailMetrics.horizontalPadding)
      }
    }
    .task {
      await loadProviders()
    }
  }

  private func loadProviders() async {
    guard !hasLoaded else { return }

    if let cached = WatchProvidersCache.shared.providers(for: mediaId, mediaType: mediaType) {
      finish(with: cached)
      return
    }

    do {
      let response = try await TMDBService.shared.getWatchProviders(
        id: mediaId,
        mediaType: mediaType
      )
      let result = response.results.forLanguage(Language.current) ?? response.results.US
      WatchProvidersCache.shared.setProviders(result, for: mediaId, mediaType: mediaType)
      finish(with: result)
    } catch {
      finish(with: nil)
    }
  }

  private func finish(with providers: WatchProviderCountry?) {
    withAnimation(.easeOut(duration: 0.25)) {
      offers = WatchOffer.merge(providers)
      isLoading = false
    }
    hasLoaded = true
    onContentLoaded?(!offers.isEmpty)
  }
}

// MARK: - Offer

/// One service with every way to watch there, instead of one icon per category.
struct WatchOffer: Identifiable {
  let provider: WatchProvider
  var ways: [String]

  var id: Int { provider.providerId }

  static func merge(_ country: WatchProviderCountry?) -> [WatchOffer] {
    guard let country else { return [] }
    let strings = L10n.current
    let categories: [(String, [WatchProvider])] = [
      (strings.stream, country.flatrate ?? []),
      (strings.rent, country.rent ?? []),
      (strings.buy, country.buy ?? []),
    ]

    var offers: [WatchOffer] = []
    for (way, providers) in categories {
      for provider in providers {
        if let index = offers.firstIndex(where: { $0.id == provider.providerId }) {
          offers[index].ways.append(way)
        } else {
          offers.append(WatchOffer(provider: provider, ways: [way]))
        }
      }
    }

    // "X with Ads" is the same service as "X" when both are listed.
    let names = Set(offers.map(\.provider.providerName))
    return offers.filter { offer in
      let name = offer.provider.providerName
      guard name.hasSuffix(" with Ads") else { return true }
      return !names.contains(String(name.dropLast(" with Ads".count)))
    }
  }
}

private struct WatchOfferRow: View {
  let offer: WatchOffer

  var body: some View {
    HStack(spacing: 14) {
      CachedAsyncImage(url: offer.provider.logoURL) { image in
        image
          .resizable()
          .aspectRatio(contentMode: .fill)
      } placeholder: {
        Color.appBorderAdaptive
      }
      .frame(width: 44, height: 44)
      .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.input))
      .posterBorder(cornerRadius: DesignTokens.CornerRadius.input)

      VStack(alignment: .leading, spacing: 2) {
        Text(offer.provider.providerName)
          .font(.app(.callout, .medium))
          .foregroundColor(.appForegroundAdaptive)
          .lineLimit(1)
        Text(offer.ways.joined(separator: "\u{2002}·\u{2002}"))
          .font(.app(.subheadline))
          .foregroundColor(.appMutedForegroundAdaptive)
      }

      Spacer(minLength: 0)
    }
    .accessibilityElement(children: .combine)
  }
}

private struct WatchOfferRowSkeleton: View {
  var body: some View {
    HStack(spacing: 14) {
      RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.input)
        .fill(Color.appBorderAdaptive)
        .frame(width: 44, height: 44)
      RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.badge)
        .fill(Color.appBorderAdaptive)
        .frame(width: 150, height: 18)
      Spacer(minLength: 0)
    }
  }
}

// MARK: - Preview
#Preview {
  WhereToWatchSection(mediaId: 550, mediaType: "movie")
}

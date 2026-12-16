//
//  FeaturedHeroCard.swift
//  Plotwist
//

import SwiftUI

// MARK: - Featured Hero Card (Apple TV+ style)
struct FeaturedHeroCard: View {
  let item: SearchResult
  var label: String = "Featured"

  var body: some View {
    GeometryReader { geometry in
      ZStack(alignment: .bottomLeading) {
        // Backdrop image (full resolution)
        CachedAsyncImage(url: item.hdBackdropURL ?? item.backdropURL) { image in
          image
            .resizable()
            .aspectRatio(contentMode: .fill)
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
        } placeholder: {
          Rectangle()
            .fill(Color.appInputFilled)
            .frame(width: geometry.size.width, height: geometry.size.height)
        }

        // Gradient overlay
        LinearGradient(
          stops: [
            .init(color: .clear, location: 0),
            .init(color: .clear, location: 0.3),
            .init(color: Color.black.opacity(0.4), location: 0.6),
            .init(color: Color.black.opacity(0.85), location: 1),
          ],
          startPoint: .top,
          endPoint: .bottom
        )

        // Content overlay
        VStack(alignment: .leading, spacing: 6) {
          Spacer()

          Text(label)
            .font(.app(.footnote))
            .foregroundColor(.white.opacity(0.85))

          // Title
          Text(item.displayTitle)
            .font(.app(.title2, .medium))
            .tracking(-0.2)
            .foregroundColor(.white)
            .lineLimit(2)

          // Year + media type
          if let year = item.year {
            HStack(spacing: 6) {
              Text(year)
                .font(.app(.footnote))
                .foregroundColor(.white.opacity(0.85))

              if let mediaType = item.mediaType {
                Circle()
                  .fill(Color.white.opacity(0.4))
                  .frame(width: 3, height: 3)

                Text(mediaType == "movie" ? L10n.current.movies : L10n.current.tvSeries)
                  .font(.app(.footnote))
                  .foregroundColor(.white.opacity(0.85))
              }
            }
          }
        }
        .padding(20)
      }
    }
    .frame(height: 236)
    .clipShape(RoundedRectangle(cornerRadius: 24))
    .posterBorder(cornerRadius: 24)
  }
}

// MARK: - Featured Hero Skeleton
struct FeaturedHeroSkeleton: View {
  var body: some View {
    RoundedRectangle(cornerRadius: 24)
      .fill(Color.appBorderAdaptive)
      .frame(height: 236)
  }
}

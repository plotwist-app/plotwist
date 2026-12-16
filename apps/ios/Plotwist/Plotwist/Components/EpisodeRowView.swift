//
//  EpisodeRowView.swift
//  Plotwist
//

import SwiftUI

struct EpisodeRowView: View {
  let episode: Episode
  var isWatched: Bool = false
  /// Leave empty to hide the check button.
  var onToggleWatched: (() -> Void)? = nil
  /// "S1 E3" under the name, for rows shown away from their season.
  var showsCode: Bool = false
  var showsOverview: Bool = true
  /// Set to make the still grow into the episode screen.
  var transition: Namespace.ID? = nil

  private var meta: String {
    [showsCode ? episode.code : nil, episode.formattedRuntime]
      .compactMap { $0 }
      .joined(separator: "\u{2002}·\u{2002}")
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .center, spacing: 14) {
        CachedAsyncImage(url: episode.stillURL) { image in
          image
            .resizable()
            .aspectRatio(contentMode: .fill)
        } placeholder: {
          Color.appBorderAdaptive
            .overlay(
              Image(systemName: "play.rectangle")
                .font(.title3)
                .foregroundColor(.appMutedForegroundAdaptive)
            )
        }
        .frame(width: 112, height: 63)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.input))
        .posterBorder(cornerRadius: DesignTokens.CornerRadius.input)
        .episodeTransitionSource(id: episode.id, in: transition)

        VStack(alignment: .leading, spacing: 3) {
          Text(showsCode ? episode.name : "\(episode.episodeNumber). \(episode.name)")
            .font(.app(.callout, .medium))
            .foregroundColor(.appForegroundAdaptive)
            .lineLimit(2)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)

          if !meta.isEmpty {
            Text(meta)
              .font(.app(.subheadline))
              .foregroundColor(.appMutedForegroundAdaptive)
          }
        }

        Spacer(minLength: 0)

        if let onToggleWatched {
          WatchedCheck(isWatched: isWatched, action: onToggleWatched)
            .padding(.trailing, -10)
        }
      }

      if showsOverview, let overview = episode.overview, !overview.isEmpty {
        Text(overview)
          .font(.app(.subheadline))
          .foregroundColor(.appMutedForegroundAdaptive)
          .lineSpacing(3)
          .lineLimit(2)
          .multilineTextAlignment(.leading)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

extension View {
  @ViewBuilder
  fileprivate func episodeTransitionSource(id: Int, in namespace: Namespace.ID?) -> some View {
    if let namespace {
      matchedTransitionSource(id: id, in: namespace) { source in
        source.clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.input))
      }
    } else {
      self
    }
  }
}

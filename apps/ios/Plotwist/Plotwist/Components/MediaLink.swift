//
//  MediaLink.swift
//  Plotwist
//

import SwiftUI

/// Opens a title by growing its poster into the detail screen,
/// handing over the image and name that are already loaded.
struct MediaLink<Label: View>: View {
  let mediaId: Int
  let mediaType: String
  let title: String?
  let backdropURL: URL?
  let posterURL: URL?
  let previewURL: URL?
  /// Zero when the label carries text under the poster, so the corners never cut it.
  let cornerRadius: CGFloat
  let label: () -> Label

  @Namespace private var transition

  init(
    mediaId: Int, mediaType: String, title: String? = nil, backdropURL: URL? = nil,
    posterURL: URL? = nil, previewURL: URL? = nil,
    cornerRadius: CGFloat = DesignTokens.CornerRadius.poster,
    @ViewBuilder label: @escaping () -> Label
  ) {
    self.mediaId = mediaId
    self.mediaType = mediaType
    self.title = title
    self.backdropURL = backdropURL
    self.posterURL = posterURL
    self.previewURL = previewURL
    self.cornerRadius = cornerRadius
    self.label = label
  }

  init(item: SearchResult, mediaType: String, @ViewBuilder label: @escaping () -> Label) {
    self.init(
      mediaId: item.id,
      mediaType: mediaType,
      title: item.displayTitle,
      backdropURL: item.hdBackdropURL ?? item.backdropURL,
      posterURL: item.imageURL,
      label: label
    )
  }

  var body: some View {
    NavigationLink {
      MediaDetailView(
        mediaId: mediaId,
        mediaType: mediaType,
        initialBackdropURL: backdropURL,
        initialTitle: title,
        initialPosterURL: posterURL,
        initialPreviewURL: previewURL
      )
      .navigationTransition(.zoom(sourceID: mediaId, in: transition))
    } label: {
      label()
    }
    .buttonStyle(DetailPressStyle())
    .matchedTransitionSource(id: mediaId, in: transition) { source in
      source.clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }
  }
}

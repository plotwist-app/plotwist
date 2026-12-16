//
//  WatchedCheck.swift
//  Plotwist
//

import SwiftUI

/// One-tap "I watched this". Fills at once; the request runs behind it.
struct WatchedCheck: View {
  let isWatched: Bool
  var size: CGFloat = 28
  let action: () -> Void

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    Button(action: action) {
      ZStack {
        Circle()
          .strokeBorder(Color.appMutedForegroundAdaptive.opacity(0.45), lineWidth: 1.5)
          .opacity(isWatched ? 0 : 1)

        Circle()
          .fill(Color.green)
          .scaleEffect(isWatched || reduceMotion ? 1 : 0.4)
          .opacity(isWatched ? 1 : 0)

        Image(systemName: "checkmark")
          .font(.system(size: size * 0.44, weight: .semibold))
          .foregroundColor(.white)
          .scaleEffect(isWatched || reduceMotion ? 1 : 0.3)
          .opacity(isWatched ? 1 : 0)
      }
      .frame(width: size, height: size)
      .frame(width: 48, height: 48)
      .contentShape(Rectangle())
    }
    .buttonStyle(DetailPressStyle(scale: 0.86))
    .animation(.pop, value: isWatched)
    .accessibilityLabel(isWatched ? L10n.current.watched : L10n.current.markAsWatched)
    .accessibilityAddTraits(isWatched ? .isSelected : [])
  }
}

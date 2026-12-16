//
//  StarRatingView.swift
//  Plotwist
//

import SwiftUI

struct StarRatingView: View {
  @Binding var rating: Double
  let maxRating: Int = 5
  let size: CGFloat
  let interactive: Bool

  init(rating: Binding<Double>, size: CGFloat = 24, interactive: Bool = true) {
    self._rating = rating
    self.size = size
    self.interactive = interactive
  }

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var spacing: CGFloat { size > 30 ? 14 : 4 }

  var body: some View {
    HStack(spacing: spacing) {
      ForEach(1...maxRating, id: \.self) { index in
        Image(systemName: starImage(for: index))
          .font(.system(size: size))
          .foregroundColor(starColor(for: index))
          .frame(width: size, height: size)
          // The star under the finger jumps as it fills.
          .keyframeAnimator(
            initialValue: 1.0, trigger: interactive && !reduceMotion && isEdge(index) ? rating : 0
          ) { star, scale in
            star.scaleEffect(scale)
          } keyframes: { _ in
            SpringKeyframe(1.22, duration: 0.12, spring: .snappy)
            SpringKeyframe(1.0, duration: 0.35, spring: .bouncy)
          }
      }
    }
    .frame(height: interactive ? max(size, 48) : size)
    .contentShape(Rectangle())
    .gesture(
      interactive
        ? DragGesture(minimumDistance: 0)
            .onChanged { value in
              updateRating(at: value.location.x)
            }
            .onEnded { value in
              updateRating(at: value.location.x)
            }
        : nil
    )
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(L10n.current.review)
    .accessibilityValue(DetailFormat.rating(rating))
    .accessibilityAdjustableAction { direction in
      guard interactive else { return }
      let step = direction == .increment ? 0.5 : -0.5
      rating = max(0.5, min(Double(maxRating), rating + step))
    }
  }

  private func isEdge(_ index: Int) -> Bool {
    Int(rating.rounded(.up)) == index
  }

  private func updateRating(at x: CGFloat) {
    let starWidth = size + spacing
    let clampedX = max(0, min(x, starWidth * CGFloat(maxRating) - spacing))
    let starIndex = clampedX / starWidth
    let fraction = starIndex - floor(starIndex)
    let newRating = fraction < 0.5
      ? floor(starIndex) + 0.5
      : floor(starIndex) + 1.0
    let clamped = max(0.5, min(Double(maxRating), newRating))
    if clamped != rating {
      rating = clamped
      Haptics.selection()
    }
  }

  private func starImage(for index: Int) -> String {
    let fillLevel = rating - Double(index - 1)

    if fillLevel >= 1.0 {
      return "star.fill"
    } else if fillLevel >= 0.5 {
      return "star.leadinghalf.filled"
    } else {
      return "star.fill"
    }
  }

  private func starColor(for index: Int) -> Color {
    let fillLevel = rating - Double(index - 1)
    
    if fillLevel >= 1.0 {
      return .appStarYellow
    } else if fillLevel >= 0.5 {
      return .appStarYellow
    } else {
      return Color.gray.opacity(0.3)
    }
  }
}

// MARK: - Preview
#Preview {
  VStack(spacing: 20) {
    StarRatingView(rating: .constant(0), size: 32)
    StarRatingView(rating: .constant(2.5), size: 32)
    StarRatingView(rating: .constant(5), size: 32)
    StarRatingView(rating: .constant(3.5), size: 24, interactive: false)
  }
  .padding()
}

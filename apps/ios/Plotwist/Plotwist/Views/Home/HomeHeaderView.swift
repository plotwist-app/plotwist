//
//  HomeHeaderView.swift
//  Plotwist
//

import SwiftUI

struct HomeHeaderView: View {
  let greeting: String
  let username: String?
  let isLoading: Bool
  var isGuestMode: Bool = false
  var hasDisplayName: Bool = false
  var onNotificationsTapped: (() -> Void)?

  @ObservedObject private var recommendationStore = RecommendationStore.shared

  var body: some View {
    HStack(spacing: 16) {
      if isLoading {
        RoundedRectangle(cornerRadius: 4)
          .fill(Color.appBorderAdaptive)
          .frame(width: 180, height: 24)
      } else if let username {
        if isGuestMode || hasDisplayName {
          (Text("\(greeting), ")
            .font(.app(.title, .medium))
            .foregroundColor(.appForegroundAdaptive)
            + Text("\(username)")
            .font(.app(.title, .medium))
            .foregroundColor(.appForegroundAdaptive))
        } else {
          (Text("\(greeting), ")
            .font(.app(.title, .medium))
            .foregroundColor(.appForegroundAdaptive)
            + Text("@\(username)")
            .font(.app(.title, .medium))
            .foregroundColor(.appMutedForegroundAdaptive))
        }
      } else {
        Text(greeting)
          .font(.app(.title, .medium))
          .foregroundColor(.appForegroundAdaptive)
      }

      Spacer()

      if isLoading {
        Circle()
          .fill(Color.appBorderAdaptive)
          .frame(width: 32, height: 32)
      } else {
        Button {
          onNotificationsTapped?()
        } label: {
          ZStack(alignment: .topTrailing) {
            Image(systemName: "bell")
              .font(.system(size: 20))
              .foregroundColor(.appForegroundAdaptive)
              .frame(width: 44, height: 44)

            if recommendationStore.unreadCount > 0 {
              Circle()
                .fill(Color.appDestructive)
                .frame(width: 8, height: 8)
                .offset(x: -8, y: 9)
            }
          }
        }
        .buttonStyle(DetailPressStyle(scale: 0.9))
        .padding(.trailing, -10)
        .accessibilityLabel(L10n.current.notifications)
      }
    }
    .tracking(-0.4)
    .task {
      await recommendationStore.fetchReceived()
    }
  }
}

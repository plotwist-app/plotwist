//
//  ProfileTabSubviews.swift
//  Plotwist
//

import SwiftUI

// MARK: - Profile Status Tabs
struct ProfileStatusTabs: View {
  @Binding var selectedTab: ProfileStatusTab
  let strings: Strings
  var statusCounts: [String: Int] = [:]
  var onReorder: (() -> Void)? = nil

  private func count(for tab: ProfileStatusTab) -> Int {
    statusCounts[tab.rawValue] ?? 0
  }

  var body: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 8) {
        if let onReorder {
          Button {
            onReorder()
          } label: {
            Image(systemName: "arrow.up.arrow.down")
              .font(.system(size: 12, weight: .medium))
              .foregroundColor(.appMutedForegroundAdaptive)
              .frame(width: 34, height: 34)
              .background(Color.appInputFilled)
              .clipShape(Capsule())
          }
          .buttonStyle(.plain)
        }

        ForEach(ProfileStatusTab.allCases, id: \.self) { tab in
          let isSelected = selectedTab == tab

          Button {
            Haptics.selection()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
              selectedTab = tab
            }
          } label: {
            HStack(spacing: 6) {
              Image(systemName: tab.icon)
                .font(.system(size: 12))
                .foregroundColor(isSelected ? tab.color : .appMutedForegroundAdaptive)
                .contentTransition(.interpolate)

              Text(tab.displayName(strings: strings))
                .font(.app(.footnote, .medium))
                .foregroundColor(isSelected ? .appForegroundAdaptive : .appMutedForegroundAdaptive)
                .contentTransition(.interpolate)

              if count(for: tab) > 0 && isSelected {
                CollectionCountBadge(count: count(for: tab))
                  .transition(.scale.combined(with: .opacity))
              }
            }
            .padding(.horizontal, 12)
            .frame(height: 34)
            .background(Color.appInputFilled)
            .clipShape(Capsule())
          }
          .buttonStyle(.plain)
        }
      }
      .padding(.horizontal, 24)
    }
  }
}

//
//  ProfileSectionScreen.swift
//  Plotwist
//

import SwiftUI

/// A part of a profile (collection, reviews, stats) opened on its own page.
struct ProfileSectionScreen<Content: View>: View {
  let title: String
  @ViewBuilder let content: () -> Content

  @Environment(\.dismiss) private var dismiss

  var body: some View {
    ZStack {
      Color.appBackgroundAdaptive.ignoresSafeArea()
      ScrollView(showsIndicators: false) {
        VStack(alignment: .leading, spacing: 16) {
          Text(title)
            .pageTitleStyle()
            .foregroundColor(.appForegroundAdaptive)
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, DetailMetrics.horizontalPadding)
          content()
        }
        .padding(.top, 4)
        .padding(.bottom, 120)
      }
      .safeAreaInset(edge: .top, spacing: 0) {
        HStack {
          Button { dismiss() } label: {
            ProfileBarIcon(systemName: "chevron.left")
          }
          .buttonStyle(DetailPressStyle())
          Spacer()
        }
        .frame(height: DetailMetrics.topBarHeight)
        .padding(.horizontal, 22)
        .background(Color.appBackgroundAdaptive)
      }
    }
    .navigationBarHidden(true)
  }
}

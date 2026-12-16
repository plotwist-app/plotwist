//
//  TogetherEntryCard.swift
//  Plotwist
//

import SwiftUI

/// The way into Together from Home: the same dark room and fan of posters it opens on.
struct TogetherEntryCard: View {
  let title: String
  let pitch: String
  let cta: String
  let posters: [URL]
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      ZStack(alignment: .bottomTrailing) {
        PosterFan(urls: posters, width: 76)
          .frame(width: 190, height: 120)
          .offset(x: 6, y: 34)

        VStack(alignment: .leading, spacing: 0) {
          Text(title)
            .font(.app(size: 24, weight: .medium))
            .tracking(-0.4)
          Text(pitch)
            .font(.app(.subheadline))
            .opacity(0.7)
            .padding(.top, 6)
            .frame(maxWidth: 230, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
          Spacer(minLength: 16)
          Text(cta)
            .font(.app(.subheadline, .medium))
            .foregroundColor(.black)
            .padding(.horizontal, 18)
            .frame(height: 40)
            .background(Capsule().fill(.white))
        }
        .foregroundColor(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(22)
      }
      .frame(height: 210)
      .background(Color.appFeatureCardBackground)
      .clipShape(RoundedRectangle(cornerRadius: 24))
      .overlay(
        RoundedRectangle(cornerRadius: 24).strokeBorder(Color.appDividerAdaptive, lineWidth: 1))
      .contentShape(RoundedRectangle(cornerRadius: 24))
    }
    .buttonStyle(DetailPressStyle())
  }
}

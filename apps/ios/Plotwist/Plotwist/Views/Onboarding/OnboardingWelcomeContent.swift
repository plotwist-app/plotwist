//
//  OnboardingWelcomeContent.swift
//  Plotwist
//

import SwiftUI

struct OnboardingWelcomeContent: View {
  let onContinue: () -> Void
  @State private var strings = L10n.current
  
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Spacer()
      
      // App Icon
      Image("PlotistLogo")
        .resizable()
        .frame(width: 48, height: 48)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.bottom, 16)
      
      // Title
      Text(strings.onboardingWelcomeTitle)
        .font(.app(size: 28, weight: .medium))
        .foregroundColor(.white)
        .padding(.bottom, 8)
      
      // Description
      Text(strings.onboardingWelcomeSubtitle)
        .font(.app(.subheadline))
        .foregroundColor(.white.opacity(0.7))
        .padding(.bottom, 24)
      
      // CTA Button
      Button(action: onContinue) {
        Text(strings.onboardingGetStarted)
          .font(.app(size: 16, weight: .medium))
          .foregroundColor(.black)
          .frame(maxWidth: .infinity)
          .frame(height: 52)
          .background(Color.white)
          .clipShape(Capsule())
      }
    }
    .padding(.horizontal, 24)
    .padding(.top, 24)
    .padding(.bottom, 0)
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

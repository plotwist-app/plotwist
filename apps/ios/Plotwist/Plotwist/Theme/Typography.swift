//
//  Typography.swift
//  Plotwist
//

import CoreText
import SwiftUI
import UIKit

/// Instrument Sans, in two weights only: regular to read, medium to name things.
/// Glyphs it does not have (Japanese) fall back to the system font.
enum AppFont {
  enum Weight {
    case regular
    case medium

    var fontName: String {
      switch self {
      case .regular: return "InstrumentSans-Regular"
      case .medium: return "InstrumentSans-Regular_Medium"
      }
    }
  }

  /// Slightly open by default; large titles close it again.
  static let tracking: CGFloat = 0.16

  static func register() {
    guard let url = Bundle.main.url(forResource: "InstrumentSans", withExtension: "ttf") else {
      assertionFailure("InstrumentSans.ttf is missing from the bundle")
      return
    }
    CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
  }

  static func size(for style: Font.TextStyle) -> CGFloat {
    switch style {
    case .largeTitle: return 34
    case .title: return 30
    case .title2: return 24
    case .title3: return 21
    case .headline: return 17
    case .body, .callout: return 16
    case .subheadline: return 15
    case .footnote: return 13
    case .caption: return 12.5
    case .caption2: return 11.5
    default: return 16
    }
  }

  static func uiFont(size: CGFloat, weight: Weight = .regular) -> UIFont {
    UIFont(name: weight.fontName, size: size) ?? .systemFont(ofSize: size)
  }
}

extension Font {
  /// Scales with the text size chosen by the user.
  static func app(_ style: Font.TextStyle, _ weight: AppFont.Weight = .regular) -> Font {
    .custom(weight.fontName, size: AppFont.size(for: style), relativeTo: style)
  }

  /// Fixed size, for drawings and tight layouts such as share cards.
  static func app(size: CGFloat, weight: AppFont.Weight = .regular) -> Font {
    .custom(weight.fontName, fixedSize: size)
  }
}

extension View {
  /// Name of a title, season or episode at the top of its page.
  func pageTitleStyle() -> some View {
    font(.app(.largeTitle, .medium)).tracking(-0.5)
  }

  /// Greeting on Home and title of a sheet.
  func screenTitleStyle() -> some View {
    font(.app(.title, .medium)).tracking(-0.4)
  }

  func sectionTitleStyle() -> some View {
    font(.app(.title3, .medium)).tracking(0)
  }
}

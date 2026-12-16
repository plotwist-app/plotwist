//
//  Motion.swift
//  Plotwist
//

import SwiftUI

/// Every animated change picks one of these, so the app moves as one thing.
/// All of them are springs: a new tap takes over from wherever the last one was.
extension Animation {
  /// Layout changes: rows entering, text unfolding, progress filling.
  static let soft = Animation.spring(response: 0.5, dampingFraction: 0.86)
  /// Small confirmations under the finger: checks, stars, hearts.
  static let pop = Animation.spring(response: 0.38, dampingFraction: 0.6)
  /// Bars, toasts and selection marks.
  static let snap = Animation.spring(response: 0.35, dampingFraction: 0.86)
}

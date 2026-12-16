//
//  Toast.swift
//  Plotwist
//

import SwiftUI

struct Toast: Identifiable, Equatable {
  let id = UUID()
  let message: String
  var actionTitle: String? = nil
  var action: (() -> Void)? = nil

  static func == (lhs: Toast, rhs: Toast) -> Bool { lhs.id == rhs.id }
}

/// One message at a time, above the tab bar or the fixed actions.
@MainActor
final class ToastCenter: ObservableObject {
  static let shared = ToastCenter()

  @Published private(set) var current: Toast?
  private var dismissal: Task<Void, Never>?

  private init() {}

  func show(_ message: String, actionTitle: String? = nil, action: (() -> Void)? = nil) {
    let toast = Toast(message: message, actionTitle: actionTitle, action: action)
    withAnimation(.snap) { current = toast }
    UIAccessibility.post(notification: .announcement, argument: message)

    dismissal?.cancel()
    dismissal = Task {
      try? await Task.sleep(for: .seconds(action == nil ? 3 : 5))
      guard !Task.isCancelled else { return }
      dismiss()
    }
  }

  func showError() {
    Haptics.notification(.error)
    show(L10n.current.somethingWentWrong)
  }

  func dismiss() {
    dismissal?.cancel()
    withAnimation(.snap) { current = nil }
  }
}

struct ToastOverlay: View {
  @ObservedObject private var center = ToastCenter.shared
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    ZStack(alignment: .bottom) {
      if let toast = center.current {
        HStack(spacing: 12) {
          Text(toast.message)
            .font(.app(.subheadline))
            .foregroundColor(.appBackgroundAdaptive)
            .lineLimit(2)
            .frame(maxWidth: .infinity, alignment: .leading)

          if let title = toast.actionTitle, let action = toast.action {
            Button {
              center.dismiss()
              action()
            } label: {
              Text(title)
                .font(.app(.subheadline, .medium))
                .underline()
                .foregroundColor(.appBackgroundAdaptive)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(DetailPressStyle())
          }
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 52)
        .background(Color.appForegroundAdaptive)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.poster))
        .shadow(color: .black.opacity(0.16), radius: 16, y: 6)
        .padding(.horizontal, 16)
        .gesture(
          DragGesture(minimumDistance: 8).onEnded { value in
            if value.translation.height > 12 { center.dismiss() }
          }
        )
        .id(toast.id)
        .transition(
          reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
      }
    }
    .frame(maxWidth: .infinity)
  }
}

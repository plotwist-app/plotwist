//
//  FollowButton.swift
//  Plotwist
//

import SwiftUI

struct FollowButton: View {
  let userId: String
  @Binding var followersCount: Int
  var onFollowChanged: ((Bool) -> Void)? = nil

  @State private var isFollowing = false
  @State private var theyFollowMe = false
  @State private var isLoading = true
  @State private var isProcessing = false

  private var buttonLabel: String {
    if isFollowing {
      return L10n.current.unfollowAction
    } else if theyFollowMe {
      return L10n.current.followBackAction
    } else {
      return L10n.current.followAction
    }
  }

  var body: some View {
    Button {
      Task { await toggleFollow() }
    } label: {
      Text(buttonLabel)
        .font(.app(.subheadline, .medium))
        .foregroundColor(isFollowing ? .appForegroundAdaptive : .appBackgroundAdaptive)
        .contentTransition(.opacity)
        .padding(.horizontal, 28)
        .frame(height: 44)
        .background(isFollowing ? Color.appInputFilled : Color.appForegroundAdaptive, in: Capsule())
        .opacity(isLoading ? 0 : 1)
    }
    .buttonStyle(DetailPressStyle())
    .disabled(isLoading || isProcessing)
    .task { await checkFollowStatus() }
  }

  private func checkFollowStatus() async {
    defer { isLoading = false }

    async let followCheck = FollowService.shared.getFollow(userId: userId)
    async let reverseCheck = FollowService.shared.doesUserFollowMe(userId: userId)

    do {
      let follow = try await followCheck
      isFollowing = follow != nil
    } catch {
      isFollowing = false
    }

    do {
      theyFollowMe = try await reverseCheck
    } catch {
      theyFollowMe = false
    }
  }

  private func toggleFollow() async {
    isProcessing = true
    defer { isProcessing = false }

    let wasFollowing = isFollowing

    withAnimation(.snap) {
      isFollowing.toggle()
      followersCount += isFollowing ? 1 : -1
    }
    Haptics.impact(isFollowing ? .medium : .light)

    do {
      if wasFollowing {
        try await FollowService.shared.unfollowUser(userId: userId)
      } else {
        try await FollowService.shared.followUser(userId: userId)
      }
      onFollowChanged?(isFollowing)
    } catch {
      withAnimation(.snap) {
        isFollowing = wasFollowing
        followersCount += wasFollowing ? 1 : -1
      }
    }
  }
}

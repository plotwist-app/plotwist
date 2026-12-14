//
//  ReviewSheet.swift
//  Plotwist
//

import SwiftUI

struct ReviewSheet: View {
  let mediaId: Int
  let mediaType: String
  let seasonNumber: Int?
  let episodeNumber: Int?
  let existingReview: Review?
  let mediaTitle: String?
  let mediaPosterPath: String?
  let mediaYear: String?
  let onSaved: (() -> Void)?
  let onDeleted: (() -> Void)?
  @Environment(\.dismiss) private var dismiss
  @ObservedObject private var themeManager = ThemeManager.shared

  @State private var rating: Double = 0
  @State private var reviewText: String = ""
  @State private var hasSpoilers: Bool = false
  @State private var isLoading: Bool = false
  @State private var isDeleting: Bool = false
  @State private var showErrorAlert: Bool = false
  @State private var showDeleteConfirmation: Bool = false
  @State private var selectedDetent: PresentationDetent
  @State private var isSaved = false
  /// Fixed when the sheet opens: saving gives the parent a review, and the form
  /// must not turn into its editing version while it is leaving.
  @State private var isEditing: Bool
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var showSuccessState: Bool = false
  @State private var showShareSheet: Bool = false
  @State private var currentUser: User?
  @State private var restingHeight: CGFloat
  @FocusState private var isTextEditorFocused: Bool

  init(
    mediaId: Int, mediaType: String, seasonNumber: Int? = nil, episodeNumber: Int? = nil,
    existingReview: Review? = nil, mediaTitle: String? = nil, mediaPosterPath: String? = nil,
    mediaYear: String? = nil, onSaved: (() -> Void)? = nil, onDeleted: (() -> Void)? = nil
  ) {
    self.mediaId = mediaId
    self.mediaType = mediaType
    self.seasonNumber = seasonNumber
    self.episodeNumber = episodeNumber
    self.existingReview = existingReview
    self.mediaTitle = mediaTitle
    self.mediaPosterPath = mediaPosterPath
    self.mediaYear = mediaYear
    self.onSaved = onSaved
    self.onDeleted = onDeleted

    _restingHeight = State(initialValue: Self.formHeight(for: existingReview))
    _isEditing = State(initialValue: existingReview != nil)
    _selectedDetent = State(
      initialValue: .height(Self.formHeight(for: existingReview)))

    if let existingReview = existingReview {
      _rating = State(initialValue: existingReview.rating)
      _reviewText = State(initialValue: existingReview.review)
      _hasSpoilers = State(initialValue: existingReview.hasSpoilers)
    }
  }

  var body: some View {
    FloatingSheetContainer {
      if showSuccessState {
        successView
      } else {
        formView
          .transition(.opacity.animation(.easeOut(duration: 0.12)))
      }
    }
    .presentationDetents(
      showSuccessState ? [.height(256)] : [.height(restingHeight), .large],
      selection: $selectedDetent
    )
    .presentationBackground { Color.appSheetBackgroundAdaptive.ignoresSafeArea() }
    .presentationDragIndicator(.visible)
    .presentationCornerRadius(32)
    .preferredColorScheme(themeManager.current.colorScheme)
    .alert(L10n.current.somethingWentWrong, isPresented: $showErrorAlert) {
      Button("OK", role: .cancel) {}
    }
    .alert(L10n.current.deleteReview, isPresented: $showDeleteConfirmation) {
      Button(L10n.current.cancel, role: .cancel) {}
      Button(L10n.current.delete, role: .destructive) {
        deleteReview()
      }
    } message: {
      Text(L10n.current.deleteReviewConfirmation)
    }
    .onChange(of: isTextEditorFocused) { _, focused in
      if focused {
        withAnimation { selectedDetent = .large }
      }
    }
    .task {
      if existingReview == nil {
        AnalyticsService.shared.track(.reviewStarted(tmdbId: mediaId, mediaType: mediaType))
      }
      if mediaTitle != nil {
        currentUser = try? await AuthService.shared.getCurrentUser()
      }
    }
    .sheet(isPresented: $showShareSheet) {
      if let title = mediaTitle {
        ShareReviewSheet(
          review: buildReviewListItem(),
          mediaTitle: title,
          mediaPosterPath: mediaPosterPath,
          mediaYear: mediaYear
        )
      }
    }
  }

  private var verdict: String {
    let strings = L10n.current
    switch rating {
    case 0: return strings.whatDidYouThink
    case ...1: return strings.verdictDisliked
    case ...2: return strings.verdictWeak
    case ..<3.5: return strings.verdictOk
    case ..<4.5: return strings.verdictLiked
    case ..<5: return strings.verdictGreat
    default: return strings.verdictFavorite
    }
  }

  private var formView: some View {
    ScrollView {
      VStack(spacing: 0) {
        if let mediaTitle {
          Text(mediaTitle)
            .font(.app(.subheadline))
            .foregroundColor(.appMutedForegroundAdaptive)
            .lineLimit(1)
            .padding(.bottom, 6)
        }

        // The word answers the finger, so the score is felt before it is read.
        ZStack {
          Text(verdict)
            .screenTitleStyle()
            .foregroundColor(.appForegroundAdaptive)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .id(verdict)
            .transition(
              reduceMotion
                ? .opacity
                : .asymmetric(
                  insertion: .offset(y: 14).combined(with: .opacity),
                  removal: .offset(y: -14).combined(with: .opacity)))
        }
        .frame(height: 42)
        .animation(.snap, value: verdict)
        .accessibilityAddTraits(.isHeader)

        StarRatingView(rating: $rating, size: 40)
          .padding(.top, 14)
          .padding(.bottom, 24)

        TextField(
          "", text: $reviewText,
          prompt: Text(L10n.current.commentIfYouWant)
            .foregroundColor(.appMutedForegroundAdaptive),
          axis: .vertical
        )
        .accessibilityLabel(L10n.current.commentIfYouWant)
        .font(.app(.body))
        .foregroundColor(.appForegroundAdaptive)
        .lineLimit(3...8)
        .lineSpacing(4)
        .focused($isTextEditorFocused)
        .padding(16)
        .background(Color.appInputFilled)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.poster))

        if !trimmedReview.isEmpty {
          Toggle(isOn: $hasSpoilers) {
            Text(L10n.current.containSpoilers)
              .font(.app(.callout))
              .foregroundColor(.appForegroundAdaptive)
          }
          .tint(.green)
          .padding(.top, 16)
          .transition(.opacity)
        }

        saveButton
          .padding(.top, 24)

        if isEditing {
          Button(action: { showDeleteConfirmation = true }) {
            Text(L10n.current.deleteReview)
              .font(.app(.callout, .medium))
              .underline()
              .foregroundColor(.appForegroundAdaptive)
              .opacity(isDeleting ? 0.4 : 1)
              .frame(maxWidth: .infinity)
              .frame(height: 48)
              .contentShape(Rectangle())
          }
          .buttonStyle(DetailPressStyle())
          .disabled(isLoading || isDeleting)
          .padding(.top, 8)
        }
      }
      .animation(.snap, value: trimmedReview.isEmpty)
      .padding(.horizontal, DetailMetrics.horizontalPadding)
      .padding(.top, 36)
      .padding(.bottom, 16)
    }
    .scrollBounceBehavior(.basedOnSize)
    .scrollDismissesKeyboard(.interactively)
  }

  /// Closes into a check once the review is saved.
  private var saveButton: some View {
    Button(action: submitReview) {
      // Only the background changes width. The label and the check stay outside
      // it, so neither drifts while it closes.
      ZStack {
        RoundedRectangle(cornerRadius: isSaved ? 26 : DesignTokens.CornerRadius.input)
          .fill(Color.appForegroundAdaptive.opacity(isFormValid ? 1 : 0.35))
          .frame(maxWidth: isSaved ? 52 : .infinity)
        // A second layer over the first, so the button never shows through.
        RoundedRectangle(cornerRadius: isSaved ? 26 : DesignTokens.CornerRadius.input)
          .fill(Color.appSuccess)
          .frame(maxWidth: isSaved ? 52 : .infinity)
          .opacity(isSaved ? 1 : 0)
        Text(L10n.current.saveReview)
          .font(.app(.callout, .medium))
          .foregroundColor(.appBackgroundAdaptive)
          .opacity(isSaved ? 0 : (isLoading ? 0.5 : 1))
          .animation(.easeOut(duration: 0.12), value: isSaved)
          .animation(.easeOut(duration: 0.12), value: isLoading)
        Image(systemName: "checkmark")
          .font(.system(size: 20, weight: .semibold))
          .foregroundColor(.white)
          .scaleEffect(isSaved ? 1 : 0.4)
          .opacity(isSaved ? 1 : 0)
          .animation(.pop.delay(0.1), value: isSaved)
      }
      .frame(maxWidth: .infinity)
      .frame(height: 52)
    }
    .buttonStyle(DetailPressStyle(pressedOpacity: 1))
    .disabled(!isFormValid)
    .allowsHitTesting(!isLoading && !isDeleting && !isSaved)
    .animation(.easeOut(duration: 0.2), value: isFormValid)
  }

  private var successView: some View {
    VStack(spacing: 0) {
      Text(L10n.current.reviewPublished)
        .screenTitleStyle()
        .foregroundColor(.appForegroundAdaptive)
        .padding(.top, 36)

      Text(L10n.current.reviewSharePrompt)
        .font(.app(.callout))
        .foregroundColor(.appMutedForegroundAdaptive)
        .padding(.top, 8)
        .padding(.bottom, 28)

      DetailActionButton(
        title: L10n.current.shareReview, icon: "square.and.arrow.up", isProminent: true
      ) {
        showShareSheet = true
      }

      Button {
        dismiss()
      } label: {
        Text(L10n.current.maybeLater)
          .font(.app(.callout, .medium))
          .underline()
          .foregroundColor(.appForegroundAdaptive)
          .frame(maxWidth: .infinity)
          .frame(height: 48)
          .contentShape(Rectangle())
      }
      .buttonStyle(DetailPressStyle())
      .padding(.top, 8)
    }
    .multilineTextAlignment(.center)
    .padding(.horizontal, DetailMetrics.horizontalPadding)
    .padding(.bottom, 16)
    // Waits for the form to leave, so the two never overlap.
    .transition(.opacity.animation(.easeOut(duration: 0.25).delay(0.14)))
  }

  private var trimmedReview: String {
    reviewText.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  /// Typing opens the large detent, so only a saved text needs the spoiler row here.
  private static func formHeight(for review: Review?) -> CGFloat {
    guard let review else { return 364 }
    return review.review.isEmpty ? 420 : 468
  }

  private var isFormValid: Bool {
    // A score alone is enough; the text is optional.
    rating > 0
  }

  private func submitReview() {
    guard isFormValid, !isLoading, !isDeleting, !isSaved else { return }
    isTextEditorFocused = false
    isLoading = true

    Task {
      do {
        let reviewData = ReviewData(
          tmdbId: mediaId,
          mediaType: mediaType == "movie" ? "MOVIE" : "TV_SHOW",
          review: trimmedReview,
          rating: rating,
          hasSpoilers: hasSpoilers && !trimmedReview.isEmpty,
          seasonNumber: seasonNumber,
          episodeNumber: episodeNumber,
          language: Language.current.rawValue
        )

        if let existingReview = existingReview {
          try await ReviewService.shared.updateReview(id: existingReview.id, reviewData)
        } else {
          try await ReviewService.shared.createReview(reviewData)
        }

        // Track review submitted
        AnalyticsService.shared.track(
          .reviewSubmitted(
            tmdbId: mediaId,
            mediaType: mediaType,
            rating: rating,
            hasText: !trimmedReview.isEmpty
          ))

        await MainActor.run {
          withAnimation(.snap) {
            isLoading = false
            isSaved = true
          }
          Haptics.notification(.success)
          onSaved?()
        }
        try? await Task.sleep(for: .milliseconds(750))

        await MainActor.run {
          if !isEditing && mediaTitle != nil {
            withAnimation(.snap) {
              showSuccessState = true
              selectedDetent = .height(256)
            }
          } else {
            dismiss()
          }
        }
      } catch {
        await MainActor.run {
          isLoading = false
          showErrorAlert = true
        }
      }
    }
  }

  private func buildReviewListItem() -> ReviewListItem {
    let userId = currentUser?.id ?? ""
    let username = currentUser?.username ?? ""
    let avatarUrl = currentUser?.avatarUrl

    return ReviewListItem(
      id: UUID().uuidString,
      userId: userId,
      tmdbId: mediaId,
      mediaType: mediaType == "movie" ? "MOVIE" : "TV_SHOW",
      review: reviewText,
      rating: rating,
      hasSpoilers: hasSpoilers,
      seasonNumber: seasonNumber,
      episodeNumber: episodeNumber,
      language: Language.current.rawValue,
      createdAt: ISO8601DateFormatter().string(from: Date()),
      user: ReviewUser(id: userId, username: username, avatarUrl: avatarUrl),
      likeCount: 0,
      replyCount: 0,
      userLike: nil
    )
  }

  private func deleteReview() {
    guard let existingReview = existingReview else { return }

    isDeleting = true

    Task {
      do {
        try await ReviewService.shared.deleteReview(
          id: existingReview.id,
          tmdbId: mediaId,
          mediaType: mediaType == "movie" ? "MOVIE" : "TV_SHOW",
          seasonNumber: existingReview.seasonNumber,
          episodeNumber: existingReview.episodeNumber
        )

        // Track review deleted
        AnalyticsService.shared.track(.reviewDeleted(tmdbId: mediaId, mediaType: mediaType))

        await MainActor.run {
          isDeleting = false
          Haptics.notification(.success)
          onDeleted?()
          dismiss()
        }
      } catch {
        await MainActor.run {
          isDeleting = false
          showErrorAlert = true
        }
      }
    }
  }
}

// MARK: - Preview
#Preview {
  ReviewSheet(
    mediaId: 550, mediaType: "movie", mediaTitle: "Fight Club", mediaPosterPath: nil,
    mediaYear: "1999")
}

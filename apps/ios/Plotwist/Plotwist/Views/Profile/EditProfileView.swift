//
//  EditProfileView.swift
//  Plotwist
//

import SwiftUI

/// Profile data, preferences and app settings on a single page.
struct EditProfileView: View {
  let initialUser: User

  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var systemColorScheme
  @ObservedObject private var themeManager = ThemeManager.shared
  @ObservedObject private var subscriptionService = SubscriptionService.shared
  @State private var strings = L10n.current
  @State private var user: User
  @State private var userPreferences: UserPreferences?
  @State private var isLoadingPreferences = true
  @State private var streamingProviders: [StreamingProvider] = []
  @State private var showAvatarPicker = false
  @State private var showDeleteAccountAlert = false
  @State private var isDeletingAccount = false
  @State private var showPaywall = false

  init(user: User) {
    self.initialUser = user
    self._user = State(initialValue: user)
  }

  private var effectiveColorScheme: ColorScheme {
    themeManager.current.colorScheme ?? systemColorScheme
  }

  private var currentRegionName: String? {
    guard let region = userPreferences?.watchRegion else { return nil }
    return Locale(identifier: Language.current.rawValue).localizedString(forRegionCode: region) ?? region
  }

  private var selectedProviders: [StreamingProvider] {
    guard let ids = userPreferences?.watchProvidersIds else { return [] }
    return streamingProviders.filter { ids.contains($0.providerId) }
  }

  var body: some View {
    ZStack {
      Color.appBackgroundAdaptive.ignoresSafeArea()

      ScrollView(showsIndicators: false) {
        // Each section is type-erased: the full nested type of this screen
        // overflowed the stack when Swift decoded it in Release builds.
        VStack(alignment: .leading, spacing: 0) {
          AnyView(profilePictureSection)

          AnyView(group(strings.information) { informationRows })
          DetailDivider()
          AnyView(group(strings.preferences) { preferenceRows })
          DetailDivider()
          AnyView(group(strings.settings) { settingsRows })
          DetailDivider()
          AnyView(accountRows)
          AnyView(debugSection)
        }
        .padding(.bottom, 100)
      }
      .safeAreaInset(edge: .top, spacing: 0) { headerView }
    }
    .navigationBarHidden(true)
    .preferredColorScheme(effectiveColorScheme)
    .task { await loadPreferences() }
    .onReceive(NotificationCenter.default.publisher(for: .languageChanged)) { _ in
      strings = L10n.current
    }
    .onReceive(NotificationCenter.default.publisher(for: .profileUpdated)) { _ in
      Task {
        await loadPreferences()
        await reloadUser()
      }
    }
  }

  // MARK: - Header
  private var headerView: some View {
    HStack {
      Button { dismiss() } label: {
        ProfileBarIcon(systemName: "chevron.left")
      }
      .buttonStyle(DetailPressStyle())
      Spacer()
    }
    .frame(height: DetailMetrics.topBarHeight)
    .overlay {
      Text(strings.profile)
        .font(.app(.headline, .medium))
        .foregroundColor(.appForegroundAdaptive)
        .accessibilityAddTraits(.isHeader)
    }
    .padding(.horizontal, 22)
    .background(Color.appBackgroundAdaptive)
  }

  // MARK: - Profile Picture Section
  private var profilePictureSection: some View {
    VStack(spacing: 12) {
      Button {
        showAvatarPicker = true
      } label: {
        ZStack(alignment: .bottomTrailing) {
          ProfileAvatar(
            avatarURL: user.avatarImageURL,
            username: user.username,
            size: 96
          )

          Image(systemName: "camera")
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(.appForegroundAdaptive)
            .frame(width: 30, height: 30)
            .background(Color.appInputFilled)
            .clipShape(Circle())
            .overlay(
              Circle()
                .stroke(Color.appBackgroundAdaptive, lineWidth: 2)
            )
            .offset(x: 2, y: 2)
        }
      }
      .buttonStyle(DetailPressStyle())
      .accessibilityLabel(strings.editPicture)
    }
    .frame(maxWidth: .infinity)
    .padding(.top, 8)
    .padding(.bottom, 24)
    .fullScreenCover(isPresented: $showAvatarPicker) {
      AvatarImagePickerView(user: user) { newAvatarURL in
        user.avatarUrl = newAvatarURL
      }
    }
  }

  // MARK: - Rows

  private func group<Rows: View>(_ title: String, @ViewBuilder rows: () -> Rows) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      DetailSectionTitle(text: title)
        .padding(.horizontal, DetailMetrics.horizontalPadding)
        .padding(.bottom, 4)
      rows()
    }
  }

  private func link<Destination: View>(
    _ label: String, value: String? = nil, @ViewBuilder destination: () -> Destination
  ) -> some View {
    NavigationLink(destination: destination()) {
      SettingsRow(label: label, value: value)
    }
    .buttonStyle(DetailPressStyle())
  }

  @ViewBuilder
  private var informationRows: some View {
    link(strings.name, value: user.displayName) {
      EditNameView(currentDisplayName: user.displayName)
    }
    link(strings.username, value: user.username) {
      EditUsernameView(currentUsername: user.username)
    }
    link(strings.biography, value: user.biography) {
      EditBiographyView(currentBiography: user.biography)
    }

    let isPro = user.isPro || subscriptionService.isPro
    Button { showPaywall = true } label: {
      SettingsRow(
        label: strings.planLabel,
        value: isPro ? strings.planActive : strings.planFree,
        badge: isPro ? "PRO" : strings.paywallUpgradeToPro
      )
    }
    .buttonStyle(DetailPressStyle())
    .sheet(isPresented: $showPaywall) {
      PaywallView(source: "profile_plan")
    }
  }

  private var contentNames: String? {
    list(userPreferences?.mediaTypes?.compactMap { ContentTypePreference(rawValue: $0)?.displayName })
  }

  private var genreNames: String? {
    list(userPreferences?.genreIds?.map { OnboardingGenre(id: $0, name: "").name })
  }

  private func list(_ names: [String]?) -> String? {
    guard let names, !names.isEmpty else { return nil }
    return names.joined(separator: ", ")
  }

  @ViewBuilder
  private var preferenceRows: some View {
    link(strings.content, value: contentNames) {
      EditMediaTypesView(currentMediaTypes: userPreferences?.mediaTypes)
    }
    link(strings.genres, value: genreNames) {
      EditGenresView(currentGenreIds: userPreferences?.genreIds)
    }
    link(strings.region, value: currentRegionName) {
      EditRegionView(currentRegion: userPreferences?.watchRegion)
    }
    if let region = userPreferences?.watchRegion {
      link(strings.streamingServices, value: list(selectedProviders.map(\.providerName))) {
        EditStreamingServicesView(
          watchRegion: region,
          selectedIds: userPreferences?.watchProvidersIds ?? []
        )
      }
    } else {
      SettingsRow(label: strings.streamingServices, value: strings.selectRegionFirst, icon: nil)
        .opacity(0.5)
    }
  }

  @ViewBuilder
  private var settingsRows: some View {
    link(strings.theme, value: themeDisplayName(themeManager.current)) { EditThemeView() }
    link(strings.language, value: Language.current.displayName) { EditLanguageView() }
    link(strings.feedbackTitle) { FeedbackView() }
    if let url = URL(string: "https://plotwist.app/\(Language.current.rawValue)/privacy") {
      Link(destination: url) {
        SettingsRow(label: strings.privacyPolicy, icon: "arrow.up.right")
      }
      .buttonStyle(DetailPressStyle())
    }
  }

  @ViewBuilder
  private var accountRows: some View {
    Button {
      Haptics.notification(.warning)
      AuthService.shared.signOut()
    } label: {
      SettingsRow(label: strings.signOut, icon: nil)
    }
    .buttonStyle(DetailPressStyle())

    Button {
      showDeleteAccountAlert = true
    } label: {
      SettingsRow(label: strings.deleteAccount, icon: nil, tint: .appDestructive)
    }
    .buttonStyle(DetailPressStyle())
    .disabled(isDeletingAccount)
    .opacity(isDeletingAccount ? 0.5 : 1)
    .alert(strings.deleteAccountTitle, isPresented: $showDeleteAccountAlert) {
      Button(strings.cancel, role: .cancel) { }
      Button(strings.deleteAccountConfirm, role: .destructive) {
        Task {
          isDeletingAccount = true
          defer { isDeletingAccount = false }
          do {
            try await AuthService.shared.deleteAccount()
          } catch {
            ToastCenter.shared.showError()
          }
        }
      }
    } message: {
      Text(strings.deleteAccountMessage)
    }
  }

  @ViewBuilder
  private var debugSection: some View {
    #if DEBUG
    Spacer().frame(height: 24)
    Button {
      OnboardingService.shared.reset()
      AuthService.shared.signOut()
    } label: {
      Text("Reset onboarding")
        .font(.app(.caption))
        .foregroundColor(.appMutedForegroundAdaptive)
    }
    .buttonStyle(.plain)
    .frame(maxWidth: .infinity, alignment: .center)
    #endif
  }

  // MARK: - Helpers
  private func loadPreferences() async {
    isLoadingPreferences = true
    defer { isLoadingPreferences = false }

    do {
      userPreferences = try await AuthService.shared.getUserPreferences()

      if let region = userPreferences?.watchRegion {
        streamingProviders = try await TMDBService.shared.getStreamingProviders(
          watchRegion: region,
          language: Language.current.rawValue
        )
      }
    } catch {
      print("Error loading preferences: \(error)")
    }
  }

  private func reloadUser() async {
    do {
      let freshUser = try await AuthService.shared.getCurrentUser()
      // Preserve local avatar if we have a pending upload (placeholder URL)
      let localAvatar = user.avatarUrl
      let isPending = localAvatar?.contains("avatar-pending") == true
      user = freshUser
      if isPending {
        user.avatarUrl = localAvatar
      }
    } catch {
      print("Error reloading user: \(error)")
    }
  }

  private func themeDisplayName(_ theme: AppTheme) -> String {
    switch theme {
    case .system: return strings.themeSystem
    case .light: return strings.themeLight
    case .dark: return strings.themeDark
    }
  }
}

// MARK: - Settings Row

/// Name on the left, current value on the right.
struct SettingsRow: View {
  let label: String
  var value: String?
  var badge: String?
  var icon: String? = "chevron.right"
  var tint: Color = .appForegroundAdaptive

  var body: some View {
    HStack(spacing: 10) {
      Text(label)
        .font(.app(.body))
        .foregroundColor(tint)
        .layoutPriority(1)

      Spacer(minLength: 16)

      if let value, !value.isEmpty {
        Text(value)
          .font(.app(.subheadline))
          .foregroundColor(.appMutedForegroundAdaptive)
          .lineLimit(1)
      }

      if let badge { ProBadge(label: badge) }

      if let icon {
        Image(systemName: icon)
          .font(.system(size: 13, weight: .medium))
          .foregroundColor(.appMutedForegroundAdaptive)
      }
    }
    .padding(.horizontal, DetailMetrics.horizontalPadding)
    .frame(minHeight: 50)
    .contentShape(Rectangle())
  }
}

//
//  TogetherView.swift
//  Plotwist
//
//  Picking a movie as a group: set the night up, invite, vote, see the result.
//

import SwiftUI

struct TogetherView: View {
  @Environment(\.dismiss) private var dismiss
  @State private var strings = L10n.current

  enum Step: Equatable { case name, vibe, words, time, join, invite, vote, match, result }
  @State private var step: Step = .vibe
  @State private var forward = true

  // Setup
  @State private var name = ""
  @State private var knownName = false
  @State private var mood: TogetherMood = .any
  @State private var maxRuntime: Int?
  @State private var providers: Set<Int> = []
  @State private var available: [StreamingProvider] = []
  @State private var joinCode = ""
  @FocusState private var codeFocused: Bool
  private var cleanCode: String {
    String(joinCode.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(6))
  }

  // In your own words
  @State private var prompt = ""
  @State private var reading: TogetherReading?
  @State private var interpreting = false
  @FocusState private var promptFocused: Bool
  @State private var dictation = SpeechDictation()
  @State private var promptBeforeDictation = ""
  private var trimmedPrompt: String { prompt.trimmingCharacters(in: .whitespacesAndNewlines) }
  @State private var busy = false
  @State private var picked = false
  @State private var showServices = false
  @State private var moodPosters: [TogetherMood: [URL]] = [:]
  @FocusState private var nameFocused: Bool
  @State private var errorText: String?

  // Room
  @State private var code = ""
  @State private var myId = ""
  @State private var participants: [TogetherParticipant] = []
  @State private var copied = false
  @State private var newestId: String?

  // Deck
  @State private var deck: [SearchResult] = []
  @State private var index = 0
  @State private var command: TogetherDecision?
  @State private var dealt = false
  @State private var wantedBy: [Int: [String]] = [:]
  @State private var hiddenCount = 0
  @State private var showHidden = false
  @State private var match: TogetherMatch?
  @State private var shownMatches: Set<Int> = []
  /// "2012 · 2h23 · Action", filled in as cards come up.
  @State private var facts: [Int: String] = [:]

  // Result
  @State private var matches: [TogetherMatch] = []
  @State private var loadingResult = false
  @State private var showOthers = false

  private static let popularProviders = [8, 119, 9, 337, 1899, 384, 350, 307, 531, 283, 619]
  private var region: String {
    UserPreferencesManager.shared.watchRegion ?? Locale.current.region?.identifier ?? "BR"
  }
  private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }

  var body: some View {
    ZStack {
      Color.appBackgroundAdaptive.ignoresSafeArea()
      PosterGlow(url: light)
        .opacity(light == nil ? 0 : 1)
        .animation(.easeInOut(duration: 0.6), value: light)

      Group {
        switch step {
        case .name: nameView
        case .vibe: vibeView
        case .words: wordsView
        case .time: timeView
        case .join: joinView
        case .invite: inviteView
        case .vote: voteView
        case .match: matchView
        case .result: resultView
        }
      }
      .transition(.dissolve)
    }
    .preferredColorScheme(.dark)
    .task { await prepare() }
    .task(id: step) { await pollGroup() }
    .onReceive(NotificationCenter.default.publisher(for: .languageChanged)) { _ in
      strings = L10n.current
    }
  }

  /// The room stays dark until there's a movie on screen; then the movie lights it.
  private var light: URL? {
    switch step {
    case .vote: return index < deck.count ? deck[index].imageURL : nil
    case .match: return match?.posterURL
    case .result: return loadingResult ? nil : matches.first?.posterURL
    default: return nil
    }
  }

  private func go(_ next: Step, forward: Bool = true) {
    errorText = nil
    self.forward = forward
    withAnimation(.scene) { step = next }
  }

  // MARK: - The page every step uses

  enum Leading { case close, back(Step) }

  /// Where the night is: vibe, time, room, votes. The result fills all four.
  private var stage: Int {
    switch step {
    case .name, .vibe, .words: return 0
    case .time: return 1
    case .join, .invite: return 2
    case .vote, .match: return 3
    case .result: return 4
    }
  }

  private func topBar<Trailing: View>(
    _ leading: Leading, @ViewBuilder trailing: () -> Trailing = { EmptyView() }
  ) -> some View {
    ZStack {
      HStack(spacing: 6) {
        ForEach(0..<4, id: \.self) { i in
          Capsule()
            .fill(Color.appForegroundAdaptive.opacity(i <= stage ? 1 : 0.18))
            .frame(width: 18, height: 3)
        }
      }
      .animation(.scene, value: stage)

      HStack {
        Button {
          switch leading {
          case .close: dismiss()
          case .back(let to): go(to, forward: false)
          }
        } label: {
          Image(systemName: { if case .close = leading { return "xmark" }; return "chevron.left" }())
            .font(.system(size: 18, weight: .medium))
            .foregroundColor(.appForegroundAdaptive)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        Spacer()
        trailing()
      }
    }
    .frame(height: 44)
    .padding(.horizontal, 12)
    .padding(.top, 4)
  }

  /// Top bar, a title in the same place, the content, and the actions at the bottom.
  private func page<Content: View, Trailing: View, Footer: View>(
    _ leading: Leading, title: String, subtitle: String? = nil, centered: Bool = false,
    @ViewBuilder trailing: () -> Trailing = { EmptyView() },
    @ViewBuilder content: () -> Content,
    @ViewBuilder footer: () -> Footer = { EmptyView() }
  ) -> some View {
    VStack(spacing: 0) {
      topBar(leading, trailing: trailing)
      ScrollView(showsIndicators: false) {
        VStack(alignment: centered ? .center : .leading, spacing: 0) {
          VStack(alignment: centered ? .center : .leading, spacing: 6) {
            Text(title)
              .pageTitleStyle()
              .fixedSize(horizontal: false, vertical: true)
              .contentTransition(.numericText())
            if let subtitle {
              Text(subtitle)
                .font(.app(.body))
                .foregroundColor(.appMutedForegroundAdaptive)
                .fixedSize(horizontal: false, vertical: true)
            }
          }
          .multilineTextAlignment(centered ? .center : .leading)
          .rise()

          content()
            .padding(.top, centered ? 28 : 24)
            .rise(0.06)
        }
        .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 32)
      }
      .scrollBounceBehavior(.basedOnSize)
    }
    .safeAreaInset(edge: .bottom, spacing: 0) {
      actions(footer)
    }
  }

  private func actions<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
    VStack(spacing: 4) { content() }
      .frame(maxWidth: .infinity)
      .padding(.horizontal, 24)
      .padding(.top, 28)
      .padding(.bottom, 8)
      .background(
        LinearGradient(
          stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.4)],
          startPoint: .top, endPoint: .bottom
        )
        // Over a poster's light the buttons sit in the glow, not on a black band.
        .opacity(light == nil ? 1 : 0)
        .ignoresSafeArea())
  }

  private func primaryButton(_ title: String, enabled: Bool = true, action: @escaping () -> Void)
    -> some View
  {
    Button(action: action) {
      ZStack {
        if busy {
          ProgressView().tint(.appBackgroundAdaptive)
        } else {
          Text(title)
            .font(.app(.body, .medium))
            .contentTransition(.numericText())
        }
      }
      .foregroundColor(.appBackgroundAdaptive)
      .frame(maxWidth: .infinity)
      .frame(height: 54)
      .background(
        RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.input)
          .fill(Color.appForegroundAdaptive))
      .opacity(enabled ? 1 : 0.35)
    }
    .buttonStyle(DetailPressStyle())
    .disabled(!enabled || busy)
  }

  private func secondaryButton(_ title: String, icon: String? = nil, action: @escaping () -> Void)
    -> some View
  {
    Button(action: action) {
      Label {
        Text(title)
      } icon: {
        if let icon { Image(systemName: icon) }
      }
      .font(.app(.body, .medium))
      .foregroundColor(.appForegroundAdaptive)
      .frame(maxWidth: .infinity)
      .frame(height: 50)
    }
    .buttonStyle(DetailPressStyle())
  }

  private func avatar(_ p: TogetherParticipant, size: CGFloat, me: Bool = false) -> some View {
    Text(p.initial)
      .font(.app(size: size * 0.38, weight: .medium))
      .foregroundColor(me ? .appBackgroundAdaptive : .appForegroundAdaptive)
      .frame(width: size, height: size)
      .background(Circle().fill(me ? Color.appForegroundAdaptive : Color(white: 0.2)))
  }

  private func sectionTitle(_ text: String) -> some View {
    Text(text)
      .font(.app(.body, .medium))
      .foregroundColor(.appForegroundAdaptive)
  }

  @ViewBuilder
  private var errorLine: some View {
    if let errorText {
      Text(errorText)
        .font(.app(.subheadline))
        .foregroundColor(.appDestructive)
        .padding(.top, 16)
    }
  }

  private func field(_ placeholder: String, text: Binding<String>, large: Bool = false) -> some View {
    TextField(placeholder, text: text)
      .font(large ? .app(size: 28, weight: .medium) : .app(.body))
      .tracking(large ? 2 : 0)
      .padding(.horizontal, 16)
      .frame(height: large ? 64 : 54)
      .background(
        RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.input)
          .fill(Color.appInputFilled))
  }

  // MARK: - Name

  private var nameView: some View {
    page(.close, title: strings.tgNameTitle) {
      field(strings.tgYourName, text: $name)
        .textInputAutocapitalization(.words)
        .focused($nameFocused)
        .submitLabel(.next)
        .onSubmit { if !trimmedName.isEmpty { go(.vibe) } }
        .onAppear { nameFocused = true }
    } footer: {
      primaryButton(strings.tgNext, enabled: !trimmedName.isEmpty) { go(.vibe) }
    }
  }

  // MARK: - Vibe

  private var vibeView: some View {
    page(
      knownName ? .close : .back(.name), title: strings.tgVibeTitle, subtitle: strings.tgVibeSub
    ) {
      VStack(spacing: 0) {
        ForEach(Array(TogetherMood.allCases.enumerated()), id: \.element) { i, m in
          if i > 0 { Hairline() }
          vibeRow(moodName(m), moodSub(m), selected: mood == m && picked) {
            Haptics.impact(.light)
            withAnimation(.snap) {
              mood = m
              reading = nil
              picked = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { go(.time) }
          } trailing: {
            // Overlapping, so each poster can be big enough to recognize.
            HStack(spacing: -26) {
              ForEach(Array((moodPosters[m] ?? []).enumerated()), id: \.element) { i, url in
                CachedAsyncImage(url: url) { image in
                  image.resizable().scaledToFill()
                } placeholder: {
                  Color.appInputFilled
                }
                .frame(width: 56, height: 84)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.thumbnail))
                .overlay(
                  RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.thumbnail)
                    .strokeBorder(Color.appBackgroundAdaptive, lineWidth: 1.5))
                .rotationEffect(.degrees(Double(i - 1) * 4))
                .zIndex(Double(i))
              }
            }
          }
        }
        Hairline()
        vibeRow(strings.tgWordsRow, strings.tgWordsRowSub, selected: false) {
          Haptics.impact(.light)
          go(.words)
        } trailing: {
          Image(systemName: "sparkles")
            .font(.system(size: 19, weight: .medium))
            .foregroundColor(.appForegroundAdaptive)
            .frame(width: 52, height: 52)
            .background(Circle().fill(Color.appInputFilled))
        }
      }
    } footer: {
      secondaryButton(strings.tgHaveCode) { go(.join) }
    }
    .onAppear { picked = false }
  }

  private func vibeRow<Trailing: View>(
    _ title: String, _ sub: String, selected: Bool, action: @escaping () -> Void,
    @ViewBuilder trailing: () -> Trailing
  ) -> some View {
    Button(action: action) {
      HStack(spacing: 16) {
        VStack(alignment: .leading, spacing: 2) {
          Text(title)
            .font(.app(size: 20, weight: .medium))
            .foregroundColor(.appForegroundAdaptive)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
          Text(sub)
            .font(.app(.subheadline))
            .foregroundColor(.appMutedForegroundAdaptive)
            .lineLimit(1)
        }
        Spacer(minLength: 8)
        trailing().frame(width: 124, alignment: .trailing)
      }
      .frame(height: 104)
      .contentShape(Rectangle())
    }
    .buttonStyle(DetailPressStyle())
    .opacity(picked && !selected ? 0.4 : 1)
  }

  // MARK: - In your own words

  private var wordsView: some View {
    page(.back(.vibe), title: strings.tgWordsRow, subtitle: strings.tgWordsSub) {
      VStack(alignment: .leading, spacing: 28) {
        wordsBox

        if let reading {
          VStack(alignment: .leading, spacing: 12) {
            Text(strings.tgWordsUnderstood)
              .font(.app(.subheadline, .medium))
              .foregroundColor(.appMutedForegroundAdaptive)
            FlowLayout(spacing: 8) {
              ForEach(reading.chips, id: \.self) { chip in
                understoodChip(
                  chip,
                  poster: reading.references.first { chip.localizedCaseInsensitiveContains($0.title) }?
                    .posterURL)
              }
              ForEach(reading.references.filter { $0.excluded == true }) { ref in
                understoodChip(String(format: strings.tgWordsWithout, ref.title), poster: nil)
              }
            }
            if reading.askedForSeries == true {
              Text(strings.tgWordsMoviesOnly)
                .font(.app(.subheadline))
                .foregroundColor(.appMutedForegroundAdaptive)
                .fixedSize(horizontal: false, vertical: true)
            }
          }
          .transition(.opacity.combined(with: .offset(y: 8)))
        }
        errorLine
      }
    } footer: {
      primaryButton(strings.tgNext, enabled: reading != nil && !interpreting) {
        promptFocused = false
        go(.time)
      }
    }
    .onAppear { if reading == nil { promptFocused = true } }
    .onChange(of: prompt) { _, _ in
      if reading != nil { withAnimation(.soft) { reading = nil } }
    }
  }

  /// A roomy box to write in, with a microphone to say it instead.
  private var wordsBox: some View {
    VStack(alignment: .leading, spacing: 12) {
      TextField(strings.tgWordsPlaceholder, text: $prompt, axis: .vertical)
        .font(.app(.body))
        .foregroundColor(.appForegroundAdaptive)
        .lineLimit(5...10)
        .frame(minHeight: 124, alignment: .topLeading)
        .focused($promptFocused)

      HStack(spacing: 10) {
        Button {
          Task { await toggleDictation() }
        } label: {
          Image(systemName: dictation.isListening ? "stop.fill" : "mic")
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(dictation.isListening ? .appBackgroundAdaptive : .appForegroundAdaptive)
            .frame(width: 34, height: 34)
            .background(
              Circle().fill(dictation.isListening ? Color.appForegroundAdaptive : Color.appInputFilled))
            .symbolEffect(.pulse, isActive: dictation.isListening)
        }
        .buttonStyle(DetailPressStyle())
        .disabled(interpreting)
        .accessibilityLabel(strings.tgWordsSpeak)

        if dictation.isListening {
          Text(strings.tgWordsListening)
            .font(.app(.subheadline))
            .foregroundColor(.appMutedForegroundAdaptive)
            .transition(.opacity)
        }

        Spacer()

        Button {
          dictation.stop()
          Task { await interpret() }
        } label: {
          ZStack {
            if interpreting {
              ProgressView().tint(.appBackgroundAdaptive).scaleEffect(0.8)
            } else {
              Image(systemName: "arrow.up").font(.system(size: 15, weight: .semibold))
            }
          }
          .foregroundColor(.appBackgroundAdaptive)
          .frame(width: 34, height: 34)
          .background(Circle().fill(Color.appForegroundAdaptive))
          .opacity(trimmedPrompt.count >= 3 || interpreting ? 1 : 0.3)
        }
        .buttonStyle(DetailPressStyle())
        .disabled(trimmedPrompt.count < 3 || interpreting)
      }
    }
    .padding(16)
    .background(
      RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.input)
        .strokeBorder(
          dictation.isListening ? Color.appForegroundAdaptive : Color.appBorderAdaptive, lineWidth: 1))
    .contentShape(Rectangle())
    .onTapGesture { promptFocused = true }
    .animation(.soft, value: dictation.isListening)
    .onChange(of: dictation.transcript) { _, heard in
      guard dictation.isListening || !heard.isEmpty else { return }
      let base = promptBeforeDictation.trimmingCharacters(in: .whitespacesAndNewlines)
      prompt = String((base.isEmpty ? heard : base + " " + heard).prefix(400))
    }
    .onDisappear { dictation.stop() }
  }

  private func toggleDictation() async {
    if dictation.isListening {
      dictation.stop()
      return
    }
    Haptics.impact(.light)
    promptFocused = false
    errorText = nil
    promptBeforeDictation = prompt
    await dictation.start(language: Language.current)
    switch dictation.state {
    case .denied: errorText = strings.tgWordsMicDenied
    case .unavailable: errorText = strings.tgWordsFailed
    default: break
    }
  }

  private func understoodChip(_ text: String, poster: URL?) -> some View {
    HStack(spacing: 8) {
      if let poster {
        CachedAsyncImage(url: poster) { image in
          image.resizable().scaledToFill()
        } placeholder: {
          Color.appBorderAdaptive
        }
        .frame(width: 20, height: 30)
        .clipShape(RoundedRectangle(cornerRadius: 3))
      }
      Text(text)
        .font(.app(.subheadline, .medium))
        .foregroundColor(.appForegroundAdaptive)
    }
    .padding(.leading, poster == nil ? 14 : 6)
    .padding(.trailing, 14)
    .frame(height: 40)
    .background(Capsule().fill(Color.appInputFilled))
  }

  /// The surface every choice sits on.
  private func tile(_ selected: Bool) -> some View {
    RoundedRectangle(cornerRadius: 22)
      .fill(Color.appInputFilled)
      .overlay(
        RoundedRectangle(cornerRadius: 22)
          .strokeBorder(Color.appForegroundAdaptive, lineWidth: selected ? 2 : 0))
  }

  // MARK: - Time

  private var timeView: some View {
    page(.back(reading == nil ? .vibe : .words), title: strings.tgTimeTitle) {
      VStack(alignment: .leading, spacing: 12) {
        timeRow(110, strings.tgTimeShort, "1h50")
        timeRow(140, strings.tgTimeNormal, "2h20")
        timeRow(nil, strings.tgTimeLong, "∞")

        Button { showServices = true } label: {
          HStack(spacing: 10) {
            HStack(spacing: -6) {
              ForEach(available.filter { providers.contains($0.providerId) }.prefix(4)) { p in
                CachedAsyncImage(url: p.logoURL) { image in
                  image.resizable().scaledToFill()
                } placeholder: {
                  Color.appInputFilled
                }
                .frame(width: 26, height: 26)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.badge))
                .overlay(
                  RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.badge)
                    .stroke(Color.appBackgroundAdaptive, lineWidth: 2))
              }
            }
            Text(servicesLine)
              .font(.app(.subheadline))
              .foregroundColor(.appMutedForegroundAdaptive)
              .lineLimit(1)
            Spacer(minLength: 8)
            Text(strings.tgChange)
              .font(.app(.subheadline, .medium))
              .underline()
              .foregroundColor(.appForegroundAdaptive)
          }
          .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .padding(.top, 8)

        errorLine
      }
    }
    .sheet(isPresented: $showServices) { servicesSheet }
  }

  private func timeRow(_ minutes: Int?, _ title: String, _ big: String) -> some View {
    let selected = busy && maxRuntime == minutes
    return Button {
      Haptics.impact(.light)
      withAnimation(.snap) { maxRuntime = minutes }
      Task { await createRoom() }
    } label: {
      HStack {
        Text(title)
          .font(.app(.body, .medium))
          .foregroundColor(.appForegroundAdaptive)
        Spacer()
        if selected {
          ProgressView().tint(.appForegroundAdaptive)
        } else {
          Text(big)
            .font(.app(size: 24, weight: .medium))
            .foregroundColor(.appForegroundAdaptive)
        }
      }
      .padding(.horizontal, 18)
      .frame(height: 76)
      .background(tile(selected))
      .contentShape(RoundedRectangle(cornerRadius: 22))
    }
    .buttonStyle(DetailPressStyle())
    .disabled(busy)
    .opacity(busy && !selected ? 0.4 : 1)
  }

  private var servicesLine: String {
    let names = available.filter { providers.contains($0.providerId) }.map(\.providerName)
    if names.isEmpty { return strings.tgAllServices }
    if names.count > 2 { return String(format: strings.tgServicesCount, names.count) }
    return String(format: strings.tgServicesLine, ListFormatter.localizedString(byJoining: names))
  }

  private var servicesSheet: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(strings.tgWhereYouWatch).screenTitleStyle().padding(.top, 28)
      ScrollView(showsIndicators: false) {
        FlowLayout(spacing: 10) {
          ForEach(shownProviders) { p in providerChip(p) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 20)
      }
      primaryButton(strings.tgDone) { showServices = false }
        .padding(.bottom, 8)
    }
    .padding(.horizontal, 24)
    .presentationDetents([.medium, .large])
    .presentationBackground(Color.appSheetBackgroundAdaptive)
    .preferredColorScheme(.dark)
  }

  private var shownProviders: [StreamingProvider] {
    let chosen = available.filter { providers.contains($0.providerId) }
    let popular = Self.popularProviders.compactMap { id in
      available.first { $0.providerId == id && !providers.contains(id) }
    }
    return Array((chosen + popular).prefix(12))
  }

  private func providerChip(_ provider: StreamingProvider) -> some View {
    let selected = providers.contains(provider.providerId)
    return Button {
      withAnimation(.snap) {
        if selected { providers.remove(provider.providerId) } else {
          providers.insert(provider.providerId)
        }
      }
    } label: {
      HStack(spacing: 8) {
        CachedAsyncImage(url: provider.logoURL) { image in
          image.resizable().scaledToFill()
        } placeholder: {
          Color.appInputFilled
        }
        .frame(width: 24, height: 24)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.badge))
        Text(provider.providerName).lineLimit(1)
      }
      .chipStyle(selected: selected, height: 44)
    }
    .buttonStyle(.plain)
  }

  private func moodName(_ m: TogetherMood) -> String {
    switch m {
    case .any: return strings.tgMoodAny
    case .comfort: return strings.tgMoodComfort
    case .fun: return strings.tgMoodFun
    case .suspense: return strings.tgMoodSuspense
    }
  }

  private func moodSub(_ m: TogetherMood) -> String {
    switch m {
    case .any: return strings.tgMoodAnySub
    case .comfort: return strings.tgMoodComfortSub
    case .fun: return strings.tgMoodFunSub
    case .suspense: return strings.tgMoodSuspenseSub
    }
  }

  // MARK: - Join with a code

  private var joinView: some View {
    page(.back(.vibe), title: strings.tgJoinTitle, subtitle: strings.tgJoinSub) {
      VStack(alignment: .leading, spacing: 16) {
        if !knownName {
          field(strings.tgYourName, text: $name)
            .textInputAutocapitalization(.words)
        }
        ZStack {
          TextField(
            "",
            text: Binding(
              get: { cleanCode },
              set: { joinCode = String($0.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(6)) })
          )
          .textInputAutocapitalization(.characters)
          .autocorrectionDisabled()
          .keyboardType(.asciiCapable)
          .textContentType(.oneTimeCode)
          .submitLabel(.join)
          .onSubmit { if canJoin { Task { await joinRoom() } } }
          .focused($codeFocused)
          .opacity(0.02)
          .frame(width: 1, height: 1)

          codeBoxes(Array(cleanCode), cursor: codeFocused ? cleanCode.count : nil)
            .contentShape(Rectangle())
            .onTapGesture { codeFocused = true }
        }
        errorLine
      }
    } footer: {
      primaryButton(strings.tgJoin, enabled: canJoin) {
        Task { await joinRoom() }
      }
    }
    .onAppear { codeFocused = knownName }
    .onChange(of: cleanCode) { _, new in
      errorText = nil
      if new.count == 6 && canJoin { Task { await joinRoom() } }
    }
  }

  private var canJoin: Bool { cleanCode.count == 6 && !trimmedName.isEmpty && !busy }

  /// Six boxes, one letter each: the same code on the join screen and in the room.
  private func codeBoxes(_ chars: [Character], cursor: Int?) -> some View {
    HStack(spacing: 8) {
      ForEach(0..<6, id: \.self) { i in
        Text(i < chars.count ? String(chars[i]) : "")
          .font(.app(size: 26, weight: .medium))
          .foregroundColor(.appForegroundAdaptive)
          .frame(maxWidth: .infinity)
          .frame(height: 64)
          .background(
            RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.input)
              .fill(Color.appInputFilled))
          .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.input)
              .strokeBorder(Color.appForegroundAdaptive, lineWidth: cursor == i ? 1.5 : 0))
          .animation(.snap, value: cursor)
      }
    }
  }

  // MARK: - The room

  private var inviteView: some View {
    let ready = participants.count >= 2
    return page(
      .close,
      title: participants.count < 2
        ? strings.tgInviteTitle : String(format: strings.tgInRoom, participants.count),
      subtitle: strings.tgInviteSubtitle
    ) {
      VStack(alignment: .leading, spacing: 32) {
        Button {
          UIPasteboard.general.string = code
          Haptics.selection()
          withAnimation(.snap) { copied = true }
          DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation(.snap) { copied = false }
          }
        } label: {
          VStack(alignment: .leading, spacing: 10) {
            codeBoxes(Array(code), cursor: nil)
            Text(copied ? strings.tgCodeCopied : strings.tgTapToCopy)
              .font(.app(.footnote))
              .foregroundColor(.appMutedForegroundAdaptive)
              .contentTransition(.opacity)
          }
        }
        .buttonStyle(DetailPressStyle())

        VStack(alignment: .leading, spacing: 0) {
          sectionTitle(strings.tgWhoArrived).padding(.bottom, 6)
          ForEach(orderedParticipants) { p in
            personRow(p)
              .transition(.offset(y: 12).combined(with: .opacity))
          }
          HStack(spacing: 14) {
            Circle()
              .strokeBorder(
                Color.appMutedForegroundAdaptive.opacity(0.6),
                style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
              .frame(width: 40, height: 40)
            Text(strings.tgWaitingMore)
              .font(.app(.body))
              .foregroundColor(.appMutedForegroundAdaptive)
          }
          .frame(height: 60)
        }
        .animation(.pop, value: participants)
      }
    } footer: {
      if ready {
        primaryButton(String(format: strings.tgStartWith, participants.count)) {
          Task { await startVoting() }
        }
        .transition(.opacity)
      }
      if let url = TogetherService.shared.inviteURL(code: code) {
        ShareLink(item: url, message: Text(String(format: strings.tgShareText, url.absoluteString))) {
          Label(strings.tgSendInvite, systemImage: "square.and.arrow.up")
            .font(.app(.body, .medium))
            .foregroundColor(ready ? .appForegroundAdaptive : .appBackgroundAdaptive)
            .frame(maxWidth: .infinity)
            .frame(height: ready ? 50 : 54)
            .background(
              RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.input)
                .fill(ready ? Color.clear : Color.appForegroundAdaptive))
        }
        .buttonStyle(DetailPressStyle())
      }
    }
    .animation(.scene, value: ready)
  }

  private func personRow(_ p: TogetherParticipant) -> some View {
    let me = p.id == myId
    let status =
      me
      ? strings.tgYou.lowercased()
      : p.id == newestId ? strings.tgJustArrived : p.userId != nil ? strings.tgViaApp : strings.tgViaWeb
    return HStack(spacing: 14) {
      avatar(p, size: 40, me: me)
      Text(p.displayName)
        .font(.app(.body, .medium))
        .foregroundColor(.appForegroundAdaptive)
        .lineLimit(1)
      Text(status)
        .font(.app(.subheadline))
        .foregroundColor(.appMutedForegroundAdaptive)
        .lineLimit(1)
      Spacer(minLength: 0)
    }
    .frame(height: 60)
  }

  private var orderedParticipants: [TogetherParticipant] {
    participants.sorted { a, _ in a.id == myId }
  }

  // MARK: - Votes

  private var voteView: some View {
    VStack(spacing: 0) {
      topBar(.close) {
        if index < deck.count && deck.count > 1 {
          Text("\(index + 1)/\(deck.count)")
            .font(.app(.subheadline, .medium))
            .monospacedDigit()
            .foregroundColor(.appMutedForegroundAdaptive)
            .contentTransition(.numericText())
            .padding(.trailing, 12)
        }
      }

      if index < deck.count {
        ZStack {
          ForEach(Array(deck.enumerated().reversed()), id: \.element.id) { i, movie in
            if i >= index && i <= index + 2 {
              TogetherCard(movie: movie, depth: i - index, strings: strings, command: $command) {
                decision in
                vote(decision)
              }
              .offset(y: dealt ? 0 : 700)
              .opacity(dealt ? 1 : 0)
              .animation(.scene.delay(Double(i - index) * 0.06), value: dealt)
              .transition(.identity)
            }
          }
        }
        .aspectRatio(2 / 3, contentMode: .fit)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 40)
        .padding(.top, 22)
        .overlay(alignment: .top) {
          if showHidden {
            Text(String(format: strings.tgHiddenSeen, hiddenCount))
              .font(.app(.footnote, .medium))
              .foregroundColor(.white)
              .padding(.horizontal, 14)
              .padding(.vertical, 8)
              .background(.ultraThinMaterial, in: Capsule())
              .padding(.top, 36)
              .transition(.opacity)
          }
        }
        .animation(.scene, value: showHidden)

        cardInfo(deck[index])
      } else if busy {
        ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        VStack(alignment: .leading, spacing: 6) {
          Text(strings.tgAllVoted).pageTitleStyle()
          Text(strings.tgAllVotedSub)
            .font(.app(.body))
            .foregroundColor(.appMutedForegroundAdaptive)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .rise()
      }
    }
    .task(id: index) { await loadFacts(deck.dropFirst(index).prefix(2).map(\.id)) }
    .safeAreaInset(edge: .bottom, spacing: 0) {
      actions {
        if index < deck.count {
          HStack(spacing: 22) {
            voteButton("xmark", size: 60, filled: false, label: strings.tgNo) { command = .pass }
            voteButton("questionmark", size: 48, filled: false, label: strings.tgMaybe) {
              command = .maybe
            }
            voteButton("heart.fill", size: 60, filled: true, label: strings.tgYes) {
              command = .like
            }
          }
          .frame(height: 70)
        } else if !busy {
          primaryButton(strings.tgSeeResult) { showResult() }
        }
      }
    }
  }

  private func voteButton(
    _ icon: String, size: CGFloat, filled: Bool, label: String, action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Image(systemName: icon)
        .font(.system(size: size * 0.36, weight: .semibold))
        .foregroundColor(filled ? .appBackgroundAdaptive : .appForegroundAdaptive)
        .frame(width: size, height: size)
        .background(Circle().fill(filled ? Color.appForegroundAdaptive : Color.black.opacity(0.35)))
        .overlay(Circle().strokeBorder(filled ? Color.clear : Color.white.opacity(0.2), lineWidth: 1))
    }
    .buttonStyle(DetailPressStyle())
    .accessibilityLabel(label.capitalized)
  }

  /// Name and year, runtime and genre, then why it's here as a gray badge. A fixed
  /// height, so the buttons never move between a short and a long title.
  private func cardInfo(_ movie: SearchResult) -> some View {
    VStack(spacing: 6) {
      titleWithYear(movie.displayTitle, date: movie.releaseDate)
      if let line = facts[movie.id], !line.isEmpty {
        Text(line)
          .font(.app(.subheadline))
          .foregroundColor(.appMutedForegroundAdaptive)
          .transition(.opacity)
      }
      Label(reason(for: movie), systemImage: wantedBy[movie.id]?.isEmpty == false ? "heart.fill" : "star.fill")
        .font(.app(.subheadline, .medium))
        .foregroundColor(.appForegroundAdaptive)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Capsule().fill(Color.appInputFilled))
        .padding(.top, 10)
    }
    .padding(.horizontal, 32)
    .frame(maxWidth: .infinity)
    // Centered between the card and the buttons, so a one-line title doesn't leave
    // a hole above the buttons; the buttons still never move.
    .frame(height: 150, alignment: .center)
    .padding(.top, 8)
    .id(movie.id)
    .transition(.opacity)
    .animation(.soft, value: facts[movie.id])
  }

  /// The name with its year after it in parentheses, in the same type: "Clube da Luta (1999)".
  private func titleWithYear(_ title: String, date: String?) -> some View {
    let year = date.map { String($0.prefix(4)) } ?? ""
    return Text(year.isEmpty ? title : "\(title)\u{00A0}(\(year))")
      .font(.app(size: 24, weight: .medium))
      .foregroundColor(.appForegroundAdaptive)
      .multilineTextAlignment(.center)
      .lineLimit(2)
  }

  private func reason(for movie: SearchResult) -> String {
    if let ids = wantedBy[movie.id], !ids.isEmpty {
      if ids.contains(myId) { return strings.tgWhyYours }
      let names = participants.filter { ids.contains($0.id) }.map(\.displayName)
      if let list = ListFormatter.localizedString(byJoining: names) as String?, !names.isEmpty {
        return String(format: strings.tgWhyOthers, list)
      }
    }
    let rating = (movie.voteAverage ?? 0).formatted(.number.precision(.fractionLength(1)))
    return String(format: strings.tgWhyRating, rating)
  }

  private func vote(_ decision: TogetherDecision) {
    guard index < deck.count else { return }
    let movie = deck[index]
    withAnimation(.spring(response: 0.5, dampingFraction: 0.78)) { index += 1 }
    let room = code
    Task {
      let result = try? await TogetherService.shared.vote(
        code: room, movie: movie, decision: decision)
      guard decision != .pass, let result, result.interestCount >= 2,
        !shownMatches.contains(result.tmdbId)
      else { return }
      shownMatches.insert(result.tmdbId)
      // Show the card the user just liked, in their own language.
      match = TogetherMatch(
        tmdbId: result.tmdbId, mediaType: result.mediaType, title: movie.displayTitle,
        posterPath: movie.posterPath ?? result.posterPath, voteAverage: result.voteAverage,
        releaseDate: movie.releaseDate ?? result.releaseDate, overview: result.overview,
        likeCount: result.likeCount, maybeCount: result.maybeCount,
        interestCount: result.interestCount, matchPercent: result.matchPercent,
        participantIds: result.participantIds)
      Haptics.notification(.success)
      go(.match)
    }
  }

  private func agreed(_ m: TogetherMatch) -> String {
    if participants.count == 2 && m.interestCount >= 2 { return strings.tgBothIn }
    return m.interestCount >= participants.count
      ? strings.tgEveryone
      : String(format: strings.tgPeopleIn, m.interestCount, participants.count)
  }

  // MARK: - Match

  /// Same page as the result: the card you just voted, now the group's.
  @ViewBuilder
  private var matchView: some View {
    if let m = match {
      page(.back(.vote), title: strings.tgMatch, subtitle: agreed(m), centered: true) {
        hero(m, width: 236)
          .modifier(Arrive())
          .overlay { SparkBurst(trigger: 1, count: 60).allowsHitTesting(false) }
      } footer: {
        primaryButton(strings.tgSeeResult) { showResult() }
        secondaryButton(strings.tgKeepVoting) { go(.vote, forward: false) }
      }
      .task { await loadFacts([m.tmdbId]) }
    }
  }

  /// The poster with who said yes sitting on its bottom edge, then name and year.
  private func hero(_ m: TogetherMatch, width: CGFloat) -> some View {
    VStack(spacing: 0) {
      CachedAsyncImage(url: m.posterURL) { image in
        image.resizable().scaledToFill()
      } placeholder: {
        Color.appInputFilled
      }
      .frame(width: width, height: width * 1.5)
      .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.poster))
      .overlay(
        RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.poster)
          .strokeBorder(.white.opacity(0.12), lineWidth: 1)
      )
      .overlay(alignment: .bottom) { supporters(m).offset(y: 18) }

      VStack(spacing: 4) {
        titleWithYear(m.title, date: m.releaseDate)
        if let line = facts[m.tmdbId], !line.isEmpty {
          Text(line)
            .font(.app(.subheadline))
            .foregroundColor(.appMutedForegroundAdaptive)
        }
      }
      .padding(.top, 30)
    }
    .frame(maxWidth: .infinity)
  }

  /// Up to four faces; past that, three and a "+N". You always come first.
  private func supporters(_ m: TogetherMatch) -> some View {
    let ids = Set(m.participantIds ?? [])
    var list = participants.filter { ids.contains($0.id) }
    if list.isEmpty { list = Array(participants.prefix(m.interestCount)) }
    list.sort { a, _ in a.id == myId }
    let shown = list.count > 4 ? Array(list.prefix(3)) : list
    let size: CGFloat = 36
    return HStack(spacing: -8) {
      ForEach(shown) { p in
        avatar(p, size: size, me: p.id == myId)
          .overlay(Circle().stroke(Color.appBackgroundAdaptive, lineWidth: 2))
      }
      if list.count > 4 {
        Text("+\(list.count - 3)")
          .font(.app(size: 13, weight: .medium))
          .foregroundColor(.appForegroundAdaptive)
          .frame(width: size, height: size)
          .background(Circle().fill(Color(white: 0.23)))
          .overlay(Circle().stroke(Color.appBackgroundAdaptive, lineWidth: 2))
      }
    }
  }

  // MARK: - Result

  private var resultView: some View {
    let top = matches.first
    return page(
      .close,
      title: loadingResult || top != nil ? strings.tgItsThis : strings.tgNothingYet,
      subtitle: loadingResult ? nil : top.map(agreed) ?? strings.tgNothingYetSub,
      centered: true
    ) {
      if loadingResult {
        ProgressView().frame(maxWidth: .infinity).padding(.top, 80)
      } else if let top {
        VStack(spacing: 20) {
          hero(top, width: matches.count > 1 ? 196 : 236)
            .id(top.id)
            .modifier(Arrive())
          if matches.count > 1 { othersButton }
        }
      }
    } footer: {
      if let top, !loadingResult {
        primaryButton(strings.tgWatchIt) { watch(top) }
      }
      secondaryButton(strings.tgVoteMore) { Task { await voteMore() } }
    }
    .sheet(isPresented: $showOthers) { othersSheet }
    .task(id: matches.first?.id) { await loadFacts(matches.prefix(1).map(\.tmdbId)) }
  }

  /// The other matches stay out of the way until someone asks for them.
  private var othersButton: some View {
    Button {
      Haptics.selection()
      showOthers = true
    } label: {
      HStack(spacing: 10) {
        ZStack(alignment: .leading) {
          ForEach(Array(matches.dropFirst().prefix(3).enumerated()), id: \.element.id) { i, m in
            CachedAsyncImage(url: m.posterURL) { image in
              image.resizable().scaledToFill()
            } placeholder: {
              Color.appBorderAdaptive
            }
            .frame(width: 20, height: 30)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.appInputFilled, lineWidth: 1.5))
            .offset(x: CGFloat(i) * 12)
            .zIndex(Double(-i))
          }
        }
        .frame(width: 20 + CGFloat(min(matches.count - 1, 3) - 1) * 12, alignment: .leading)
        Text(String(format: strings.tgMoreWorked, matches.count - 1))
          .font(.app(.subheadline, .medium))
        Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold))
      }
      .foregroundColor(.appForegroundAdaptive)
      .padding(.leading, 10)
      .padding(.trailing, 14)
      .frame(height: 44)
      .background(Capsule().fill(Color.appInputFilled))
    }
    .buttonStyle(DetailPressStyle())
  }

  private var othersSheet: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(strings.tgAlsoWorks).screenTitleStyle().padding(.top, 28)
      Text(strings.tgPickInstead)
        .font(.app(.body))
        .foregroundColor(.appMutedForegroundAdaptive)
        .padding(.top, 4)
      ScrollView(showsIndicators: false) {
        VStack(spacing: 0) {
          ForEach(Array(matches.dropFirst().enumerated()), id: \.element.id) { i, m in
            if i > 0 { Hairline() }
            Button {
              Haptics.selection()
              showOthers = false
              withAnimation(.scene) {
                matches.removeAll { $0.id == m.id }
                matches.insert(m, at: 0)
              }
            } label: {
              matchRow(m)
            }
            .buttonStyle(DetailPressStyle())
          }
        }
        .padding(.top, 16)
      }
    }
    .padding(.horizontal, 24)
    .presentationDetents([.medium, .large])
    .presentationDragIndicator(.visible)
    .presentationBackground(Color.appSheetBackgroundAdaptive)
    .preferredColorScheme(.dark)
  }

  private func matchRow(_ m: TogetherMatch) -> some View {
    HStack(spacing: 14) {
      CachedAsyncImage(url: m.posterURL) { image in
        image.resizable().scaledToFill()
      } placeholder: {
        Color.appInputFilled
      }
      .frame(width: 44, height: 66)
      .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.thumbnail))
      VStack(alignment: .leading, spacing: 4) {
        Text(m.title)
          .font(.app(.body, .medium))
          .foregroundColor(.appForegroundAdaptive)
          .lineLimit(2)
        Text(
          [m.releaseDate.map { String($0.prefix(4)) }, agreed(m)].compactMap { $0 }
            .joined(separator: " · ")
        )
        .font(.app(.subheadline))
        .foregroundColor(.appMutedForegroundAdaptive)
      }
      Spacer(minLength: 0)
    }
    .padding(.vertical, 12)
    .contentShape(Rectangle())
  }

  // MARK: - Actions

  private func prepare() async {
    if let user = try? await AuthService.shared.getCurrentUser() {
      name = user.displayName?.isEmpty == false ? user.displayName! : user.username
    } else if !OnboardingService.shared.userName.isEmpty {
      name = OnboardingService.shared.userName
    }
    knownName = !trimmedName.isEmpty
    if !knownName { step = .name }
    providers = Set(UserPreferencesManager.shared.watchProvidersIds)
    async let services = TMDBService.shared.getStreamingProviders(
      watchRegion: region, language: Language.current.rawValue)
    await loadMoodPosters()
    available = (try? await services) ?? []
  }

  /// Real posters on each vibe, from what the group can stream.
  private func loadMoodPosters() async {
    let language = Language.current.rawValue
    let ids = providers.map(String.init).joined(separator: "|")
    let region = self.region
    var pools: [TogetherMood: [URL]] = [:]
    await withTaskGroup(of: (TogetherMood, [URL]).self) { group in
      for m in TogetherMood.allCases {
        group.addTask {
          let page = try? await TMDBService.shared.discoverMovies(
            language: language, watchRegion: region, withWatchProviders: ids.isEmpty ? nil : ids,
            withGenres: m.genres, voteCountGte: 2000)
          let urls = (page?.results ?? []).compactMap { item in
            item.posterPath.flatMap { URL(string: "https://image.tmdb.org/t/p/w342\($0)") }
          }
          return (m, urls)
        }
      }
      for await (m, urls) in group { pools[m] = urls }
    }
    // Most specific vibes pick first, so no poster shows up twice.
    var used = Set<URL>()
    var picks: [TogetherMood: [URL]] = [:]
    for m in [TogetherMood.suspense, .fun, .comfort, .any] {
      let fresh = (pools[m] ?? []).filter { !used.contains($0) }.prefix(3)
      used.formUnion(fresh)
      picks[m] = Array(fresh)
    }
    withAnimation(.soft) { moodPosters = picks }
  }

  private func createRoom() async {
    busy = true
    defer { busy = false }
    do {
      let session = try await TogetherService.shared.createRoom(
        displayName: trimmedName, providerIds: Array(providers), region: region,
        maxRuntime: maxRuntime, mood: mood,
        reading: reading.map { (prompt: trimmedPrompt, picks: $0.picks.map(\.tmdbId)) })
      enter(session)
    } catch {
      errorText = strings.tgFailed
    }
  }

  private func interpret() async {
    promptFocused = false
    errorText = nil
    interpreting = true
    defer { interpreting = false }
    do {
      let result = try await TogetherService.shared.interpret(trimmedPrompt)
      if result.picks.isEmpty {
        errorText = strings.tgWordsFailed
      } else {
        Haptics.impact(.light)
        withAnimation(.soft) { reading = result }
      }
    } catch {
      errorText = strings.tgWordsFailed
    }
  }

  /// "2h23 · Action" (the year sits with the title) for the cards and posters that are about to show.
  private func loadFacts(_ ids: [Int]) async {
    let language = Language.current.rawValue
    for id in ids where facts[id] == nil {
      guard let d = try? await TMDBService.shared.getMovieDetails(id: id, language: language)
      else { continue }
      var parts: [String] = []
      if let r = d.runtime, r > 0 {
        parts.append(r >= 60 ? "\(r / 60)h\(String(format: "%02d", r % 60))" : "\(r) min")
      }
      if let genre = d.genres?.first?.name { parts.append(genre) }
      facts[id] = parts.joined(separator: " · ")
    }
  }

  private func joinRoom() async {
    busy = true
    defer { busy = false }
    do {
      let session = try await TogetherService.shared.joinRoom(
        code: cleanCode, displayName: trimmedName)
      enter(session)
    } catch TogetherError.notFound {
      errorText = strings.tgRoomNotFound
    } catch TogetherError.full {
      errorText = strings.tgRoomFull
    } catch {
      errorText = strings.tgFailed
    }
  }

  private func enter(_ session: TogetherSession) {
    code = session.room.code
    myId = session.participant.id
    participants = [session.participant]
    go(.invite)
  }

  /// Keeps the list of people fresh while the group gathers.
  private func pollGroup() async {
    while step == .invite, !Task.isCancelled {
      if let state = try? await TogetherService.shared.room(code: code),
        state.participants != participants
      {
        let joined = state.participants.count > participants.count && !participants.isEmpty
        let arrived = state.participants.last { p in !participants.contains(p) }?.id
        withAnimation(.spring(response: 0.55, dampingFraction: 0.62)) {
          participants = state.participants
        }
        if joined {
          newestId = arrived
          Haptics.notification(.success)
        }
      }
      try? await Task.sleep(for: .seconds(2))
    }
  }

  private func startVoting() async {
    busy = true
    go(.vote)
    await buildDeck()
    busy = false
  }

  private func buildDeck() async {
    dealt = false
    guard let state = try? await TogetherService.shared.room(code: code) else { return }
    participants = state.participants
    let room = state.room
    let language = Language.current.rawValue
    let seen = Set(state.taste?.seen ?? [])
    let swiped = Set(state.swipedIds.filter { $0.mediaType == "MOVIE" }.map(\.tmdbId))
    // With the group's own words, a wanted movie leads only if it fits what they asked for.
    let picks = Set(room.pickIds ?? [])
    let wanted = (state.taste?.wanted ?? []).filter {
      !swiped.contains($0.tmdbId) && (picks.isEmpty || picks.contains($0.tmdbId))
    }
    wantedBy = Dictionary(uniqueKeysWithValues: wanted.map { ($0.tmdbId, $0.participantIds) })

    // Movies someone in the room wants to see lead the deck.
    var first: [SearchResult] = []
    await withTaskGroup(of: SearchResult?.self) { group in
      for want in wanted.prefix(8) {
        group.addTask {
          guard
            let d = try? await TMDBService.shared.getMovieDetails(id: want.tmdbId, language: language)
          else { return nil }
          if let max = room.maxRuntime, let runtime = d.runtime, runtime > max { return nil }
          return SearchResult(
            id: d.id, mediaType: "movie", title: d.title, name: d.name, posterPath: d.posterPath,
            backdropPath: d.backdropPath, profilePath: nil, releaseDate: d.releaseDate,
            firstAirDate: nil, overview: d.overview, voteAverage: d.voteAverage,
            knownForDepartment: nil, genreIds: nil)
        }
      }
      for await item in group { if let item { first.append(item) } }
    }
    first.sort { (wantedBy[$0.id]?.count ?? 0) > (wantedBy[$1.id]?.count ?? 0) }

    let providerIds = (room.watchProviderIds ?? []).map(String.init).joined(separator: "|")
    var discovered: [SearchResult] = []
    if let picks = room.pickIds, !picks.isEmpty {
      // The group described it in their own words: Claude's list is the deck.
      discovered = await movies(Array(picks.prefix(30)), maxRuntime: room.maxRuntime)
    }
    let fromWords = !discovered.isEmpty
    for page in 1...2 where !fromWords {
      let result = try? await TMDBService.shared.discoverMovies(
        language: language, page: page, watchRegion: room.watchRegion,
        withWatchProviders: providerIds.isEmpty ? nil : providerIds,
        withGenres: room.mood.genres, voteCountGte: 150, runtimeLte: room.maxRuntime)
      discovered += result?.results ?? []
    }
    hiddenCount = discovered.filter { seen.contains($0.id) }.count

    var ids = Set<Int>()
    deck = (first + discovered).filter {
      $0.posterPath != nil && !seen.contains($0.id) && !swiped.contains($0.id)
        && ids.insert($0.id).inserted
    }
    deck = Array(deck.prefix(30))
    index = 0
    // Deal the top cards in, then mention what was left out.
    try? await Task.sleep(for: .milliseconds(60))
    dealt = true
    Haptics.impact(.soft)
    if hiddenCount > 0 {
      try? await Task.sleep(for: .milliseconds(700))
      showHidden = true
      Task {
        try? await Task.sleep(for: .seconds(3.5))
        showHidden = false
      }
    }
  }

  /// Movies by id, in the order given.
  private func movies(_ ids: [Int], maxRuntime: Int?) async -> [SearchResult] {
    let language = Language.current.rawValue
    var found: [Int: SearchResult] = [:]
    await withTaskGroup(of: SearchResult?.self) { group in
      for id in ids {
        group.addTask {
          guard let d = try? await TMDBService.shared.getMovieDetails(id: id, language: language)
          else { return nil }
          if let maxRuntime, let runtime = d.runtime, runtime > maxRuntime { return nil }
          return SearchResult(
            id: d.id, mediaType: "movie", title: d.title, name: d.name, posterPath: d.posterPath,
            backdropPath: d.backdropPath, profilePath: nil, releaseDate: d.releaseDate,
            firstAirDate: nil, overview: d.overview, voteAverage: d.voteAverage,
            knownForDepartment: nil, genreIds: nil)
        }
      }
      for await item in group { if let item { found[item.id] = item } }
    }
    return ids.compactMap { found[$0] }
  }

  private func showResult() {
    go(.result)
    Task {
      loadingResult = true
      if let state = try? await TogetherService.shared.room(code: code) {
        participants = state.participants
      }
      let found = (try? await TogetherService.shared.matches(code: code)) ?? []
      matches = await localized(Array(found.prefix(6)))
      withAnimation(.soft) { loadingResult = false }
    }
  }

  /// Titles and posters in the viewer's language: the room keeps whatever
  /// language the first voter had.
  private func localized(_ found: [TogetherMatch]) async -> [TogetherMatch] {
    let language = Language.current.rawValue
    var details: [Int: MovieDetails] = [:]
    await withTaskGroup(of: (Int, MovieDetails?).self) { group in
      for m in found {
        group.addTask {
          (m.tmdbId, try? await TMDBService.shared.getMovieDetails(id: m.tmdbId, language: language))
        }
      }
      for await (id, d) in group { details[id] = d }
    }
    return found.map { m in
      guard let d = details[m.tmdbId] else { return m }
      return TogetherMatch(
        tmdbId: m.tmdbId, mediaType: m.mediaType, title: d.title ?? m.title,
        posterPath: d.posterPath ?? m.posterPath, voteAverage: m.voteAverage,
        releaseDate: d.releaseDate ?? m.releaseDate, overview: m.overview,
        likeCount: m.likeCount, maybeCount: m.maybeCount, interestCount: m.interestCount,
        matchPercent: m.matchPercent, participantIds: m.participantIds)
    }
  }

  private func voteMore() async {
    go(.vote, forward: false)
    if index >= deck.count {
      busy = true
      await buildDeck()
      busy = false
    }
  }

  private func watch(_ top: TogetherMatch) {
    let title = top.title
    if AuthService.shared.isAuthenticated {
      Task {
        _ = try? await UserItemService.shared.upsertUserItem(
          tmdbId: top.tmdbId, mediaType: "MOVIE", status: .watchlist)
      }
    } else {
      OnboardingService.shared.addLocalTitle(
        tmdbId: top.tmdbId, mediaType: "movie", title: title, posterPath: top.posterPath,
        status: "WATCHLIST")
    }
    dismiss()
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
      ToastCenter.shared.show(String(format: L10n.current.tgEnjoy, title))
    }
  }
}

// MARK: - Card

private struct TogetherCard: View {
  let movie: SearchResult
  /// 0 is the card on top; the ones behind wait smaller and lower.
  let depth: Int
  let strings: Strings
  @Binding var command: TogetherDecision?
  let onVote: (TogetherDecision) -> Void

  @State private var drag: CGSize = .zero
  @State private var size: CGSize = .zero
  @State private var armed: TogetherDecision?

  private var isTop: Bool { depth == 0 }

  var body: some View {
    GeometryReader { geo in
      ZStack(alignment: .bottomLeading) {
        CachedAsyncImage(url: movie.hdPosterURL ?? movie.imageURL) { image in
          image.resizable().scaledToFill()
        } placeholder: {
          Color.appInputFilled
        }
        .frame(width: geo.size.width, height: geo.size.height)
        .clipped()

        stamp(strings.tgYes, progress: drag.width / 110, angle: -12)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
          .padding(26)
        stamp(strings.tgNo, progress: -drag.width / 110, angle: 12)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
          .padding(26)
        stamp(
          strings.tgMaybe, progress: abs(drag.width) < 50 ? -drag.height / 130 : 0, angle: 0
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.poster))
      .overlay(
        RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.poster)
          .strokeBorder(.white.opacity(isTop ? 0.12 : 0.05), lineWidth: 1)
      )
      .shadow(color: .black.opacity(isTop ? 0.45 : 0.2), radius: 24, y: 18)
      .brightness(Double(depth) * -0.25)
      // The next card peeks out above, a little smaller.
      .scaleEffect(1 - CGFloat(depth) * 0.06, anchor: .top)
      .offset(y: CGFloat(depth) * -14)
      .rotation3DEffect(
        .degrees(Double(-drag.height / 40)), axis: (x: 1, y: 0, z: 0), perspective: 0.4
      )
      .offset(x: drag.width, y: drag.height * 0.6)
      .rotationEffect(.degrees(Double(drag.width / 16)), anchor: .bottom)
      .animation(.spring(response: 0.5, dampingFraction: 0.74), value: depth)
      .allowsHitTesting(isTop)
      .gesture(
        DragGesture()
          .onChanged { value in
            drag = value.translation
            let next = decision(for: value.translation)
            if next != armed {
              armed = next
              if next != nil { Haptics.impact(.light) }
            }
          }
          .onEnded { value in
            let vx = value.predictedEndTranslation.width
            if let d = decision(for: value.translation) {
              fling(d)
            } else if vx > 500 {
              fling(.like)
            } else if vx < -500 {
              fling(.pass)
            } else {
              armed = nil
              withAnimation(.spring(response: 0.4, dampingFraction: 0.55)) { drag = .zero }
            }
          }
      )
      .onAppear { size = geo.size }
      .onChange(of: geo.size) { _, new in size = new }
      .onChange(of: command) { _, new in
        guard isTop, let new else { return }
        command = nil
        // A tap first leans the card the way it's going, then throws it.
        withAnimation(.spring(response: 0.22, dampingFraction: 0.8)) {
          drag = new == .maybe ? CGSize(width: 0, height: -70) : CGSize(width: new == .like ? 70 : -70, height: 0)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { fling(new) }
      }
      .accessibilityElement(children: .combine)
    }
  }

  private func decision(for t: CGSize) -> TogetherDecision? {
    if t.width > 110 { return .like }
    if t.width < -110 { return .pass }
    if t.height < -130 && abs(t.width) < 60 { return .maybe }
    return nil
  }

  private func fling(_ decision: TogetherDecision) {
    let target: CGSize
    switch decision {
    case .like: target = CGSize(width: size.width * 1.7, height: drag.height + 60)
    case .pass: target = CGSize(width: -size.width * 1.7, height: drag.height + 60)
    case .maybe: target = CGSize(width: drag.width, height: -size.height * 2)
    }
    Haptics.impact(decision == .like ? .medium : .light)
    withAnimation(.spring(response: 0.45, dampingFraction: 0.9)) { drag = target }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { onVote(decision) }
  }

  private func stamp(_ text: String, progress: CGFloat, angle: Double) -> some View {
    let p = max(0, min(progress, 1))
    return Text(text)
      .font(.app(size: 24, weight: .medium))
      .tracking(1.5)
      .foregroundColor(.white)
      .padding(.horizontal, 16)
      .padding(.vertical, 6)
      .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 10))
      .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white, lineWidth: 3))
      .rotationEffect(.degrees(angle))
      .scaleEffect(1.6 - 0.6 * p)
      .opacity(p)
  }
}

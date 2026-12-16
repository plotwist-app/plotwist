//
//  StatusSheet.swift
//  Plotwist
//

import SwiftUI

struct StatusSheet: View {
  let mediaId: Int
  let mediaType: String
  let initialStatus: UserItemStatus?
  let initialItemId: String?
  let initialWatchEntries: [WatchEntry]
  let onStatusChanged: (UserItemStatus?, [WatchEntry]) -> Void

  @Environment(\.dismiss) private var dismiss
  @ObservedObject private var themeManager = ThemeManager.shared
  @State private var isLoading = false
  @State private var isAddingRewatch = false
  @State private var selectedStatus: UserItemStatus?
  @State private var currentItemId: String?
  @State private var watchEntries: [WatchEntry] = []
  @State private var showErrorAlert = false
  @State private var contentHeight: CGFloat = 420

  init(
    mediaId: Int,
    mediaType: String,
    currentStatus: UserItemStatus?,
    currentItemId: String?,
    watchEntries: [WatchEntry] = [],
    onStatusChanged: @escaping (UserItemStatus?, [WatchEntry]) -> Void
  ) {
    self.mediaId = mediaId
    self.mediaType = mediaType
    self.initialStatus = currentStatus
    self.initialItemId = currentItemId
    self.initialWatchEntries = watchEntries
    self.onStatusChanged = onStatusChanged
    _selectedStatus = State(initialValue: currentStatus)
    _currentItemId = State(initialValue: currentItemId)
    _watchEntries = State(initialValue: watchEntries)
  }

  /// Most common choices first, in the order a title goes through them.
  private let choices: [UserItemStatus] = [.watchlist, .watching, .watched, .dropped]

  var body: some View {
    FloatingSheetContainer {
      ScrollView {
        VStack(alignment: .leading, spacing: 0) {
          Text(L10n.current.updateStatus)
            .screenTitleStyle()
            .foregroundColor(.appForegroundAdaptive)
            .accessibilityAddTraits(.isHeader)
            .padding(.top, 32)
            .padding(.bottom, 12)

          ForEach(choices, id: \.rawValue) { status in
            StatusChoiceRow(
              status: status,
              isSelected: selectedStatus == status,
              action: {
                if status == selectedStatus { dismiss() } else { select(status) }
              }
            )

            if status != choices.last {
              Rectangle()
                .fill(Color.appDividerAdaptive)
                .frame(height: 1)
                .padding(.leading, 44)
            }
          }

          if selectedStatus == .watched && !watchEntries.isEmpty {
            watchLog
              .padding(.top, 24)
              .transition(.opacity)
          }

          if currentItemId != nil {
            Button(action: remove) {
              Text(L10n.current.removeFromCollection)
                .font(.app(.callout, .medium))
                .underline()
                .foregroundColor(.appForegroundAdaptive)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(DetailPressStyle())
            .disabled(isLoading)
            .padding(.top, 16)
            .transition(.opacity)
          }
        }
        .padding(.horizontal, DetailMetrics.horizontalPadding)
        .padding(.bottom, 16)
        .onGeometryChange(for: CGFloat.self) {
          $0.size.height
        } action: {
          contentHeight = $0
        }
      }
      .scrollBounceBehavior(.basedOnSize)
    }
    .presentationDetents([.height(min(contentHeight, 640))])
    .presentationBackground { Color.appSheetBackgroundAdaptive.ignoresSafeArea() }
    .presentationDragIndicator(.visible)
    .presentationCornerRadius(32)
    .preferredColorScheme(themeManager.current.colorScheme)
    .alert(L10n.current.somethingWentWrong, isPresented: $showErrorAlert) {
      Button("OK", role: .cancel) {}
    }
  }

  private var watchLog: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text(L10n.current.watchLog)
          .font(.app(.headline, .medium))
          .foregroundColor(.appForegroundAdaptive)

        Spacer()

        Button(action: addRewatch) {
          Text(L10n.current.rewatchedAgain)
            .font(.app(.subheadline, .medium))
            .foregroundColor(.appForegroundAdaptive)
            .opacity(isAddingRewatch ? 0.4 : 1)
            .padding(.horizontal, 14)
            .frame(height: 36)
            .background(Color.appInputFilled)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.input))
        }
        .buttonStyle(DetailPressStyle())
        .disabled(isAddingRewatch)
      }

      VStack(alignment: .leading, spacing: 0) {
        ForEach(Array(watchEntries.enumerated()), id: \.element.id) { index, entry in
          WatchEntryRow(
            index: index,
            entry: entry,
            isLast: index == watchEntries.count - 1,
            canDelete: watchEntries.count > 1,
            onDelete: { deleteWatchEntry(entry) }
          )
        }
      }
    }
  }

  private var apiMediaType: String { mediaType == "movie" ? "MOVIE" : "TV_SHOW" }

  /// The choice is marked at once and goes back if the request fails.
  private func select(_ status: UserItemStatus) {
    guard !isLoading else { return }
    let previous = selectedStatus
    isLoading = true
    withAnimation(.pop) { selectedStatus = status }
    Haptics.impact(.medium)

    Task {
      do {
        async let pause: () = Task.sleep(for: .milliseconds(380))
        let item = try await UserItemService.shared.upsertUserItem(
          tmdbId: mediaId, mediaType: apiMediaType, status: status)
        // Lets the mark land before the sheet leaves.
        try? await pause

        AnalyticsService.shared.track(
          .mediaStatusChanged(
            tmdbId: mediaId, mediaType: mediaType, status: status.rawValue, source: "status_sheet"))
        CollectionCache.shared.invalidateCache()

        isLoading = false
        currentItemId = item.id
        onStatusChanged(status, item.watchEntries ?? [])
        dismiss()
      } catch {
        isLoading = false
        withAnimation(.snap) { selectedStatus = previous }
        showErrorAlert = true
      }
    }
  }

  private func remove() {
    guard let itemId = currentItemId, !isLoading else { return }
    isLoading = true

    Task {
      do {
        try await UserItemService.shared.deleteUserItem(
          id: itemId, tmdbId: mediaId, mediaType: apiMediaType)
        AnalyticsService.shared.track(.mediaStatusRemoved(tmdbId: mediaId, mediaType: mediaType))
        CollectionCache.shared.invalidateCache()
        Haptics.impact(.light)
        isLoading = false
        onStatusChanged(nil, [])
        dismiss()
      } catch {
        isLoading = false
        showErrorAlert = true
      }
    }
  }

  private func addRewatch() {
    guard let itemId = currentItemId else { return }

    isAddingRewatch = true

    Task {
      do {
        let newEntry = try await UserItemService.shared.addWatchEntry(userItemId: itemId)

        await MainActor.run {
          isAddingRewatch = false
          withAnimation(.snap) { watchEntries.append(newEntry) }
          onStatusChanged(selectedStatus, watchEntries)
          Haptics.impact(.medium)

          // Track rewatch added
          AnalyticsService.shared.track(
            .rewatchAdded(
              tmdbId: mediaId,
              mediaType: mediaType,
              count: watchEntries.count
            ))
        }
      } catch {
        await MainActor.run {
          isAddingRewatch = false
          showErrorAlert = true
        }
      }
    }
  }

  private func deleteWatchEntry(_ entry: WatchEntry) {
    Task {
      do {
        try await UserItemService.shared.deleteWatchEntry(id: entry.id)

        await MainActor.run {
          withAnimation(.snap) { watchEntries.removeAll { $0.id == entry.id } }
          onStatusChanged(selectedStatus, watchEntries)
          Haptics.impact(.light)
        }
      } catch {
        await MainActor.run {
          showErrorAlert = true
        }
      }
    }
  }
}

// MARK: - Watch Entry Row
struct WatchEntryRow: View {
  let index: Int
  let entry: WatchEntry
  let isLast: Bool
  let canDelete: Bool
  let onDelete: () -> Void

  private var formattedDate: String {
    guard let date = entry.date else { return "" }
    let formatter = DateFormatter()
    formatter.dateStyle = .medium
    formatter.timeStyle = .none
    return formatter.string(from: date)
  }

  private var ordinalLabel: String {
    if index == 0 {
      return L10n.current.firstTime
    } else {
      return L10n.current.nthTime.replacingOccurrences(of: "%@", with: ordinalNumber)
    }
  }

  private var ordinalNumber: String {
    let number = index + 1
    let language = Language.current

    switch language {
    case .enUS:
      // English ordinals: 1st, 2nd, 3rd, 4th...
      switch number {
      case 1: return "1st"
      case 2: return "2nd"
      case 3: return "3rd"
      default: return "\(number)th"
      }
    case .ptBR, .esES, .itIT:
      // Portuguese/Spanish/Italian: 1ª, 2ª, 3ª...
      return "\(number)ª"
    case .frFR:
      // French: 1ère, 2ème, 3ème...
      return number == 1 ? "1ère" : "\(number)ème"
    case .deDE:
      // German: 1., 2., 3....
      return "\(number)."
    case .jaJP:
      // Japanese: 1, 2, 3...
      return "\(number)"
    }
  }

  private var isFirst: Bool {
    index == 0
  }

  var body: some View {
    HStack(spacing: 12) {
      // Timeline indicator
      ZStack(alignment: .center) {
        VStack(spacing: 0) {
          // Top line (for non-first items) - connects from previous dot
          Rectangle()
            .fill(isFirst ? Color.clear : Color.appMutedForegroundAdaptive.opacity(0.3))
            .frame(width: 1, height: 12)

          // Space for dot
          Color.clear
            .frame(height: 8)

          // Bottom line (for non-last items) - connects to next dot
          Rectangle()
            .fill(isLast ? Color.clear : Color.appMutedForegroundAdaptive.opacity(0.3))
            .frame(width: 1, height: 12)
        }

        // Dot - centered
        Circle()
          .fill(Color.appMutedForegroundAdaptive.opacity(0.5))
          .frame(width: 8, height: 8)
      }
      .frame(width: 8, height: 32)

      // Content
      HStack(spacing: 6) {
        Text(ordinalLabel)
          .font(.app(.subheadline))
          .foregroundColor(.appForegroundAdaptive)

        Circle()
          .fill(Color.appMutedForegroundAdaptive.opacity(0.5))
          .frame(width: 4, height: 4)

        Text(formattedDate)
          .font(.app(.subheadline))
          .foregroundColor(.appMutedForegroundAdaptive)

        Spacer()

        if canDelete {
          Button(action: onDelete) {
            Image(systemName: "xmark")
              .font(.system(size: 12, weight: .medium))
              .foregroundColor(.appMutedForegroundAdaptive)
          }
        }
      }
    }
    .frame(height: 32)
  }
}

// MARK: - Status Choice
private struct StatusChoiceRow: View {
  let status: UserItemStatus
  let isSelected: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 16) {
        Image(systemName: status.icon)
          .font(.system(size: 21))
          .foregroundColor(isSelected ? status.tint : .appForegroundAdaptive)
          .frame(width: 28)

        VStack(alignment: .leading, spacing: 2) {
          Text(status.choiceName(strings: L10n.current))
            .font(.app(.headline, .medium))
            .foregroundColor(.appForegroundAdaptive)
          Text(status.hint(strings: L10n.current))
            .font(.app(.subheadline))
            .foregroundColor(.appMutedForegroundAdaptive)
        }

        Spacer(minLength: 8)

        Circle()
          .strokeBorder(
            isSelected ? Color.appForegroundAdaptive : .appMutedForegroundAdaptive.opacity(0.45),
            lineWidth: isSelected ? 7 : 1.5
          )
          .frame(width: 24, height: 24)
      }
      .padding(.vertical, 14)
      .contentShape(Rectangle())
    }
    .buttonStyle(DetailPressStyle())
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}

// MARK: - Preview
#Preview {
  StatusSheet(
    mediaId: 550,
    mediaType: "movie",
    currentStatus: .watched,
    currentItemId: "123",
    watchEntries: [
      WatchEntry(id: "1", watchedAt: "2025-01-10T12:00:00.000Z"),
      WatchEntry(id: "2", watchedAt: "2025-01-15T12:00:00.000Z"),
      WatchEntry(id: "3", watchedAt: "2025-01-17T12:00:00.000Z"),
    ],
    onStatusChanged: { _, _ in }
  )
}

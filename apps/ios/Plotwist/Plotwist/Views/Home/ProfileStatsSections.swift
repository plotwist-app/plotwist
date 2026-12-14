//
//  ProfileStatsSections.swift
//  Plotwist

import SwiftUI

// MARK: - Content of a period

struct MonthSectionContentView: View {
  let section: MonthSection
  let userId: String
  let strings: Strings
  let period: String

  private var periodLabel: String {
    period == "all" ? strings.allTime : section.displayName
  }

  var body: some View {
    VStack(spacing: 0) {
      hours

      if !section.watchedGenres.isEmpty {
        DetailDivider()
        genres
      }

      if let review = section.bestReviews.first {
        DetailDivider()
        bestReview(review)
      }
    }
  }

  // MARK: - Hours

  private var hours: some View {
    NavigationLink {
      TimeWatchedDetailView(
        totalHours: section.totalHours,
        movieHours: section.movieHours,
        seriesHours: section.seriesHours,
        monthlyHours: section.monthlyHours,
        comparisonHours: section.comparisonHours,
        peakTimeSlot: section.peakTimeSlot,
        hourlyDistribution: section.hourlyDistribution,
        dailyActivity: section.dailyActivity,
        percentileRank: section.percentileRank,
        periodLabel: periodLabel,
        strings: strings,
        userId: userId,
        period: section.yearMonth
      )
    } label: {
      VStack(spacing: 2) {
        CountUpText(value: section.totalHours)
          .font(.app(size: 112, weight: .medium))
          .tracking(-3)
          .lineLimit(1)
          .minimumScaleFactor(0.4)
          .foregroundColor(.appForegroundAdaptive)

        sectionLink(strings.hoursWatched)

        if let comparison {
          Text(comparison)
            .font(.app(.subheadline))
            .foregroundColor(.appMutedForegroundAdaptive)
            .padding(.top, 4)
        }
      }
      .frame(maxWidth: .infinity)
      .padding(.horizontal, DetailMetrics.horizontalPadding)
      .contentShape(Rectangle())
    }
    .buttonStyle(DetailPressStyle())
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(formatTotalHours(section.totalHours)) \(strings.hoursWatched)")
    .accessibilityAddTraits(.isButton)
  }

  private var comparison: String? {
    guard period != "all", let previous = section.comparisonHours else { return nil }
    let delta = section.totalHours - previous
    return "\(delta >= 0 ? "+" : "−")\(formatHoursMinutes(abs(delta))) \(strings.vsLastMonthShort)"
  }

  private func sectionLink(_ text: String) -> some View {
    HStack(spacing: 6) {
      Text(text).sectionTitleStyle()
      Image(systemName: "chevron.right")
        .font(.system(size: 13, weight: .semibold))
    }
    .foregroundColor(.appForegroundAdaptive)
  }

  // MARK: - Genres

  private var genres: some View {
    NavigationLink {
      PeriodGenresView(
        genres: section.watchedGenres,
        periodLabel: periodLabel,
        strings: strings,
        userId: userId,
        period: section.yearMonth
      )
    } label: {
      VStack(alignment: .leading, spacing: 18) {
        sectionLink(strings.favoriteGenres)
        GenreBars(genres: Array(section.watchedGenres.prefix(5)))
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, DetailMetrics.horizontalPadding)
      .contentShape(Rectangle())
    }
    .buttonStyle(DetailPressStyle())
  }

  // MARK: - Best review

  private func bestReview(_ review: BestReview) -> some View {
    NavigationLink {
      PeriodReviewsView(
        reviews: section.bestReviews,
        periodLabel: periodLabel,
        strings: strings,
        userId: userId,
        period: section.yearMonth
      )
    } label: {
      VStack(alignment: .leading, spacing: 16) {
        sectionLink(strings.bestReviewTitle)

        HStack(spacing: 16) {
          CachedAsyncImage(url: review.posterURL) { image in
            image
              .resizable()
              .aspectRatio(contentMode: .fill)
          } placeholder: {
            Rectangle().fill(Color.appBorderAdaptive)
          }
          .frame(width: 72, height: 108)
          .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.input))

          VStack(alignment: .leading, spacing: 6) {
            Text(review.title)
              .font(.app(.body, .medium))
              .foregroundColor(.appForegroundAdaptive)
              .lineLimit(2)
            HStack(spacing: 6) {
              Image(systemName: "star.fill")
                .font(.system(size: 12))
                .foregroundColor(.appStarYellow)
              Text(DetailFormat.rating(review.rating))
                .font(.app(.subheadline, .medium))
                .foregroundColor(.appForegroundAdaptive)
            }
          }
          .multilineTextAlignment(.leading)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, DetailMetrics.horizontalPadding)
      .contentShape(Rectangle())
    }
    .buttonStyle(DetailPressStyle())
  }
}

// MARK: - Count up

/// Number that climbs to its value when it first shows up.
struct CountUpText: View {
  let value: Double

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var shown: Double = 0

  var body: some View {
    Color.clear
      .frame(height: 0)
      .modifier(RollingNumber(number: shown))
      .task {
        guard !reduceMotion else { return shown = value }
        // Started in the same frame, the number would show up already at its value.
        try? await Task.sleep(for: .milliseconds(120))
        withAnimation(.easeOut(duration: 0.9)) { shown = value }
      }
      .onChange(of: value) { _, new in
        withAnimation(.easeOut(duration: 0.5)) { shown = new }
      }
  }

  private struct RollingNumber: ViewModifier, Animatable {
    var number: Double

    nonisolated var animatableData: Double {
      get { number }
      set { number = newValue }
    }

    func body(content: Content) -> some View {
      Text(formatTotalHours(number)).monospacedDigit()
    }
  }
}

// MARK: - Genre bars

private struct GenreBars: View {
  let genres: [WatchedGenre]

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var isGrown = false

  private var top: Double { Double(max(genres.first?.count ?? 1, 1)) }

  var body: some View {
    VStack(spacing: 18) {
      ForEach(Array(genres.enumerated()), id: \.element.id) { index, genre in
        VStack(spacing: 8) {
          HStack {
            Text(genre.name)
              .font(.app(.body, .medium))
              .foregroundColor(.appForegroundAdaptive)
              .lineLimit(1)
            Spacer()
            Text("\(genre.count)")
              .font(.app(.subheadline))
              .foregroundColor(.appMutedForegroundAdaptive)
          }

          Capsule()
            .fill(Color.appInputFilled)
            .overlay {
              Capsule()
                .fill(Color.appForegroundAdaptive)
                .scaleEffect(x: isGrown ? Double(genre.count) / top : 0, anchor: .leading)
                .animation(reduceMotion ? nil : .soft.delay(Double(index) * 0.06), value: isGrown)
            }
            .clipShape(Capsule())
            .frame(height: 6)
        }
        .accessibilityElement(children: .combine)
      }
    }
    .task {
      if !reduceMotion { try? await Task.sleep(for: .milliseconds(200)) }
      isGrown = true
    }
  }
}

// MARK: - Skeleton

struct StatsSkeletonView: View {
  var body: some View {
    VStack(spacing: 0) {
      VStack(spacing: 14) {
        bar(width: 190, height: 92)
        bar(width: 150, height: 18)
      }
      .padding(.top, 14)

      DetailDivider()

      VStack(alignment: .leading, spacing: 24) {
        bar(width: 170, height: 18)
        ForEach(0..<4, id: \.self) { _ in
          bar(width: nil, height: 14)
        }
      }
      .padding(.horizontal, DetailMetrics.horizontalPadding)
    }
  }

  private func bar(width: CGFloat?, height: CGFloat) -> some View {
    RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.thumbnail)
      .fill(Color.appBorderAdaptive)
      .frame(width: width, height: height)
  }
}

// MARK: - What PRO adds

struct LockedStatsView: View {
  let strings: Strings
  let onUpgrade: () -> Void

  private var extras: [(icon: String, title: String)] {
    [
      ("waveform.path", strings.yourTasteDNA),
      ("star", strings.ratingInsights),
      ("globe", strings.watchedCountries),
      ("sparkles", strings.aiRecommendations),
    ]
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      ProBadge()

      ForEach(extras, id: \.title) { extra in
        HStack(spacing: 14) {
          Image(systemName: extra.icon)
            .font(.system(size: 17))
            .frame(width: 24)
          Text(extra.title)
            .font(.app(.body))
        }
        .foregroundColor(.appForegroundAdaptive)
      }

      Button(action: onUpgrade) {
        DetailMoreLabel(text: strings.unlockFullProfile)
      }
      .buttonStyle(DetailPressStyle())
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

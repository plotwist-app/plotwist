//
//  TogetherMagic.swift
//  Plotwist
//
//  The few pieces Together is made of: how screens arrive, the light a poster
//  gives the room, a fan of posters, and the poster card itself.
//

import SwiftUI

// MARK: - Motion

extension Animation {
  /// Screens and big reveals: slower, lands without bounce.
  static let scene = Animation.spring(response: 0.6, dampingFraction: 0.88)
}

/// Fades in from slightly below and out of focus, after `delay`.
private struct RiseIn: ViewModifier {
  let delay: Double
  @State private var shown = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func body(content: Content) -> some View {
    content
      .opacity(shown ? 1 : 0)
      .offset(y: shown || reduceMotion ? 0 : 22)
      .blur(radius: shown || reduceMotion ? 0 : 6)
      .onAppear {
        withAnimation(.spring(response: 0.6, dampingFraction: 0.84).delay(delay)) { shown = true }
      }
  }
}

extension View {
  func rise(_ delay: Double = 0) -> some View { modifier(RiseIn(delay: delay)) }
}

private struct BlurFade: ViewModifier {
  let blur: CGFloat
  let opacity: Double
  let y: CGFloat
  func body(content: Content) -> some View {
    content.blur(radius: blur).opacity(opacity).offset(y: y)
  }
}

extension AnyTransition {
  /// One screen dissolves into the next, like a cut in a film.
  static var dissolve: AnyTransition {
    .asymmetric(
      insertion: .modifier(
        active: BlurFade(blur: 14, opacity: 0, y: 18), identity: BlurFade(blur: 0, opacity: 1, y: 0)),
      removal: .modifier(
        active: BlurFade(blur: 10, opacity: 0, y: -10), identity: BlurFade(blur: 0, opacity: 1, y: 0))
    )
  }
}

// MARK: - Light from the poster

/// The poster, blurred into the room's light. Changes softly when the poster does.
struct PosterGlow: View {
  let url: URL?
  var intensity: Double = 0.6

  var body: some View {
    Color.appBackgroundAdaptive
      .overlay {
        ZStack {
          if let url {
            CachedAsyncImage(url: url) { image in
              image.resizable().scaledToFill()
            } placeholder: {
              Color.clear
            }
            .scaleEffect(1.3)
            .blur(radius: 90)
            .saturation(1.5)
            .opacity(intensity)
            .id(url)
            .transition(.opacity)
          }
        }
        .animation(.easeInOut(duration: 0.7), value: url)
      }
      .overlay(
        LinearGradient(
          colors: [.clear, Color.appBackgroundAdaptive.opacity(0.7)], startPoint: .center,
          endPoint: .bottom)
      )
      .clipped()
      .ignoresSafeArea()
  }
}

// MARK: - Sparks

/// A short burst of white sparks when `trigger` is set or changes.
struct SparkBurst: View {
  let trigger: Int
  var count = 80

  @State private var start: Date?
  @State private var sparks: [Spark] = []
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private struct Spark {
    let angle = Double.random(in: 0..<(2 * .pi))
    let speed = Double.random(in: 140...360)
    let size = Double.random(in: 3...7)
    let life = Double.random(in: 1.1...2.0)
    let spin = Double.random(in: -8...8)
    let gold = Bool.random()
    let round = Int.random(in: 0..<3) == 0
  }

  var body: some View {
    TimelineView(.animation(paused: start == nil)) { timeline in
      Canvas { context, size in
        guard let start else { return }
        let t = timeline.date.timeIntervalSince(start)
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        for spark in sparks where t < spark.life {
          let travel = spark.speed * (1 - exp(-t * 3.2)) / 3.2 * 3
          let x = center.x + cos(spark.angle) * travel
          let y = center.y + sin(spark.angle) * travel + 160 * t * t
          var piece = context
          piece.opacity = max(0, 1 - t / spark.life)
          piece.translateBy(x: x, y: y)
          piece.rotate(by: .radians(spark.spin * t))
          let rect = CGRect(
            x: -spark.size / 2, y: -spark.size / 2, width: spark.size,
            height: spark.round ? spark.size : spark.size * 0.45)
          let color: Color = .white.opacity(spark.gold ? 0.6 : 1)
          piece.fill(
            spark.round ? Path(ellipseIn: rect) : Path(roundedRect: rect, cornerRadius: 1),
            with: .color(color))
        }
      }
    }
    .allowsHitTesting(false)
    .onChange(of: trigger) { fire() }
    .onAppear { if trigger > 0 { fire() } }
  }

  private func fire() {
    guard !reduceMotion else { return }
    sparks = (0..<count).map { _ in Spark() }
    start = Date()
    DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { start = nil }
  }
}

// MARK: - Posters

/// Three posters fanned out: the mark for a kind of night.
struct PosterFan: View {
  let urls: [URL]
  var width: CGFloat = 64
  var open: CGFloat = 1

  var body: some View {
    ZStack {
      ForEach(Array(urls.prefix(3).enumerated().reversed()), id: \.element) { i, url in
        CachedAsyncImage(url: url) { image in
          image.resizable().scaledToFill()
        } placeholder: {
          Color.white.opacity(0.08)
        }
        .frame(width: width, height: width * 1.5)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.thumbnail))
        .shadow(color: .black.opacity(0.35), radius: 8, y: 5)
        .rotationEffect(.degrees(Double(i - 1) * 9 * open), anchor: .bottom)
        .offset(x: CGFloat(i - 1) * width * 0.48 * open, y: CGFloat(abs(i - 1)) * 6)
      }
    }
    .animation(.pop, value: open)
  }
}

/// A card landing: up from slightly below and smaller, with no bounce to speak of.
struct Arrive: ViewModifier {
  @State private var landed = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func body(content: Content) -> some View {
    content
      .scaleEffect(landed || reduceMotion ? 1 : 0.92)
      .offset(y: landed || reduceMotion ? 0 : 40)
      .opacity(landed ? 1 : 0)
      .onAppear {
        withAnimation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.08)) { landed = true }
      }
  }
}

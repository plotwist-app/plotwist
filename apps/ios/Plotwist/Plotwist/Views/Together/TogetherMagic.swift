//
//  TogetherMagic.swift
//  Plotwist
//
//  The few pieces Together is made of: how screens arrive, the light a poster
//  gives the room, a fan of posters, and the poster card itself.
//

import CoreImage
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

/// The poster's colors as light along the screen's own edge, the way a voice screen
/// glows while it talks: a thin line around the bottom corners that climbs the sides
/// and fades out halfway up, with a faint haze inside. It shimmers slowly. Changes
/// softly with the poster; holds still with Reduce Motion.
struct PosterGlow: View {
  let url: URL?
  var intensity: Double = 0.7

  /// Close to the iPhone's own screen corners, so the line follows the glass.
  private let screenCorner: CGFloat = 58

  @State private var colors: [Color]?
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    GeometryReader { proxy in
      let size = proxy.size
      ZStack {
        if let colors, colors.count == 2 {
          TimelineView(.animation(paused: reduceMotion)) { timeline in
            let t = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            // Two slow waves that never line up, so it shimmers instead of pulsing.
            let shimmer = 0.5 + 0.3 * sin(t * 1.3) + 0.2 * sin(t * 3.1 + 1)
            let reach = 0.5 + 0.08 * sin(t * 0.9)
            edge(colors, size: size, reach: reach)
              .opacity(intensity * (0.65 + 0.35 * shimmer))
          }
          .transition(.opacity)
          .id(colors.description)
        }
      }
      .frame(width: size.width, height: size.height)
    }
    .animation(.easeInOut(duration: 0.9), value: colors?.description)
    .allowsHitTesting(false)
    .ignoresSafeArea()
    .task(id: url) {
      guard let url else { colors = nil; return }
      guard let image = await ImageCache.shared.loadImage(from: url) else { return }
      let found = await Task.detached(priority: .utility) { PosterLight.colors(of: image) }.value
      colors = found
    }
  }

  private func edge(_ colors: [Color], size: CGSize, reach: Double) -> some View {
    let shape = RoundedRectangle(cornerRadius: screenCorner, style: .continuous)
    let tint = LinearGradient(colors: [colors[0], colors[1], colors[0]], startPoint: .leading, endPoint: .trailing)
    return ZStack {
      // Faint haze rising from the bottom.
      Rectangle()
        .fill(LinearGradient(colors: [colors[1].opacity(0.10), .clear], startPoint: .bottom, endPoint: .top))
      // Halo, then the thin bright line on the glass.
      shape.inset(by: 1).stroke(tint, lineWidth: 10).blur(radius: 12).opacity(0.7)
      shape.inset(by: 0.75).stroke(tint, lineWidth: 1.5).blur(radius: 0.5)
    }
    .frame(width: size.width, height: size.height)
    .mask(
      LinearGradient(
        stops: [.init(color: .black, location: 0), .init(color: .clear, location: reach)],
        startPoint: .bottom, endPoint: .top
      )
    )
  }
}

/// Average color of the top and the bottom of a poster, made bright enough to read as light.
enum PosterLight {
  private static let context = CIContext(options: [.workingColorSpace: NSNull()])

  static func colors(of image: UIImage) -> [Color]? {
    guard let cg = image.cgImage else { return nil }
    let input = CIImage(cgImage: cg)
    let extent = input.extent
    let halves = [
      CGRect(x: extent.minX, y: extent.midY, width: extent.width, height: extent.height / 2),
      CGRect(x: extent.minX, y: extent.minY, width: extent.width, height: extent.height / 2),
    ]
    let found = halves.compactMap { average(of: input, in: $0) }
    return found.count == 2 ? found : nil
  }

  private static func average(of image: CIImage, in rect: CGRect) -> Color? {
    guard
      let filter = CIFilter(
        name: "CIAreaAverage",
        parameters: [kCIInputImageKey: image, kCIInputExtentKey: CIVector(cgRect: rect)]),
      let output = filter.outputImage
    else { return nil }
    var pixel = [UInt8](repeating: 0, count: 4)
    context.render(
      output, toBitmap: &pixel, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
      format: .RGBA8, colorSpace: nil)
    var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
    UIColor(
      red: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255, blue: CGFloat(pixel[2]) / 255,
      alpha: 1
    ).getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
    // A dark poster still gives off some light; a gray one gets a little color back.
    return Color(
      hue: Double(hue), saturation: Double(min(1, saturation * 1.4)),
      brightness: Double(max(brightness, 0.8)))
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

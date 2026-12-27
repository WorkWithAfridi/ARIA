import AppKit
import SwiftUI

/// The notch silhouette: a flat top as wide as the shape, inner top corners
/// that curve out into the menu bar edge, and rounded bottom corners.
struct NotchShape: Shape {
  var topRadius: CGFloat
  var bottomRadius: CGFloat

  var animatableData: AnimatablePair<CGFloat, CGFloat> {
    get { AnimatablePair(topRadius, bottomRadius) }
    set {
      topRadius = newValue.first
      bottomRadius = newValue.second
    }
  }

  func path(in rect: CGRect) -> Path {
    let t = min(topRadius, rect.width / 4)
    let b = min(bottomRadius, (rect.width - 2 * t) / 2, rect.height - t)
    var path = Path()
    path.move(to: CGPoint(x: rect.minX, y: rect.minY))
    path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
    path.addQuadCurve(
      to: CGPoint(x: rect.maxX - t, y: rect.minY + t),
      control: CGPoint(x: rect.maxX - t, y: rect.minY))
    path.addLine(to: CGPoint(x: rect.maxX - t, y: rect.maxY - b))
    path.addQuadCurve(
      to: CGPoint(x: rect.maxX - t - b, y: rect.maxY),
      control: CGPoint(x: rect.maxX - t, y: rect.maxY))
    path.addLine(to: CGPoint(x: rect.minX + t + b, y: rect.maxY))
    path.addQuadCurve(
      to: CGPoint(x: rect.minX + t, y: rect.maxY - b),
      control: CGPoint(x: rect.minX + t, y: rect.maxY))
    path.addLine(to: CGPoint(x: rect.minX + t, y: rect.minY + t))
    path.addQuadCurve(
      to: CGPoint(x: rect.minX, y: rect.minY),
      control: CGPoint(x: rect.minX + t, y: rect.minY))
    path.closeSubpath()
    return path
  }
}

/// The notch player: one black shape that morphs between compact, peek and
/// expanded (docs/MACOS_NOTCH.md §3). It sits top-centre in its panel.
struct NotchRootView: View {
  @ObservedObject var model: NotchModel

  private var expanded: Bool { model.mode == .expanded }

  private var topRadius: CGFloat { expanded ? 14 : 6 }

  private var bottomRadius: CGFloat {
    switch model.mode {
    case .compact: return StudioStyle.radiusCompact
    case .peek: return StudioStyle.radiusCard
    case .expanded: return StudioStyle.radiusSheet
    }
  }

  private var size: CGSize {
    switch model.mode {
    case .compact: return NotchGeometry.compactSize(model.notchSize)
    case .peek: return NotchGeometry.peekSize(model.notchSize)
    case .expanded: return NotchGeometry.expandedSize(model.notchSize)
    }
  }

  private var animation: Animation {
    if model.reduceMotion { return .easeInOut(duration: StudioStyle.seconds(StudioStyle.motionPress)) }
    return expanded
      ? .spring(response: StudioStyle.seconds(StudioStyle.motionPlayer), dampingFraction: 0.82)
      : StudioStyle.standard(StudioStyle.motionNavigation)
  }

  var body: some View {
    ZStack(alignment: .top) {
      NotchShape(topRadius: topRadius, bottomRadius: bottomRadius)
        .fill(StudioStyle.notch)
        .shadow(color: .black.opacity(expanded ? 0.4 : 0), radius: 12, y: 6)
      content
        .padding(.horizontal, topRadius)
        .clipped()
    }
    .frame(width: size.width, height: size.height)
    .scaleEffect(
      model.mode == .compact && model.hovering && !model.reduceMotion ? 1.06 : 1, anchor: .top)
    .contentShape(NotchShape(topRadius: topRadius, bottomRadius: bottomRadius))
    .onHover { inside in
      withAnimation(StudioStyle.enter(StudioStyle.motionState)) { model.hovering = inside }
    }
    .onTapGesture { if !expanded { model.mode = .expanded } }
    .animation(animation, value: model.mode)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .environment(\.colorScheme, .dark)
  }

  @ViewBuilder private var content: some View {
    switch model.mode {
    case .compact:
      CompactRow(model: model)
        .transition(.opacity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(compactLabel)
        .accessibilityHint("Opens the player")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.mode = .expanded }
    case .peek:
      VStack(spacing: 0) {
        CompactRow(model: model)
        PeekLine(model: model).padding(.horizontal, StudioStyle.s16)
      }
      .transition(.opacity)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(compactLabel)
    case .expanded:
      ExpandedPlayer(model: model)
        .transition(.opacity.animation(StudioStyle.enter(StudioStyle.motionNavigation).delay(0.08)))
    }
  }

  private var compactLabel: String {
    model.artist.isEmpty
      ? "Now playing: \(model.title)" : "Now playing: \(model.title) by \(model.artist)"
  }
}

// MARK: Compact and peek

private struct CompactRow: View {
  @ObservedObject var model: NotchModel

  var body: some View {
    let height = model.notchSize.height
    let art = max(14, min(24, height - 8))
    HStack(spacing: 0) {
      Artwork(image: model.artwork, size: art, radius: art >= 20 ? StudioStyle.radiusCompact : 4)
        .frame(width: NotchGeometry.wing, alignment: .center)
      if model.hardware {
        Spacer(minLength: model.notchSize.width)
      } else {
        // A drawn notch has room for the title.
        Text(model.title)
          .font(StudioStyle.body(12, weight: 500))
          .foregroundColor(StudioStyle.foreground)
          .lineLimit(1)
          .frame(maxWidth: .infinity)
      }
      LevelBars(playing: model.playing, still: model.reduceMotion, height: art * 0.6)
        .frame(width: NotchGeometry.wing, alignment: .center)
    }
    .frame(height: height)
  }
}

private struct PeekLine: View {
  @ObservedObject var model: NotchModel

  var body: some View {
    HStack(spacing: StudioStyle.s4) {
      Text(model.title)
        .font(StudioStyle.body(13, weight: 600))
        .foregroundColor(StudioStyle.foreground)
      if !model.artist.isEmpty {
        Text("·").foregroundColor(StudioStyle.muted)
        Text(model.artist)
          .font(StudioStyle.body(13))
          .foregroundColor(StudioStyle.secondary)
      }
    }
    .lineLimit(1)
    .frame(height: NotchGeometry.peekExtra - StudioStyle.s4)
  }
}

/// Three bars that move while music plays and rest when paused. Decorative:
/// they do not follow the audio, and they stay still under Reduce Motion.
private struct LevelBars: View {
  let playing: Bool
  let still: Bool
  let height: CGFloat

  var body: some View {
    TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !playing || still)) { context in
      let t = context.date.timeIntervalSinceReferenceDate
      HStack(alignment: .center, spacing: 2) {
        ForEach(0..<3, id: \.self) { index in
          Capsule()
            .fill(playing ? StudioStyle.foreground : StudioStyle.muted)
            .frame(width: 3, height: barHeight(index, t))
        }
      }
      .frame(height: height)
    }
    .accessibilityHidden(true)
  }

  private func barHeight(_ index: Int, _ t: Double) -> CGFloat {
    let rest: CGFloat = 3
    guard playing else { return rest }
    if still { return height * [0.5, 0.85, 0.65][index] }
    let speeds = [5.1, 7.3, 6.2]
    let phases = [0.0, 1.7, 3.1]
    let wave = (sin(t * speeds[index] + phases[index]) + sin(t * speeds[index] * 0.47)) / 2
    return rest + (height - rest) * CGFloat(0.5 + 0.5 * wave)
  }
}

// MARK: Expanded

private struct ExpandedPlayer: View {
  @ObservedObject var model: NotchModel

  var body: some View {
    VStack(spacing: 0) {
      // The band beside the notch: app shortcuts left, like and close right.
      HStack(spacing: StudioStyle.s4) {
        NotchIconButton(icon: "house", label: "Open ARIA") { model.open() }
        NotchIconButton(icon: "magnifying-glass", label: "Search") { model.open("search") }
        NotchIconButton(icon: "queue", label: "Queue") { model.open("showQueue") }
        NotchIconButton(icon: "text-aa", label: "Lyrics") { model.open("showLyrics") }
        Spacer(minLength: model.notchSize.width + StudioStyle.s16)
        NotchIconButton(
          icon: model.liked ? "heart-fill" : "heart", label: model.liked ? "Unlike" : "Like",
          selected: model.liked
        ) { model.action("like") }
        NotchIconButton(icon: "x", label: "Close") { model.mode = .compact }
          .keyboardShortcut(.cancelAction)
      }
      .frame(height: model.notchSize.height)
      .padding(.horizontal, StudioStyle.s12)

      HStack(alignment: .center, spacing: StudioStyle.s16) {
        Artwork(image: model.artwork, size: 88, radius: StudioStyle.radiusCard)
          .onTapGesture { model.open() }
          .help("Open ARIA")
        VStack(alignment: .leading, spacing: StudioStyle.s4) {
          Text(model.title.isEmpty ? "Nothing playing" : model.title)
            .font(StudioStyle.display(17))
            .foregroundColor(StudioStyle.foreground)
            .lineLimit(1)
          if !subtitle.isEmpty {
            Text(subtitle)
              .font(StudioStyle.body(13))
              .foregroundColor(StudioStyle.secondary)
              .lineLimit(1)
          }
          Spacer(minLength: 0)
          ProgressRow(model: model)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        VStack(alignment: .trailing, spacing: 0) {
          Transport(model: model)
          Spacer(minLength: 0)
          VolumeRow(model: model)
        }
        .fixedSize(horizontal: true, vertical: false)
      }
      .frame(height: 88)
      .padding(.horizontal, StudioStyle.s20)
      .padding(.top, StudioStyle.s16)
      .padding(.bottom, StudioStyle.s24)
    }
  }

  /// Artist and album. Singles often carry the song title as the album
  /// name, so an album that repeats the title is left out.
  private var subtitle: String {
    let album = model.album.trimmingCharacters(in: .whitespaces)
    let title = model.title.trimmingCharacters(in: .whitespaces)
    let showAlbum = !album.isEmpty && album.caseInsensitiveCompare(title) != .orderedSame
    return [model.artist, showAlbum ? album : ""].filter { !$0.isEmpty }.joined(separator: " · ")
  }
}

private struct Transport: View {
  @ObservedObject var model: NotchModel

  var body: some View {
    HStack(spacing: StudioStyle.s8) {
      NotchIconButton(
        icon: "shuffle", label: model.shuffle ? "Shuffle on" : "Shuffle off",
        selected: model.shuffle
      ) { model.action("shuffle") }
      NotchIconButton(icon: "skip-back", label: "Previous", enabled: model.canPrevious, size: 20) {
        model.previous()
      }
      Button(action: model.togglePlay) {
        Glyph(name: model.playing ? "pause-fill" : "play-fill", size: 18)
          .foregroundColor(StudioStyle.canvas)
          .frame(width: 40, height: 40)
          .background(Circle().fill(StudioStyle.foreground))
      }
      .buttonStyle(PressStyle())
      .help(model.playing ? "Pause" : "Play")
      .accessibilityLabel(model.playing ? "Pause" : "Play")
      NotchIconButton(icon: "skip-forward", label: "Next", enabled: model.canNext, size: 20) {
        model.next()
      }
      NotchIconButton(
        icon: model.repeatMode == "one" ? "repeat-once" : "repeat", label: repeatLabel,
        selected: model.repeatMode != "off"
      ) { model.action("repeat") }
    }
  }

  private var repeatLabel: String {
    switch model.repeatMode {
    case "all": return "Repeat all"
    case "one": return "Repeat one"
    default: return "Repeat off"
    }
  }
}

private struct ProgressRow: View {
  @ObservedObject var model: NotchModel
  @State private var scrub: Double?

  var body: some View {
    TimelineView(.periodic(from: Date(), by: 0.5)) { context in
      let duration = model.durationMs
      let position = scrub.map { $0 * duration } ?? model.position(at: context.date)
      HStack(spacing: StudioStyle.s8) {
        Text(Self.time(position))
          .font(StudioStyle.figures(12))
          .foregroundColor(StudioStyle.muted)
          .frame(minWidth: 34, alignment: .leading)
        NotchSlider(
          value: duration > 0 ? position / duration : 0,
          label: "Position",
          valueText: "\(Self.time(position)) of \(Self.time(duration))",
          onChange: { scrub = $0 },
          onEnd: {
            model.seek(to: $0)
            scrub = nil
          }
        )
        .disabled(duration <= 0)
        Text(duration > 0 ? "-" + Self.time(max(0, duration - position)) : "--:--")
          .font(StudioStyle.figures(12))
          .foregroundColor(StudioStyle.muted)
          .frame(minWidth: 40, alignment: .trailing)
      }
    }
  }

  static func time(_ milliseconds: Double) -> String {
    let total = Int(max(0, milliseconds) / 1000)
    let hours = total / 3600
    let minutes = (total % 3600) / 60
    let seconds = total % 60
    return hours > 0
      ? String(format: "%d:%02d:%02d", hours, minutes, seconds)
      : String(format: "%d:%02d", minutes, seconds)
  }
}

private struct VolumeRow: View {
  @ObservedObject var model: NotchModel

  var body: some View {
    HStack(spacing: StudioStyle.s8) {
      Glyph(name: model.volume <= 0 ? "speaker-slash" : "speaker-high", size: 16)
        .foregroundColor(StudioStyle.secondary)
        .accessibilityHidden(true)
      NotchSlider(
        value: model.volume,
        label: "Volume",
        valueText: "\(Int((model.volume * 100).rounded())) percent",
        onChange: { model.setVolume($0) },
        onEnd: { model.setVolume($0, final: true) }
      )
      .frame(width: 112)
    }
  }
}

// MARK: Pieces

/// A Phosphor light glyph from the asset catalog (`notch-<name>`), tinted
/// by the foreground style.
private struct Glyph: View {
  let name: String
  let size: CGFloat

  var body: some View {
    Image("notch-\(name)")
      .renderingMode(.template)
      .resizable()
      .interpolation(.high)
      .aspectRatio(contentMode: .fit)
      .frame(width: size, height: size)
  }
}

private struct Artwork: View {
  let image: NSImage?
  let size: CGFloat
  let radius: CGFloat

  var body: some View {
    ZStack {
      RoundedRectangle(cornerRadius: radius, style: .continuous).fill(StudioStyle.placeholder)
      if let image = image {
        Image(nsImage: image)
          .resizable()
          .interpolation(.high)
          .aspectRatio(contentMode: .fill)
      } else {
        Glyph(name: "music-note", size: size * 0.45).foregroundColor(StudioStyle.muted)
      }
    }
    .frame(width: size, height: size)
    .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    .accessibilityHidden(true)
  }
}

/// An icon-only button: a 32 pt target (desktop compact), hover fill on the
/// interactive surface, a dot under the glyph when it is on, so state does
/// not rest on colour alone.
private struct NotchIconButton: View {
  let icon: String
  let label: String
  var selected = false
  var enabled = true
  var size: CGFloat = 16
  let action: () -> Void
  @State private var hover = false

  init(
    icon: String, label: String, selected: Bool = false, enabled: Bool = true, size: CGFloat = 16,
    action: @escaping () -> Void
  ) {
    self.icon = icon
    self.label = label
    self.selected = selected
    self.enabled = enabled
    self.size = size
    self.action = action
  }

  var body: some View {
    Button(action: action) {
      ZStack(alignment: .bottom) {
        Glyph(name: icon, size: size)
          .foregroundColor(
            !enabled ? StudioStyle.muted.opacity(0.5)
              : (selected || hover ? StudioStyle.foreground : StudioStyle.secondary))
          .frame(width: 32, height: 32)
        if selected {
          Circle().fill(StudioStyle.foreground).frame(width: 3, height: 3).offset(y: -3)
        }
      }
      .background(
        RoundedRectangle(cornerRadius: StudioStyle.radiusCompact, style: .continuous)
          .fill(hover && enabled ? StudioStyle.interactive : Color.clear))
      .contentShape(Rectangle())
    }
    .buttonStyle(PressStyle())
    .disabled(!enabled)
    .onHover { inside in
      withAnimation(StudioStyle.enter(StudioStyle.motionPress)) { hover = inside }
    }
    .help(label)
    .accessibilityLabel(label)
  }
}

private struct PressStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .opacity(configuration.isPressed ? 0.7 : 1)
      .animation(StudioStyle.enter(StudioStyle.motionPress), value: configuration.isPressed)
  }
}

/// A 4 pt track with a thumb on hover or drag. Adjustable with VoiceOver.
private struct NotchSlider: View {
  let value: Double
  let label: String
  let valueText: String
  let onChange: (Double) -> Void
  let onEnd: (Double) -> Void
  @State private var hover = false
  @State private var dragging = false
  @Environment(\.isEnabled) private var enabled

  var body: some View {
    GeometryReader { geometry in
      let width = max(1, geometry.size.width)
      let fraction = max(0, min(1, value))
      ZStack(alignment: .leading) {
        Capsule().fill(StudioStyle.interactiveHigh).frame(height: 4)
        Capsule().fill(StudioStyle.foreground).frame(width: width * fraction, height: 4)
        if (hover || dragging) && enabled {
          Circle()
            .fill(StudioStyle.foreground)
            .frame(width: 12, height: 12)
            .offset(x: width * fraction - 6)
        }
      }
      .frame(maxHeight: .infinity)
      .contentShape(Rectangle())
      .gesture(
        DragGesture(minimumDistance: 0)
          .onChanged { drag in
            dragging = true
            onChange(max(0, min(1, drag.location.x / width)))
          }
          .onEnded { drag in
            dragging = false
            onEnd(max(0, min(1, drag.location.x / width)))
          }
      )
    }
    .frame(height: 16)
    .onHover { hover = $0 }
    .accessibilityElement()
    .accessibilityLabel(label)
    .accessibilityValue(valueText)
    .accessibilityAdjustableAction { direction in
      let step = 0.05
      let next = direction == .increment ? value + step : value - step
      onEnd(max(0, min(1, next)))
    }
  }
}

import SwiftUI

// MARK: - Ambient Liquid Aurora Backdrop (Zero-Overhead GPU Edition)
// Uses smooth state-driven RadialGradients instead of a per-frame TimelineView so macOS
// Liquid Glass (.glassEffect) never re-blurs the entire window 30 times per second.

public struct LiquidAmbientBackdrop: View {
    @Environment(\.colorScheme) private var colorScheme
    public var isRecording: Bool

    public init(isRecording: Bool = false) {
        self.isRecording = isRecording
    }

    public var body: some View {
        let dark = (colorScheme == .dark)
        let baseAlpha = dark ? 0.28 : 0.36
        let boost = isRecording ? 0.14 : 0.0

        ZStack {
            (dark
                ? Color(red: 0.065, green: 0.065, blue: 0.105)
                : Color(red: 0.955, green: 0.955, blue: 0.988))
                .opacity(0.82)

            RadialGradient(
                colors: [
                    GlassTokens.auraLilac.opacity(baseAlpha + boost * 0.6),
                    GlassTokens.auraLilac.opacity(0.0)
                ],
                center: isRecording ? UnitPoint(x: 0.28, y: 0.24) : UnitPoint(x: 0.18, y: 0.16),
                startRadius: 12,
                endRadius: 480
            )

            RadialGradient(
                colors: [
                    (isRecording ? GlassTokens.auraRoseDeep : GlassTokens.auraRose)
                        .opacity(baseAlpha * 0.9 + boost),
                    Color.clear
                ],
                center: isRecording ? UnitPoint(x: 0.72, y: 0.72) : UnitPoint(x: 0.82, y: 0.80),
                startRadius: 12,
                endRadius: 500
            )

            RadialGradient(
                colors: [
                    GlassTokens.auraIce.opacity(baseAlpha * 0.85 + boost * 0.5),
                    Color.clear
                ],
                center: isRecording ? UnitPoint(x: 0.52, y: 0.38) : UnitPoint(x: 0.60, y: 0.26),
                startRadius: 10,
                endRadius: 420
            )
        }
        .drawingGroup()
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.85), value: isRecording)
    }
}

// MARK: - Lightweight Reactive Liquid Wave Strip (Zero TimelineView)

public struct LiquidVoiceWaveRibbon: View {
    public var audioLevel: Double
    public var isSpeaking: Bool
    public var height: CGFloat

    private static let weights: [Double] = [0.32, 0.55, 0.78, 0.92, 1.0, 0.88, 0.96, 0.74, 0.86, 0.62, 0.48, 0.30]

    public init(audioLevel: Double, isSpeaking: Bool, height: CGFloat = 20) {
        self.audioLevel = audioLevel
        self.isSpeaking = isSpeaking
        self.height = height
    }

    public var body: some View {
        let clamped = max(0.0, min(1.0, audioLevel))
        HStack(spacing: 4) {
            ForEach(Array(Self.weights.enumerated()), id: \.offset) { idx, w in
                let barFrac = isSpeaking
                    ? max(0.18, min(1.0, (0.22 + clamped * 0.88) * w))
                    : (0.18 + 0.10 * w)
                let color: Color = idx < 4 ? GlassTokens.auraIce : (idx < 8 ? GlassTokens.auraLilac : GlassTokens.auraRose)
                Capsule()
                    .fill(color.opacity(isSpeaking ? 0.92 : 0.55))
                    .frame(width: 3.5, height: max(4, height * CGFloat(barFrac)))
            }
        }
        .frame(height: height)
        .animation(.spring(response: 0.16, dampingFraction: 0.72), value: clamped)
    }
}

// MARK: - Modular Liquid Glass Surface Card (GPU-Friendly)

public struct GlassSurfaceCard<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    private let cornerRadius: CGFloat
    private let padding: CGFloat
    private let tint: Color?
    private let interactive: Bool
    private let isGlowing: Bool
    private let content: Content

    public init(
        cornerRadius: CGFloat = GlassTokens.radiusLG,
        padding: CGFloat = GlassTokens.spaceMD,
        tint: Color? = nil,
        interactive: Bool = false,
        isGlowing: Bool = false,
        @ViewBuilder content: () -> Content
    ) {
        self.cornerRadius = cornerRadius
        self.padding = padding
        self.tint = tint
        self.interactive = interactive
        self.isGlowing = isGlowing
        self.content = content()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .padding(padding)
            .background {
                ZStack {
                    shape.fill(
                        colorScheme == .dark
                            ? Color.white.opacity(0.035)
                            : Color.white.opacity(0.32)
                    )
                    if let tint {
                        shape.fill(tint.opacity(colorScheme == .dark ? 0.12 : 0.14))
                    }
                    LinearGradient(
                        colors: [
                            Color.white.opacity(colorScheme == .dark ? 0.10 : 0.36),
                            Color.clear
                        ],
                        startPoint: .top,
                        endPoint: .center
                    )
                    .clipShape(shape)
                }
            }
            .glassEffect(
                interactive
                    ? (tint.map { .regular.tint($0.opacity(0.16)).interactive() } ?? .regular.interactive())
                    : (tint.map { .regular.tint($0.opacity(0.12)) } ?? .regular),
                in: shape
            )
            .overlay {
                shape.strokeBorder(
                    isGlowing
                        ? GlassTokens.chromaticEdge(active: true, colorScheme: colorScheme)
                        : GlassTokens.specularRim(colorScheme: colorScheme),
                    lineWidth: isGlowing ? 1.5 : 1.0
                )
            }
            .shadow(
                color: isGlowing
                    ? GlassTokens.auraLilac.opacity(colorScheme == .dark ? 0.22 : 0.16)
                    : Color.black.opacity(colorScheme == .dark ? 0.26 : 0.07),
                radius: isGlowing ? 24 : 18,
                x: 0,
                y: 9
            )
            .animation(.easeInOut(duration: 0.35), value: isGlowing)
    }
}

// MARK: - Liquid Glass Pill Control

public struct GlassPillButton: View {
    @Environment(\.colorScheme) private var colorScheme
    public let title: String
    public var systemImage: String?
    public var accent: Color?
    public var isSelected: Bool
    public var action: () -> Void

    private var _isHovering = SwiftUI.State(initialValue: false)
    private var isHovering: Bool {
        get { _isHovering.wrappedValue }
        nonmutating set { _isHovering.wrappedValue = newValue }
    }

    public init(
        _ title: String,
        systemImage: String? = nil,
        accent: Color? = nil,
        isSelected: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.accent = accent
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(isSelected ? (accent ?? GlassTokens.auraLilacDeep) : .secondary)
                }
                Text(title)
                    .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium, design: .rounded))
                    .lineLimit(1)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 7)
            .foregroundStyle(isSelected ? Color.primary : Color.primary.opacity(0.84))
            .background {
                if isSelected {
                    Capsule().fill((accent ?? GlassTokens.auraLilac).opacity(colorScheme == .dark ? 0.24 : 0.26))
                } else if isHovering {
                    Capsule().fill(Color.white.opacity(colorScheme == .dark ? 0.10 : 0.28))
                }
            }
            .glassEffect(.regular.interactive(), in: .capsule)
            .overlay {
                Capsule().strokeBorder(
                    isSelected
                        ? GlassTokens.chromaticEdge(active: true, colorScheme: colorScheme)
                        : GlassTokens.specularRim(colorScheme: colorScheme, intensity: isHovering ? 1.2 : 0.85),
                    lineWidth: isSelected ? 1.15 : 1.0
                )
            }
            .scaleEffect(isHovering ? 1.025 : 1.0)
            .animation(.spring(response: 0.24, dampingFraction: 0.76), value: isHovering)
            .animation(.spring(response: 0.30, dampingFraction: 0.78), value: isSelected)
        }
        .buttonStyle(LiquidPressStyle())
        .onHover { isHovering = $0 }
    }
}

// MARK: - Iconly-Inspired Glass Icon Button

public struct GlassIconButton: View {
    @Environment(\.colorScheme) private var colorScheme
    public let systemImage: String
    public var size: CGFloat
    public var accent: Color?
    public var isActive: Bool
    public var helpText: String
    public var action: () -> Void

    private var _isHovering = SwiftUI.State(initialValue: false)
    private var isHovering: Bool {
        get { _isHovering.wrappedValue }
        nonmutating set { _isHovering.wrappedValue = newValue }
    }

    public init(
        systemImage: String,
        size: CGFloat = 36,
        accent: Color? = nil,
        isActive: Bool = false,
        help: String = "",
        action: @escaping () -> Void
    ) {
        self.systemImage = systemImage
        self.size = size
        self.accent = accent
        self.isActive = isActive
        self.helpText = help
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            ZStack {
                if isActive {
                    Circle().fill((accent ?? GlassTokens.auraLilac).opacity(colorScheme == .dark ? 0.28 : 0.30))
                } else if isHovering {
                    Circle().fill(Color.white.opacity(colorScheme == .dark ? 0.11 : 0.30))
                }

                Image(systemName: systemImage)
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(isActive ? (accent ?? GlassTokens.auraLilacDeep) : Color.primary.opacity(0.84))
            }
            .frame(width: size, height: size)
            .glassEffect(.regular.interactive(), in: .circle)
            .overlay {
                Circle().strokeBorder(
                    isActive
                        ? GlassTokens.chromaticEdge(active: true, colorScheme: colorScheme)
                        : GlassTokens.specularRim(colorScheme: colorScheme, intensity: isHovering ? 1.2 : 0.9),
                    lineWidth: isActive ? 1.15 : 1.0
                )
            }
            .scaleEffect(isHovering ? 1.05 : 1.0)
            .animation(.spring(response: 0.24, dampingFraction: 0.74), value: isHovering)
            .animation(.spring(response: 0.30, dampingFraction: 0.76), value: isActive)
        }
        .buttonStyle(LiquidPressStyle())
        .onHover { isHovering = $0 }
        .help(helpText)
    }
}

// MARK: - Liquid Glass Status Badge

public struct GlassStatusBadge: View {
    @Environment(\.colorScheme) private var colorScheme
    public let text: String
    public let dotColor: Color
    public var pulse: Bool

    private var _pulsing = SwiftUI.State(initialValue: false)
    private var pulsing: Bool {
        get { _pulsing.wrappedValue }
        nonmutating set { _pulsing.wrappedValue = newValue }
    }

    public init(_ text: String, dotColor: Color, pulse: Bool = false) {
        self.text = text
        self.dotColor = dotColor
        self.pulse = pulse
    }

    public var body: some View {
        HStack(spacing: 6) {
            ZStack {
                if pulse {
                    Circle()
                        .fill(dotColor.opacity(0.45))
                        .frame(width: 13, height: 13)
                        .scaleEffect(pulsing ? 1.5 : 0.8)
                        .opacity(pulsing ? 0.0 : 0.85)
                }
                Circle()
                    .fill(dotColor)
                    .frame(width: 7, height: 7)
            }
            Text(text)
                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.primary.opacity(0.88))
                .monospacedDigit()
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 5)
        .glassEffect(.regular, in: .capsule)
        .overlay {
            Capsule().strokeBorder(GlassTokens.specularRim(colorScheme: colorScheme, intensity: 0.8), lineWidth: 0.9)
        }
        .onAppear {
            guard pulse else { return }
            withAnimation(.easeInOut(duration: 1.25).repeatForever(autoreverses: false)) {
                pulsing = true
            }
        }
        .onChange(of: pulse) { _, newValue in
            if newValue {
                pulsing = false
                withAnimation(.easeInOut(duration: 1.25).repeatForever(autoreverses: false)) {
                    pulsing = true
                }
            } else {
                pulsing = false
            }
        }
    }
}

// MARK: - Tactile Liquid Press ButtonStyle

public struct LiquidPressStyle: ButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .brightness(configuration.isPressed ? 0.05 : 0.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.68), value: configuration.isPressed)
    }
}

// MARK: - Liquid Circular Progress Ring (for Model Downloads)

public struct LiquidProgressRing: View {
    public let progress: Double
    public var lineWidth: CGFloat = 3.2
    public var size: CGFloat = 28

    public init(progress: Double, lineWidth: CGFloat = 3.2, size: CGFloat = 28) {
        self.progress = progress
        self.lineWidth = lineWidth
        self.size = size
    }

    public var body: some View {
        ZStack {
            Circle()
                .stroke(Color.primary.opacity(0.12), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.04, min(progress, 1.0)))
                .stroke(
                    AngularGradient(
                        colors: [GlassTokens.auraIce, GlassTokens.auraLilac, GlassTokens.auraRose, GlassTokens.auraIce],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.2), value: progress)
        }
        .frame(width: size, height: size)
    }
}

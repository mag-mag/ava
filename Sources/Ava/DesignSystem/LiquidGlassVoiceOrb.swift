import SwiftUI

// MARK: - Liquid Glass Voice Orb (Ultra-Fast Native macOS Edition)
// Zero idle CPU burn: no continuous AngularGradient/RadialGradient re-rasterization!
// Silky spring transitions on hover, press, recording state, and throttled voice energy.

public enum VoiceOrbState: Equatable {
    case idle
    case listening
    case speaking
    case refining
    case completed
}

public struct LiquidGlassVoiceOrb: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let state: VoiceOrbState
    public let audioLevel: Double
    public var diameter: CGFloat
    public let action: () -> Void

    private var _isHovering = SwiftUI.State(initialValue: false)
    private var isHovering: Bool {
        get { _isHovering.wrappedValue }
        nonmutating set { _isHovering.wrappedValue = newValue }
    }
    private var _rippleExpand = SwiftUI.State(initialValue: false)
    private var rippleExpand: Bool {
        get { _rippleExpand.wrappedValue }
        nonmutating set { _rippleExpand.wrappedValue = newValue }
    }

    public init(
        state: VoiceOrbState,
        audioLevel: Double = 0,
        diameter: CGFloat = 86,
        action: @escaping () -> Void
    ) {
        self.state = state
        self.audioLevel = audioLevel
        self.diameter = diameter
        self.action = action
    }

    public var body: some View {
        let level = max(0.0, min(1.0, audioLevel))
        let orbScale: CGFloat = {
            switch state {
            case .idle: return isHovering ? 1.055 : 1.0
            case .listening: return isHovering ? 1.045 : 1.02
            case .speaking: return 1.03 + CGFloat(level) * 0.10
            case .refining: return 1.02
            case .completed: return 1.07
            }
        }()

        Button(action: action) {
            ZStack {
                // 1. Static/state-driven soft pastel outer halo (rendered once, scaled cleanly on GPU)
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                activePrimaryColor.opacity(0.45),
                                activeSecondaryColor.opacity(0.18),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: diameter * 0.28,
                            endRadius: diameter * 0.76
                        )
                    )
                    .frame(width: diameter * 1.52, height: diameter * 1.52)
                    .scaleEffect(isHovering || state == .speaking ? (1.06 + CGFloat(level) * 0.12) : 0.96)
                    .opacity(state == .speaking ? 1.0 : (isHovering ? 0.92 : 0.72))

                // 2. Single lightweight acoustic ripple ring (ONLY active while listening/speaking)
                if (state == .listening || state == .speaking) && !reduceMotion {
                    Circle()
                        .stroke(activePrimaryColor.opacity(0.65), lineWidth: 1.5)
                        .frame(width: diameter, height: diameter)
                        .scaleEffect(rippleExpand ? 1.46 : 1.02)
                        .opacity(rippleExpand ? 0.0 : (state == .speaking ? 0.65 : 0.35))
                }

                // 3. Convex Liquid Glass Lens Sphere
                ZStack {
                    // Rich multi-stop pastel liquid gradient
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [
                                    activePrimaryColor.opacity(colorScheme == .dark ? 0.68 : 0.56),
                                    activeSecondaryColor.opacity(colorScheme == .dark ? 0.58 : 0.48),
                                    GlassTokens.auraIce.opacity(colorScheme == .dark ? 0.52 : 0.45)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )

                    // Subtle rose-pearl internal glow
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    GlassTokens.auraPearl.opacity(colorScheme == .dark ? 0.35 : 0.58),
                                    GlassTokens.auraRose.opacity(0.26),
                                    Color.clear
                                ],
                                center: UnitPoint(x: 0.30, y: 0.28),
                                startRadius: 2,
                                endRadius: diameter * 0.58
                            )
                        )

                    // Native macOS Liquid Glass refraction lens
                    Circle()
                        .fill(.clear)
                        .glassEffect(.clear.interactive(), in: .circle)

                    // Glossy top convex glass dome specular arc
                    Ellipse()
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(colorScheme == .dark ? 0.68 : 0.92),
                                    Color.white.opacity(0.0)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: diameter * 0.56, height: diameter * 0.26)
                        .offset(y: -diameter * 0.27)

                    // Crisp chromatic liquid rim border
                    Circle()
                        .strokeBorder(
                            LinearGradient(
                                stops: [
                                    .init(color: .white.opacity(colorScheme == .dark ? 0.78 : 0.96), location: 0.0),
                                    .init(color: activePrimaryColor.opacity(0.62), location: 0.38),
                                    .init(color: activeSecondaryColor.opacity(0.50), location: 0.74),
                                    .init(color: .white.opacity(0.55), location: 1.0)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: diameter >= 70 ? 1.5 : 1.15
                        )

                    // Center tactile symbol / reactive 5-bar waveform
                    centerSymbol(level: level)
                }
                .frame(width: diameter, height: diameter)
                .scaleEffect(orbScale)
                .shadow(
                    color: activePrimaryColor.opacity(state == .speaking ? 0.52 : (isHovering ? 0.44 : 0.26)),
                    radius: diameter * 0.26,
                    x: 0,
                    y: diameter * 0.10
                )
            }
            .frame(width: diameter * 1.48, height: diameter * 1.48)
            .contentShape(Circle().size(width: diameter * 1.25, height: diameter * 1.25))
        }
        .buttonStyle(LiquidPressStyle())
        .onHover { isHovering = $0 }
        .animation(.spring(response: 0.28, dampingFraction: 0.72), value: isHovering)
        .animation(.spring(response: 0.32, dampingFraction: 0.74), value: state)
        .animation(.spring(response: 0.16, dampingFraction: 0.72), value: level)
        .onChange(of: state) { _, newState in
            guard !reduceMotion else { return }
            if newState == .listening || newState == .speaking {
                rippleExpand = false
                withAnimation(.easeOut(duration: 1.35).repeatForever(autoreverses: false)) {
                    rippleExpand = true
                }
            } else {
                rippleExpand = false
            }
        }
        .accessibilityLabel(accessibilityLabel)
    }

    private var activePrimaryColor: Color {
        switch state {
        case .idle: return GlassTokens.auraLilac
        case .listening: return GlassTokens.auraIce
        case .speaking: return GlassTokens.auraRoseDeep
        case .refining: return GlassTokens.auraIceDeep
        case .completed: return GlassTokens.auraMint
        }
    }

    private var activeSecondaryColor: Color {
        switch state {
        case .idle: return GlassTokens.auraRose
        case .listening: return GlassTokens.auraLilac
        case .speaking: return GlassTokens.auraLilac
        case .refining: return GlassTokens.auraLilac
        case .completed: return GlassTokens.auraIce
        }
    }

    private static let barMultipliers: [Double] = [0.46, 0.78, 1.0, 0.74, 0.44]

    @ViewBuilder
    private func centerSymbol(level: Double) -> some View {
        switch state {
        case .idle:
            Image(systemName: "mic.fill")
                .font(.system(size: diameter * 0.31, weight: .semibold))
                .foregroundStyle(Color.white)
                .scaleEffect(isHovering ? 1.08 : 1.0)
                .transition(.scale(scale: 0.7).combined(with: .opacity))

        case .listening, .speaking:
            HStack(spacing: max(2.6, diameter * 0.044)) {
                ForEach(0..<5, id: \.self) { i in
                    let mult = Self.barMultipliers[i]
                    let frac = state == .speaking
                        ? max(0.22, min(1.0, (0.26 + level * 0.85) * mult))
                        : (0.22 + 0.10 * mult)
                    Capsule()
                        .fill(Color.white.opacity(0.96))
                        .frame(
                            width: max(3.0, diameter * 0.052),
                            height: max(5.5, diameter * 0.46 * CGFloat(frac))
                        )
                }
            }
            .transition(.scale(scale: 0.7).combined(with: .opacity))

        case .refining:
            Image(systemName: "sparkles")
                .font(.system(size: diameter * 0.31, weight: .semibold))
                .foregroundStyle(Color.white)
                .symbolEffect(.pulse.wholeSymbol)
                .transition(.scale(scale: 0.7).combined(with: .opacity))

        case .completed:
            Image(systemName: "checkmark")
                .font(.system(size: diameter * 0.32, weight: .bold))
                .foregroundStyle(Color.white)
                .transition(.scale(scale: 0.5).combined(with: .opacity))
        }
    }

    private var accessibilityLabel: String {
        switch state {
        case .idle: return "Start Dictation"
        case .listening, .speaking: return "Stop Dictation"
        case .refining: return "Refining Transcript"
        case .completed: return "Dictation Complete"
        }
    }
}

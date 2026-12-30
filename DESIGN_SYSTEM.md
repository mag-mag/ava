# Ava — Liquid Glass Design System

A native macOS (macOS 26+ / Tahoe+) design system crafted for **Ava**, an on-device multilingual voice-to-text studio powered by Telegram's **TinyASR**.

## 1. Visual Philosophy & Inspiration

Ava synthesizes two complementary expressions of **Liquid Glass**:

1. **Calm Motion & Luminescent Voice Presence** (*inspired by Lukas Horak — "Voice AI Assistant: Liquid Glass Button"*):
   - Voice technology should feel serene, organic, and human rather than clinical or loud.
   - The primary **Liquid Glass Voice Orb** acts as the emotional focal point: a convex translucent glass lens housing a soft, breathing iridescent aurora (pearl white, rose quartz, soft lilac, ice cyan) that expands gently with microphone energy instead of flashing harsh red bars.
   - Motion follows damped, fluid spring curves (`response: 0.45, dampingFraction: 0.78`) and continuous phase-driven caustics so idle, listening, refining (second-pass), and completed states morph seamlessly.

2. **Tactile Modular Glass Surfaces** (*inspired by Iconly Pro / Piqo Studio — "UI Components"*):
   - Every control—segmented pickers, language pills, floating HUD bars, model cards, icon chips, and action docks—sits on a clear optical elevation ladder.
   - Surfaces combine Apple's native SwiftUI Liquid Glass (`.glassEffect`, `GlassEffectContainer`) with crafted optical detailing: a crisp 1pt top-leading specular rim highlight, ultra-subtle chromatic edge sheen, soft ambient drop shadows, and generous continuous (`squircle`) corner radii.

---

## 2. Color & Light Tokens

Ava adapts fluidly to both **macOS Light** and **macOS Dark** appearances while keeping an ethereal translucent canvas.

### Ambient Aura & Orb Palette (Voice Energy)
| Token | Light Mode | Dark Mode | Role |
|---|---|---|---|
| `auraPearl` | `#FFFDFC` | `#F5F3FF` | Specular core highlight & inner glass reflection |
| `auraRose` | `#F9B8D0` | `#F472B6` | Warm voice presence & active listening bloom |
| `auraLilac` | `#C8B6FF` | `#A78BFA` | Primary AI / calm ambient idle glow |
| `auraIce` | `#A8E6FF` | `#67E8F9` | Real-time streaming / VAD speech detected accent |
| `auraMint` | `#A7F3D0` | `#34D399` | Second-pass complete / copied confirmation |
| `auraAmber` | `#FDE68A` | `#FBBF24` | Model downloading / language auto-detecting |

### Glass Surfaces & Optical Elevation
| Level | Name | Material Backing | Rim Specular | Corner Radius | Usage |
|---|---|---|---|---|---|
| **L0** | Ambient Canvas | Translucent window backdrop + subtle drifting radial mesh (4–8% opacity) | None | Window | Main Studio background |
| **L1** | Frosted Panel | `.glassEffect(.regular)` + 4% white sheen | 1pt top-leading `white 38% → 6%` | `24pt` continuous | Transcript canvas, sidebars |
| **L2** | Floating Dock / Card | `.glassEffect(.regular.interactive())` | 1pt `white 55% → 12%` + subtle lilac/ice tint | `20pt` / `.capsule` | Model cards, bottom dock, floating HUD |
| **L3** | Interactive Pill / Chip | `.glassEffect(.regular.interactive(), in: .capsule)` | 1pt crisp top arc `white 70% → 15%` | `.capsule` | Language selector, segmented control, icon buttons |
| **L4** | Liquid Voice Orb | Custom multi-layer optical dome + `.glassEffect(.clear.interactive(), in: .circle)` | Dual specular arc + inner caustic ring | `.circle` | Primary record / dictate button |

### Text & Ink Hierarchy (High Legibility on Glass)
| Token | Usage | Opacity / Style |
|---|---|---|
| `inkPrimary` | Committed transcript words, headings, primary labels | `Color.primary` (100%) |
| `inkLiveOpen` | Open sentence currently stabilizing in streaming pass | `Color.primary.opacity(0.78)` with subtle lilac tint |
| `inkLiveTail` | Tentative real-time tail words before end-of-turn | `Color.secondary.opacity(0.68)` |
| `inkSecondary` | Timestamps, model sizes, RTF badges, metadata | `Color.secondary` |
| `inkMuted` | Placeholders, empty-state hints, dividers | `Color.primary.opacity(0.36)` |

---

## 3. Optical Glass Recipe

Every reusable surface follows a 4-layer optical sandwich:
1. **Refractive Backdrop**: Native macOS 26+ `.glassEffect(...)` inside a shared `GlassEffectContainer` so adjacent pills and docks fuse optically when animating.
2. **Tint Veil**: Ultra-light directional tint (2–10% opacity) tuned to semantic state (idle lilac, active rose-ice, success mint).
3. **Specular Rim**: `strokeBorder` with a diagonal `LinearGradient` from top-leading bright specular (`white 0.55–0.75`) through transparent center to subtle bottom-trailing bounce light (`white 0.14`).
4. **Ambient Shadow**: Soft, wide, low-opacity colored shadow (`radius: 18–28`, `y: 8–12`, `opacity: 0.12–0.22`) — never harsh black borders.

---

## 4. Liquid Glass Voice Orb State Machine

| State | Motion | Glow Palette | Core Icon |
|---|---|---|---|
| **Idle** | Slow 4.8s calm breathing scale (`1.00 → 1.035`), gentle orbiting pearl/lilac caustic | Lilac + Pearl | Rounded microphone (`waveform` / `mic.fill`) |
| **Listening (Silence / VAD off)** | Steady gentle halo, responsive subtle ripple | Ice + Lilac | Live soft dots / gentle breathing mic |
| **Speaking (VAD active)** | Audio-reactive concentric caustic rings + fluid mesh expansion tied to smoothed RMS (60fps) | Rose Quartz + Lilac + Ice | Reactive organic 5-bar liquid waveform |
| **Refining (Second-pass / File)** | Smooth orbital shimmer arc around glass rim | Ice + Pearl + Mint | Rotating liquid shimmer / sparkles |
| **Done / Copied** | Soft outward glass ripple + mint specular pulse (650ms) | Mint + Pearl | Checkmark morph |

---

## 5. Typography & Bilingual RTL/LTR System

Ava is built first-class for **Persian (فارسی)**, **English**, and **75 TinyASR languages**:

- **UI Chrome**: System SF Pro Rounded / SF Pro Text for crisp native macOS legibility.
- **Transcript Canvas**: Generous reading scale (`17pt–19pt`, line spacing `8pt`) with automatic **per-paragraph directional detection**:
  - Persian / Arabic / Hebrew / Urdu / Sorani automatically render **Right-to-Left (RTL)** with proper ZWNJ (نیم‌فاصله) preservation from TinyASR's Persian v2 (`fa.tzf`) model.
  - English and Latin/Cyrillic/CJK languages render **Left-to-Right (LTR)**.
  - Mixed Persian + English code-switching sentences preserve natural Unicode BiDi ordering.
- **Numeric Metadata**: `.monospacedDigit()` for timers (`00:14.2`), speed multipliers (`148× RT`), word counts, and download percentages.

---

## 6. Component Inventory

1. **`LiquidGlassVoiceOrb`** — Hero interactive voice button (sizes: `compact 44pt` for HUD, `medium 64pt` for Menu Bar, `hero 88pt` for Studio).
2. **`GlassSurfaceCard`** — Modular frosted container with specular rim and continuous corner radius.
3. **`GlassPillControl`** — Interactive pill button with icon, label, optional live status dot, and hover sheen.
4. **`GlassSegmentedPicker`** — Sliding liquid-glass indicator capsule using `matchedGeometryEffect` / `glassEffectID`.
5. **`GlassIconButton`** — Circular/squircle 32pt–38pt toolbar button inspired by Iconly Pro soft-curved icons.
6. **`GlassTranscriptCanvas`** — Word-level interactive transcript viewer distinguishing committed words, live open words, tentative tail words, paragraph breaks (`tinypar`), and clickable word timestamps.
7. **`FloatingDictationHUD`** — Non-activating, always-on-top borderless Liquid Glass capsule hovering near the bottom of the screen for instant global dictation (`⌥Space`) into any macOS app.
8. **`StudioSidebarItem`** & **`ModelDownloadCard`** — Compact glass list rows with circular liquid progress rings and language capability pills.

---

## 7. Motion & Interaction Principles

- **Calm First**: No jarring flashes, hard snaps, or robotic meters. Microphone levels are exponentially smoothed (`attack: 0.32, release: 0.14`).
- **Tactile Glass Press**: Subtle `0.95` scale compression + momentary specular brightness boost on press.
- **Reduced Motion**: Honors `@Environment(\.accessibilityReduceMotion)` by freezing orbital caustic rotation and using cross-fade opacity transitions.

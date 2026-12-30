# Ava (آوا) — Native macOS Liquid Glass Speech-to-Text Studio

A native macOS 26+ (Apple Silicon) voice-to-text application built with **SwiftUI Liquid Glass** and powered on-device by Telegram's [**tinyasr**](https://github.com/dkaraush/tinyasr) (`libtinyasr.a` + `tinylid` + `Silero VAD` + `TinyPar`).

![Ava — Native macOS Liquid Glass Speech-to-Text Studio](assets/preview.png)

<p align="center">
  <a href="https://github.com/mag-mag/ava/releases/download/v1.0.0/Ava-1.0.0.dmg">
    <strong>⬇️ Download Ava v1.0.0 (.dmg)</strong>
  </a>
  <br />
  <sub>macOS 26+ (Apple Silicon) · Includes Persian &amp; English models by default (77 MB)</sub>
</p>

## Highlights

- **100% On-Device & Offline** — Zero cloud APIs, powered by Telegram's INT4 quantized TinyASR models (~30–38 MiB each) running at up to **~155× realtime** on Apple Silicon Performance cores via GCD (`dispatch_apply_f`).
- **First-Class Persian (فارسی v2) + English + 75 Languages** — Includes `fa.tzf` (ZWNJ-preserving, colloquial Neyshekar, native English code-switching), `en-ru-uk.tzf`, automatic spoken language detection (`tinylid`), Silero VAD, and automatic paragraphing (`tinypar`).
- **Liquid Glass Design** — Synthesizes Apple's native macOS Liquid Glass (`.glassEffect`, `GlassEffectContainer`) with a calm, audio-reactive convex **Liquid Glass Voice Orb** and layered frosted controls.
- **Three Seamless Workflows**:
  1. **Floating Liquid Glass HUD (`⌥ Space`)** — Non-activating floating capsule accessible from any macOS app with live streaming captions and automatic insertion into the active text field.
  2. **Studio Window** — Live dictation, drag-and-drop audio/video file transcription (`.m4a`, `.mp3`, `.wav`, `.mp4`, `.mov`), searchable history, word timestamps, and `.txt` / `.md` / `.srt` export.
  3. **Menu Bar Control Center** — One-click quick dictation, language switcher, and recent transcripts.

## Building from Source

```bash
# 1. Build native libtinyasr.a from Vendor/tinyasr (requires Rust >= 1.85)
./scripts/build-tinyasr.sh

# 2. Download default models (fa.tzf, en-ru-uk.tzf, silero_vad.onnx, tinylid.bin, tinypar.tpar)
./scripts/download-models.sh

# 3. Compile & package native Ava.app
./scripts/bundle-app.sh

# 4. Launch
open build/Ava.app
```

## License & Attribution

- Powered by [**tinyasr**](https://github.com/dkaraush/tinyasr) (`GPL-3.0-or-later`) and **TelegramMessenger/TinyASR** models.
- Voice Activity Detection uses **Silero VAD** (`MIT`).

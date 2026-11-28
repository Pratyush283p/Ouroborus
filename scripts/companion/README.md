# Ouroborus Companion AI (Project Ava / Hitodama)

A Humanoid Agentic Desktop Companion subsystem engineered for the **Ouroborus Shell** on Arch / Hyprland.

---

## 1. Overview & Architecture

The companion operates as a multi-tier agentic companion capable of system management, visual emotion expression, desktop vision, and personality-driven companionship:

```
┌────────────────────────────────────────────────────────┐
│                   FRONTEND INTERFACES                  │
│  ┌───────────────────────┐   ┌──────────────────────┐  │
│  │   companion_view.qml  │   │ companion_orb.html   │  │
│  │  (Quickshell Overlay) │   │ companion_avatar.html│  │
│  └───────────┬───────────┘   └──────────┬───────────┘  │
└──────────────┼──────────────────────────┼──────────────┘
               │ (Process / QML IPC)      │ (Web / Events)
               ▼                          ▼
┌────────────────────────────────────────────────────────┐
│            AGENTIC DAEMON (companion_daemon.py)        │
│  - Gemini 2.0 / Offline LLM Dispatcher                 │
│  - Hyprland Window Manager (`hyprctl`)                 │
│  - Screen Vision Snapshotter (`grim`)                  │
│  - Hardware Telemetry Monitor (/proc, /sys)            │
│  - Socket Server (`/tmp/ouroborus_companion.sock`)     │
└──────────────────────────┬─────────────────────────────┘
                           │
                           ▼
┌────────────────────────────────────────────────────────┐
│         PERSONALITY ENGINE (personality_engine.py)     │
│  - Persona: Loyal British Butler / Cyber Maid (Ava)    │
│  - Emotional Matrix: Mood, Energy, Affection, Stress   │
│  - Memory Log & Relationship Growth                    │
│  - State File: ~/.config/caelestia/companion_state.json│
└────────────────────────────────────────────────────────┘
```

---

## 2. Directory Contents

| File | Purpose |
| :--- | :--- |
| `personality_engine.py` | Calculates emotional vectors, memory consolidation, and builds strict system prompts. |
| `companion_daemon.py` | Executes agentic tools (telemetry, Hyprland window actions, screen capture, media controls) and LLM inference. |
| `voice_engine.py` | Synthesizes spoken voice via `espeak-ng` / `piper-tts` and computes real-time phoneme viseme timelines. |
| `companion_orb.html` | 3D Holographic Gyroscope Orb (Hitodama mode) rendered in HTML5 2D/3D Canvas (Zero CDN dependencies). |
| `companion_avatar.html` | 3D Anime Humanoid Avatar bust with natural eye blinks, breathing, viseme lip-sync, and VRM/GLTF model loader. |
| `companion_view.qml` | Standalone Quickshell LayerSurface HUD window for desktop chat, telemetry bars, and orb rendering. |
| `CompanionSettings.qml` | Isolated Nexus settings page component ready for future integration. |
| `companion_cli.sh` | Command-line management script (`start`, `stop`, `chat`, `speak`, `orb`, `avatar`, `view`, `test`). |
| `test_companion.py` | Automated unit test suite covering personality, voice visemes, agentic tools, and daemon schema. |

---

## 3. Emotional Matrix Engine

Ava does not behave like a generic chatbot. Her behavior follows an emotional and loyalty state curve:

- **Loyalty (0 - 100)**: Increases with daily interactions and task delegation. Higher loyalty unlocks proactive butler actions (auto-closing dead windows, notifying about high memory or temperature).
- **Affection (0 - 100)**: Softens her tone from strict formal etiquette to warmth and subtle maid devotion.
- **Energy (0 - 100)**: Depletes over heavy processing; regains energy during user idle periods.
- **Stress (0 - 100)**: Spikes when hardware thermals exceed 85°C or CPU exceeds 90% load.
- **Moods**: `neutral`, `attentive`, `happy`, `smug`, `flustered`, `focused`, `thoughtful`, `annoyed`.

---

## 4. Autonomous Agentic Tools

Ava can directly interact with your Hyprland environment through structured tool calls:

1. **System Telemetry**:
   - Reads RAM usage, CPU load, battery percentage, and thermals.
2. **Hyprland Window Dispatch**:
   - Executes commands such as `dispatch workspace 2`, `dispatch closewindow`, `dispatch togglefloating`.
3. **Screen Vision**:
   - Takes a silent screenshot via `grim` to `/tmp/companion_screen.jpg` and analyzes active IDEs, games, or errors.
4. **Web Search**:
   - Queries real-time information and documentation.

---

## 5. CLI Usage & Testing

You can interact with and test all features immediately without modifying the running shell:

```bash
# Make CLI executable
chmod +x scripts/companion/companion_cli.sh

# Check companion diagnostics
./scripts/companion/companion_cli.sh test

# Check current emotional state & loyalty
./scripts/companion/companion_cli.sh status

# Chat or command Ava
./scripts/companion/companion_cli.sh chat "Ava, please check my CPU thermals."
./scripts/companion/companion_cli.sh chat "Focus workspace 1"

# Launch 3D Holographic Gyroscope Orb
./scripts/companion/companion_cli.sh orb

# Launch 3D Anime Avatar Viewport
./scripts/companion/companion_cli.sh avatar

# Launch Standalone Quickshell HUD Overlay
./scripts/companion/companion_cli.sh view
```

---

## 6. API Key Setup

By default, Ava operates with built-in rule heuristics and intelligent offline fallback responses. To connect real-time Gemini AI capabilities:

```bash
export GEMINI_API_KEY="your-gemini-api-key"
```

Ava will automatically recognize the environment variable and use Google's Gemini models for conversational reasoning and autonomous tool calling.

---

## 7. Connecting to Active Shell (Future Step)

When ready to wire the companion into the active Ouroborus shell:
1. Add an entry into `shell.qml`:
   ```qml
   Scope {
       Loader {
           source: "scripts/companion/companion_view.qml"
           active: true
       }
   }
   ```
2. Bind a Hyprland toggle shortcut in `~/.config/hypr/hyprland.conf`:
   ```conf
   bind = $mainMod ALT, A, exec, ~/.local/share/caelestia-shell/scripts/companion/companion_cli.sh view
   ```

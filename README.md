# Stillmax Launcher

**Stillmax** is a privacy-first, glassmorphic Android home launcher built with **Flutter + Riverpod + native Android APIs**. Version `0.1.15+15` (`pro-features` branch) upgrades it from a minimal launcher into a daily-driver power tool with live notification actions, geometric gesture launching, an instant command palette, adaptive Liquid Glass UI, and a dual-persona hardened app vault.

---

## What Makes Stillmax Unique

- **Action Ghost Strip (Zero-UI Notifications):** Extracts ephemeral OTP copy chips (contextual detection, 60-second TTL, `ClipDescription.EXTRA_IS_SENSITIVE` + auto-clearing clipboard) and inline `RemoteInput` quick-reply / `PendingIntent` action chips directly under the clock. Processed strictly in RAM—never logged or persisted.
- **Spatial Gesture Launcher (`$1` Unistroke Recognizer):** Pure-Dart geometric stroke recognizer (`lib/services/gesture_recognizer.dart`) with rotation/scale/translation normalization, Golden Section Search alignment, neon ink trail overlay, and a **real-time Conflict Detector** that warns when a new gesture overlaps an existing template.
- **Universal Instant Command Palette:** Upgraded swipe-up / quick-dock palette featuring subsequence fuzzy matching with highlight spans, frecency + time-of-day ranking, **Session Capsules** (co-used app clusters from sliding-window segmentation), safe recursive-descent calculator (`18% of 2400`, `2^10`, `sqrt(144)`), unit converter (`100 c to f`, `2 gb to mb`), system quick commands (`>focus`, `>studio`, `>vault`, `>wifi`, `>bt`, `>flash`), and web bangs (`!g`, `!yt`, `!gh`, `!m`).
- **Liquid Glass & Wallpaper-Adaptive Engine:** Multi-layer frosted surfaces with specular rim lighting, OLED **Ambient Aurora** backdrop (lifecycle-paused in background), off-thread native wallpaper **palette + luminance saliency extractor** for dynamic accents & clock contrast scrims, plus a **Reduced Blur** battery-saver mode.
- **Dual-Persona Black Box Vault:** Hardened **PBKDF2-HMAC-SHA256** (60,000 iterations, per-slot CSPRNG salt, isolate-offloaded, constant-time comparison) replacing legacy unsalted SHA-256, optional **Decoy Persona PIN** evaluated in constant time (both slots always run), **`BiometricPrompt`** support (framework API, zero extra deps), persistent exponential-backoff lockout, failed-attempt audit log, and **`FLAG_SECURE`** screenshot/recents protection.
- **Focus Modes & Adaptive Impulse Friction:** Cycle `All` → `Deep Work` → `Night` modes right from the glass dock, filter distraction apps, and enable opt-in **3-second Calm Pause** overlays triggered only during repeated burst opens (backed by local history + optional `UsageStatsManager`).
- **Native App Shortcuts & Performance Upgrades:** Long-press any app for native `LauncherApps.getShortcuts()`, off-main-thread `getInstalledApps()` with 128×128 WebP icon compression (replacing synchronous PNG-100 IPC), true **byte-budgeted LRU `IconCache`**, event-driven `GhostEvent` push updates (fixing the `onNotificationRemoved` badge bug), and **Open-Meteo** weather with `wttr.in` fallback.
- **Pro Studio & Portable Backup:** Dedicated control center (`ProStudioScreen`) with schema-versioned JSON backup export/import (secrets excluded by default).

---

## Architecture

```mermaid
flowchart TD
    UI["Flutter UI<br/>(HomeScreen, CommandPalette, ProStudio, GesturePad, ActionGhostBar)"]
    State["Riverpod State<br/>(proConfigProvider, accentPaletteProvider, actionGhostsProvider, appListProvider)"]
    Engines["Pure-Dart Engines<br/>($1 Recognizer, Fuzzy/Calc Search, PBKDF2 VaultSecurity, HabitEngine, LRU IconCache)"]
    Storage["Local Persistence<br/>(Isar legacy + Atomic JSON ProStore)"]
    Bridge["AppService<br/>(MethodChannel + EventChannels: app_events, home_events, ghost_events)"]
    Native["Android Native<br/>(MainActivity + StillmaxNotificationListenerService)"]
    OS["Android System APIs<br/>(LauncherApps, AppWidgetHost, MediaSession, BiometricPrompt, UsageStatsManager, Clipboard)"]

    UI --> State
    State --> Engines
    State --> Storage
    State --> Bridge
    Bridge --> Native
    Native --> OS
```

---

## Black Box Threat Model (Honest Boundaries)

- **Protects against:** Casual snooping on the launcher, screenshots/recents thumbnails (`FLAG_SECURE`), offline brute-force of stored PIN hashes (PBKDF2 + salt), timing side channels between primary and decoy PINs, and startup hidden-app flicker.
- **Does NOT replace:** Android **Private Space / Work Profile / Full-Disk Encryption**. As a non-root user-space launcher, hidden apps are removed from launcher surfaces—they can still be viewed in Android System Settings → Apps.

---

## Known Technical Debt (Next Milestone)

- **Isar 3 → Drift (SQLite + FTS5) migration:** The vendored `third_party/isar_flutter_libs` (`arm64-v8a/libisar.so`) is currently **4 KB ELF aligned (`0x1000`)**. Google Play mandates **16 KB alignment (`0x4000`)** for Android 15+ apps; migrating off abandoned Isar 3 is the top priority before Play Store publication.
- **MethodChannel → Pigeon + Kotlin modularization:** Moving the native surface out of `MainActivity.java` into Kotlin + Coroutines with type-safe Pigeon contracts.

---

## Quick Start & Verification

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
# Release build:
flutter build apk --release
```

CI (`.github/workflows/ci.yml`) runs `flutter analyze`, `flutter test`, and `flutter build apk --debug` on pushes to `main` and `pro-features`.

---

## Version

- `pubspec.yaml`: **0.1.15+15**
- Branch: **`pro-features`**

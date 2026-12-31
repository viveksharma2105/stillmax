# Stillmax — Google Play Store Listing Kit

## App Details
- **App name:** `Stillmax`
- **Package name:** `com.stillmax`
- **Category:** Personalization
- **Tags:** Launcher, Minimalist, Productivity
- **Privacy policy URL:** Host `play_store/PRIVACY_POLICY.md` via GitHub Pages or link raw URL:  
  `https://github.com/viveksharma2105/stillmax/blob/main/play_store/PRIVACY_POLICY.md` *(for Play Console, prefer GitHub Pages HTML URL for best reviewer UX)*

---

## Short Description (≤ 80 chars)
`Calm, fast Android home launcher with liquid glass, gestures, and vault.` *(72 chars)*

## Full Description
Stillmax is a fast, minimal, privacy-first Android home launcher built for calm focus and instant control.

**Highlights**
• **Ultra-smooth Home & Sidebar:** Virtualized app list with instant O(1) alphabet wave scrolling and zero-jank release performance.
• **Command Palette Search:** Fuzzy app search, built-in calculator, unit converter, `>cmd` shortcuts, and quick web bangs.
• **Adaptive Music Player Card:** Colors shift automatically with album art, with an animated wavy seekable timeline (tap or drag with pop-zoom) and rhythmic equalizer bars.
• **Clock & Weather Themes:** Double-tap to cycle 6 clock styles (Classic, Analog, Aurora, Neon Glass, Chrono Arc, Split Flip) and 4 weather widget styles.
• **Light, Dark & AMOLED Themes:** True `#000000` OLED black, Nocturnal OS dark, and crisp Material 3 light modes.
• **Focus Modes & Mindful Pause:** Hide distractions during Deep Work or Night mode with optional breathing pause friction.
• **Spatial Gestures:** Draw quick custom strokes (`/` command palette, `V` vault, `C`, etc.) using the `$1` unistroke recognizer.
• **Dual-Persona Black Box Vault:** Hide apps behind PBKDF2-HMAC-SHA256 PIN hashing, optional decoy persona, biometric unlock, persistent lockout, and `FLAG_SECURE` screen protection.
• **Action Ghost Chips:** Ephemeral in-RAM quick-reply and OTP copy chips right below your clock.
• **Local-first Privacy:** No ads, no trackers, no developer backend — all launcher data stays on your device.

---

## Play Console Data Safety Answers
- **Does your app collect or share any required user data types?**  
  - **No** for our own servers (no analytics, no ads, no backend).
  - **Optional note on Location:** Approximate/precise location is sent directly to Open-Meteo / `wttr.in` only to display local weather when the weather widget is active (not stored by the developer; users can turn the weather widget off in **Stillmax Settings**).
- **Is data encrypted in transit?** Yes (HTTPS for weather API requests).
- **Do you provide a way for users to request data deletion?** All data is local on-device; uninstalling or clearing app storage deletes it completely.

---

## Restricted Permission Justifications (Copy-Paste)
- **`QUERY_ALL_PACKAGES`:** Stillmax is an Android **Home Screen Launcher** (`CATEGORY_HOME`). Querying all installed launchable apps is its core purpose so users can browse, search, pin favourites, hide apps, and launch them.
- **`BIND_NOTIFICATION_LISTENER_SERVICE`:** Optional user-enabled feature used solely on-device to show active media playback controls/metadata, unread app dots, and ephemeral quick-reply/OTP Action Ghost chips.
- **`PACKAGE_USAGE_STATS`:** Optional user-enabled feature used strictly on-device for launch-frecency sorting and Session Capsules; no usage history leaves the device.
- **`READ_MEDIA_IMAGES` / `READ_EXTERNAL_STORAGE`:** Optional, used only when the user taps **Replace Wallpaper** to pick a photo from their gallery.
- **`ACCESS_COARSE_LOCATION` / `ACCESS_FINE_LOCATION`:** Optional, used solely to show current local weather in the header widget.

## Store Graphic Assets
- **App icon (`512×512` PNG):** `play_store/icon_512x512.png`
- **Feature graphic (`1024×500` PNG):** `play_store/feature_graphic_1024x500.png`
- **Phone screenshots:** Upload 2–8 screenshots from your `vivo V2240` (Home clock, Music card, App list/sidebar, Command Palette, Stillmax Settings light/dark, Pro Studio).

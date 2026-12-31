# Privacy Policy for Stillmax

**Last updated:** December 31, 2026  
**Developer:** Stillmax (`com.stillmax`)

Stillmax is designed as a privacy-first Android home launcher. **We do not collect, sell, rent, or transmit your personal data to our own servers or third-party ad networks.**

## Data Stored Locally on Your Device
All launcher data stays strictly on your device inside app-private storage:
- **Installed app list, favourites, hidden apps, custom names, and widget slots** (`stillmax_local_db.json`)
- **Theme, clock/weather style, focus modes, gesture bindings, and launch history** (`stillmax_pro_config.json`)
- **Black Box Vault PINs:** Stored locally only as salted **PBKDF2-HMAC-SHA256** hashes (never plain text).
- **Notifications & Media Info (RAM only):** Processed in memory via Android's `NotificationListenerService` to show Action Ghost quick actions/reply chips and the active media player card. OTP chips expire automatically from RAM after 60 seconds and are never written to disk or uploaded.

## Permissions & Why They Are Used
- **Installed Apps (`QUERY_ALL_PACKAGES`):** Core launcher functionality to display, search, categorize, and launch apps installed on your device.
- **Notification Access (`BIND_NOTIFICATION_LISTENER_SERVICE`):** Optional. Enables unread badges, Action Ghost quick-reply/OTP chips, and active media session controls.
- **Usage Access (`PACKAGE_USAGE_STATS`):** Optional. Powers local frecency ranking and Session Capsules on-device only.
- **Location (`ACCESS_COARSE_LOCATION` / `ACCESS_FINE_LOCATION`):** Optional. Used only to request local weather conditions from public weather APIs (**Open-Meteo**, with **wttr.in** fallback). Coordinates are sent directly to the weather provider solely to retrieve the forecast and are never stored on our servers.
- **Biometrics (`USE_BIOMETRIC`):** Optional. Lets you unlock the Black Box Vault using Android's system `BiometricPrompt`.
- **Photos / Media (`READ_MEDIA_IMAGES` / `READ_EXTERNAL_STORAGE`):** Optional. Lets you pick a custom wallpaper image from your gallery.
- **Camera / Flashlight (`CAMERA` / `FLASHLIGHT`), Wi-Fi, Bluetooth, Write Settings:** Used only when you invoke launcher quick toggles/commands.
- **App Widgets (`BIND_APPWIDGET`):** Lets you host Android widgets in the home header slot.
- **Internet (`INTERNET`):** Used exclusively for weather updates and opening user-initiated web search bangs (`!g`, `!yt`, etc.).

## Data Sharing & Third Parties
- No analytics SDKs, no crash-reporting trackers, and no advertising SDKs are included.
- Weather requests go directly from your device to Open-Meteo (`https://api.open-meteo.com`) or `wttr.in` (`https://wttr.in`).

## Data Deletion
You can clear all Stillmax data anytime by uninstalling the app or selecting **Settings → Apps → Stillmax → Storage → Clear data**.

## Contact
For privacy questions or support, please open an issue at:  
https://github.com/viveksharma2105/stillmax/issues

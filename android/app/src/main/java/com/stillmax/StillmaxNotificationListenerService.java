package com.stillmax;

import android.app.Notification;
import android.app.PendingIntent;
import android.app.RemoteInput;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageManager;
import android.graphics.Bitmap;
import android.graphics.Color;
import android.media.MediaMetadata;
import android.media.session.MediaController;
import android.media.session.MediaSession;
import android.media.session.MediaSessionManager;
import android.media.session.PlaybackState;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.service.notification.NotificationListenerService;
import android.service.notification.StatusBarNotification;
import android.text.TextUtils;

import java.io.ByteArrayOutputStream;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

public class StillmaxNotificationListenerService extends NotificationListenerService {
    public interface GhostEventListener {
        void onGhostUpdate();
    }

    private static final int MAX_GHOST_CHIPS = 12;
    private static final long OTP_TTL_MS = 60_000L;
    private static final long ACTION_TTL_MS = 4 * 60 * 60 * 1000L;
    private static final Pattern OTP_CONTEXT_PATTERN = Pattern.compile(
            "(?i)\\b(otp|code|verification|verify|passcode|pin|one[-\\s]?time|2fa|auth(?:entication)?|security\\s+code)\\b"
    );
    private static final Pattern OTP_DIGITS_PATTERN = Pattern.compile("(?<!\\d)(\\d{4,8})(?!\\d)");

    private static StillmaxNotificationListenerService instance;
    private static GhostEventListener ghostEventListener;
    private static final Handler MAIN_HANDLER = new Handler(Looper.getMainLooper());

    private static final Set<String> ACTIVE_NOTIFICATION_PACKAGES =
            ConcurrentHashMap.newKeySet();
    private static final ConcurrentHashMap<String, Integer> NOTIFICATION_COUNTS =
            new ConcurrentHashMap<>();
    private static final ConcurrentHashMap<String, GhostRecord> ACTION_GHOSTS =
            new ConcurrentHashMap<>();
    private static final ConcurrentHashMap<String, String> DISMISSED_KEYS =
            new ConcurrentHashMap<>();

    private static int lastAlbumArtGenerationId = -1;
    private static int lastAlbumArtWidth = -1;
    private static int lastAlbumArtHeight = -1;
    private static String lastAlbumArtMetadataKey = null;
    private static byte[] cachedAlbumArtBytes = null;
    private static int cachedDominantColor = 0xFF6D28D9;
    private static int cachedAccentColor = 0xFF5DE6FF;

    private MediaSessionManager mediaSessionManager;
    private final Map<MediaSession.Token, MediaController> registeredControllers = new HashMap<>();
    private final MediaSessionManager.OnActiveSessionsChangedListener sessionsChangedListener =
            this::attachMediaListeners;
    private final MediaController.Callback mediaCallback = new MediaController.Callback() {
        @Override
        public void onPlaybackStateChanged(PlaybackState state) {
            emitGhostUpdate();
        }

        @Override
        public void onMetadataChanged(MediaMetadata metadata) {
            emitGhostUpdate();
            // Some players populate title first and album art ~150-350ms later.
            MAIN_HANDLER.postDelayed(StillmaxNotificationListenerService::emitGhostUpdate, 200);
        }

        @Override
        public void onSessionDestroyed() {
            emitGhostUpdate();
        }
    };

    private static final class GhostRecord {
        final String id;
        final String notificationKey;
        final String kind; // "otp", "reply", "action"
        final String title;
        final String subtitle;
        final String packageName;
        final String appLabel;
        final String otpCode;
        final boolean supportsReply;
        final String remoteInputKey;
        final Notification.Action action;
        final long postedAtMs;
        final long expiresAtMs;

        GhostRecord(
                String id,
                String notificationKey,
                String kind,
                String title,
                String subtitle,
                String packageName,
                String appLabel,
                String otpCode,
                boolean supportsReply,
                String remoteInputKey,
                Notification.Action action,
                long postedAtMs,
                long expiresAtMs
        ) {
            this.id = id;
            this.notificationKey = notificationKey;
            this.kind = kind;
            this.title = title;
            this.subtitle = subtitle;
            this.packageName = packageName;
            this.appLabel = appLabel;
            this.otpCode = otpCode;
            this.supportsReply = supportsReply;
            this.remoteInputKey = remoteInputKey;
            this.action = action;
            this.postedAtMs = postedAtMs;
            this.expiresAtMs = expiresAtMs;
        }

        Map<String, Object> toMap() {
            Map<String, Object> map = new HashMap<>();
            map.put("id", id);
            map.put("kind", kind);
            map.put("title", title);
            map.put("subtitle", subtitle);
            map.put("packageName", packageName);
            map.put("appLabel", appLabel);
            map.put("otpCode", otpCode != null ? otpCode : "");
            map.put("supportsReply", supportsReply);
            map.put("postedAtMs", postedAtMs);
            map.put("expiresAtMs", expiresAtMs);
            return map;
        }
    }

    public static void setGhostEventListener(GhostEventListener listener) {
        ghostEventListener = listener;
    }

    private static void emitGhostUpdate() {
        final GhostEventListener listener = ghostEventListener;
        if (listener == null) {
            return;
        }
        MAIN_HANDLER.post(listener::onGhostUpdate);
    }

    @Override
    public void onCreate() {
        super.onCreate();
        instance = this;
    }

    @Override
    public void onDestroy() {
        super.onDestroy();
        detachMediaListeners();
        instance = null;
        ACTION_GHOSTS.clear();
        DISMISSED_KEYS.clear();
        getCachedAlbumArtBytes(null, null);
    }

    private synchronized void attachMediaListeners(List<MediaController> controllers) {
        Set<MediaSession.Token> liveTokens = new HashSet<>();
        if (controllers != null) {
            for (MediaController controller : controllers) {
                if (controller == null || controller.getSessionToken() == null) {
                    continue;
                }
                MediaSession.Token token = controller.getSessionToken();
                liveTokens.add(token);
                if (!registeredControllers.containsKey(token)) {
                    try {
                        controller.registerCallback(mediaCallback, MAIN_HANDLER);
                        registeredControllers.put(token, controller);
                    } catch (Exception ignored) {
                    }
                }
            }
        }
        registeredControllers.entrySet().removeIf(entry -> {
            if (!liveTokens.contains(entry.getKey())) {
                try {
                    entry.getValue().unregisterCallback(mediaCallback);
                } catch (Exception ignored) {
                }
                return true;
            }
            return false;
        });
        emitGhostUpdate();
    }

    private void ensureMediaListenersAttached(Context context) {
        if (!registeredControllers.isEmpty() && mediaSessionManager != null) {
            return;
        }
        try {
            if (mediaSessionManager == null) {
                mediaSessionManager = (MediaSessionManager) context.getSystemService(Context.MEDIA_SESSION_SERVICE);
            }
            if (mediaSessionManager != null) {
                ComponentName componentName = new ComponentName(context, StillmaxNotificationListenerService.class);
                try {
                    mediaSessionManager.removeOnActiveSessionsChangedListener(sessionsChangedListener);
                } catch (Exception ignored) {
                }
                mediaSessionManager.addOnActiveSessionsChangedListener(sessionsChangedListener, componentName, MAIN_HANDLER);
                attachMediaListeners(mediaSessionManager.getActiveSessions(componentName));
            }
        } catch (Exception ignored) {
        }
    }

    private static MediaController pickBestController(List<MediaController> controllers) {
        if (controllers == null || controllers.isEmpty()) {
            return null;
        }
        MediaController fallback = null;
        for (MediaController c : controllers) {
            if (c == null) continue;
            PlaybackState ps = c.getPlaybackState();
            if (ps != null && ps.getState() == PlaybackState.STATE_PLAYING) {
                return c;
            }
            if (fallback == null && c.getMetadata() != null) {
                fallback = c;
            }
        }
        return fallback != null ? fallback : controllers.get(0);
    }

    private synchronized void detachMediaListeners() {
        for (MediaController controller : registeredControllers.values()) {
            try {
                controller.unregisterCallback(mediaCallback);
            } catch (Exception ignored) {
            }
        }
        registeredControllers.clear();
        if (mediaSessionManager != null) {
            try {
                mediaSessionManager.removeOnActiveSessionsChangedListener(sessionsChangedListener);
            } catch (Exception ignored) {
            }
            mediaSessionManager = null;
        }
    }

    private static synchronized byte[] getCachedAlbumArtBytes(Bitmap albumArt, String metadataKey) {
        if (albumArt == null) {
            lastAlbumArtGenerationId = -1;
            lastAlbumArtWidth = -1;
            lastAlbumArtHeight = -1;
            lastAlbumArtMetadataKey = null;
            cachedAlbumArtBytes = null;
            cachedDominantColor = 0xFF6D28D9;
            cachedAccentColor = 0xFF5DE6FF;
            return null;
        }

        int generationId = albumArt.getGenerationId();
        int width = albumArt.getWidth();
        int height = albumArt.getHeight();

        if (cachedAlbumArtBytes != null
                && generationId == lastAlbumArtGenerationId
                && width == lastAlbumArtWidth
                && height == lastAlbumArtHeight
                && Objects.equals(metadataKey, lastAlbumArtMetadataKey)) {
            return cachedAlbumArtBytes;
        }

        // Downscale album art to 192px & JPEG 82 (~100x smaller IPC payload than full-res PNG!).
        Bitmap working = albumArt;
        if (working.getConfig() == Bitmap.Config.HARDWARE) {
            Bitmap copy = working.copy(Bitmap.Config.ARGB_8888, false);
            if (copy != null) working = copy;
        }
        int targetSize = 192;
        Bitmap scaled = (working.getWidth() > targetSize || working.getHeight() > targetSize)
                ? Bitmap.createScaledBitmap(working, targetSize, targetSize, true)
                : working;

        ByteArrayOutputStream stream = new ByteArrayOutputStream();
        scaled.compress(Bitmap.CompressFormat.JPEG, 82, stream);
        cachedAlbumArtBytes = stream.toByteArray();

        // Fast 24x24 dominant/vibrant color extraction for adaptive card theming.
        int[] palette = extractAlbumPalette(scaled);
        cachedDominantColor = palette[0];
        cachedAccentColor = palette[1];

        lastAlbumArtGenerationId = generationId;
        lastAlbumArtWidth = width;
        lastAlbumArtHeight = height;
        lastAlbumArtMetadataKey = metadataKey;
        return cachedAlbumArtBytes;
    }

    private static int[] extractAlbumPalette(Bitmap source) {
        try {
            Bitmap tiny = Bitmap.createScaledBitmap(source, 24, 24, true);
            double[] hueWeights = new double[12];
            double[] hueSatSum = new double[12];
            double[] hueValSum = new double[12];
            float[] hsv = new float[3];
            long rSum = 0, gSum = 0, bSum = 0;
            int total = 0;

            for (int y = 0; y < 24; y++) {
                for (int x = 0; x < 24; x++) {
                    int c = tiny.getPixel(x, y);
                    rSum += Color.red(c);
                    gSum += Color.green(c);
                    bSum += Color.blue(c);
                    total++;

                    Color.colorToHSV(c, hsv);
                    float sat = hsv[1];
                    float val = hsv[2];
                    if (sat > 0.16f && val > 0.14f) {
                        int bin = Math.min(11, Math.max(0, (int) (hsv[0] / 30f)));
                        double w = sat * (0.35 + 0.65 * val);
                        hueWeights[bin] += w;
                        hueSatSum[bin] += sat * w;
                        hueValSum[bin] += val * w;
                    }
                }
            }

            int bestBin = -1;
            double bestW = 0.0;
            for (int i = 0; i < 12; i++) {
                if (hueWeights[i] > bestW) {
                    bestW = hueWeights[i];
                    bestBin = i;
                }
            }

            if (bestBin >= 0 && bestW > 0.3) {
                float hue = bestBin * 30f + 15f;
                float avgSat = (float) Math.min(0.75, Math.max(0.38, hueSatSum[bestBin] / bestW));
                float avgVal = (float) Math.min(0.62, Math.max(0.32, hueValSum[bestBin] / bestW));
                int dominant = Color.HSVToColor(new float[]{hue, avgSat, avgVal});
                int accent = Color.HSVToColor(new float[]{(hue + 26f) % 360f, Math.min(0.82f, avgSat + 0.10f), 0.96f});
                return new int[]{dominant, accent};
            }

            if (total > 0) {
                int avg = Color.rgb((int) (rSum / total), (int) (gSum / total), (int) (bSum / total));
                Color.colorToHSV(avg, hsv);
                int dominant = Color.HSVToColor(new float[]{hsv[0], Math.min(0.4f, hsv[1]), 0.34f});
                int accent = Color.HSVToColor(new float[]{hsv[0], Math.min(0.45f, hsv[1]), 0.88f});
                return new int[]{dominant, accent};
            }
        } catch (Throwable ignored) {
        }
        return new int[]{0xFF4C1D95, 0xFF5DE6FF};
    }

    public static Map<String, Object> getActiveMediaSession(Context context) {
        Map<String, Object> result = new HashMap<>();
        result.put("isPlaying", false);

        if (instance == null) {
            return result;
        }

        instance.ensureMediaListenersAttached(context);

        try {
            MediaSessionManager mediaSessionManager =
                    (MediaSessionManager) context.getSystemService(Context.MEDIA_SESSION_SERVICE);
            if (mediaSessionManager == null) {
                return result;
            }

            ComponentName componentName = new ComponentName(context, StillmaxNotificationListenerService.class);
            List<MediaController> controllers = mediaSessionManager.getActiveSessions(componentName);

            if (controllers.isEmpty()) {
                return result;
            }

            MediaController controller = pickBestController(controllers);
            if (controller == null) {
                return result;
            }
            MediaMetadata metadata = controller.getMetadata();
            PlaybackState playbackState = controller.getPlaybackState();

            if (metadata == null) {
                return result;
            }

            String trackName = metadata.getString(MediaMetadata.METADATA_KEY_TITLE);
            String artistName = metadata.getString(MediaMetadata.METADATA_KEY_ARTIST);
            if (artistName == null) {
                artistName = metadata.getString(MediaMetadata.METADATA_KEY_ALBUM_ARTIST);
            }
            long durationMs = metadata.getLong(MediaMetadata.METADATA_KEY_DURATION);
            long positionMs = playbackState != null ? playbackState.getPosition() : 0L;
            long lastUpdateMs = playbackState != null ? playbackState.getLastPositionUpdateTime() : 0L;
            float speed = playbackState != null ? playbackState.getPlaybackSpeed() : 1.0f;

            Bitmap albumArt = metadata.getBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART);
            if (albumArt == null) {
                albumArt = metadata.getBitmap(MediaMetadata.METADATA_KEY_ART);
            }

            boolean isPlaying = playbackState != null
                    && playbackState.getState() == PlaybackState.STATE_PLAYING;

            result.put("trackName", trackName != null ? trackName : "Unknown");
            result.put("artistName", artistName != null ? artistName : "Unknown Artist");
            result.put("isPlaying", isPlaying);
            result.put("packageName", controller.getPackageName());
            result.put("durationMs", Math.max(0L, durationMs));
            result.put("positionMs", Math.max(0L, positionMs));
            result.put("lastUpdateMs", Math.max(0L, lastUpdateMs));
            result.put("speed", speed);

            String metadataKey = controller.getPackageName() + "|"
                    + (trackName != null ? trackName : "") + "|"
                    + (artistName != null ? artistName : "");

            if (albumArt != null) {
                byte[] albumArtBytes = getCachedAlbumArtBytes(albumArt, metadataKey);
                if (albumArtBytes != null) {
                    result.put("albumArt", albumArtBytes);
                }
                result.put("dominantColor", cachedDominantColor);
                result.put("accentColor", cachedAccentColor);
            } else {
                getCachedAlbumArtBytes(null, null);
                result.put("dominantColor", 0xFF3B1E6D);
                result.put("accentColor", 0xFF5DE6FF);
            }
        } catch (SecurityException e) {
            result.put("error", "notification_access_required");
        } catch (Exception e) {
            result.put("error", e.getMessage());
        }

        return result;
    }

    public static void sendMediaAction(Context context, String action) {
        sendMediaAction(context, action, -1L);
    }

    public static void sendMediaAction(Context context, String action, long positionMs) {
        if (instance == null || action == null) {
            return;
        }

        try {
            MediaSessionManager mediaSessionManager =
                    (MediaSessionManager) context.getSystemService(Context.MEDIA_SESSION_SERVICE);
            if (mediaSessionManager == null) {
                return;
            }

            ComponentName componentName = new ComponentName(context, StillmaxNotificationListenerService.class);
            List<MediaController> controllers = mediaSessionManager.getActiveSessions(componentName);

            if (controllers.isEmpty()) {
                return;
            }

            MediaController controller = pickBestController(controllers);
            if (controller == null) {
                return;
            }
            MediaController.TransportControls controls = controller.getTransportControls();

            switch (action) {
                case "play":
                    controls.play();
                    break;
                case "pause":
                    controls.pause();
                    break;
                case "next":
                    controls.skipToNext();
                    break;
                case "previous":
                    controls.skipToPrevious();
                    break;
                case "seek":
                    if (positionMs >= 0L) {
                        controls.seekTo(positionMs);
                    }
                    break;
                case "playPause":
                    PlaybackState state = controller.getPlaybackState();
                    if (state != null && state.getState() == PlaybackState.STATE_PLAYING) {
                        controls.pause();
                    } else {
                        controls.play();
                    }
                    break;
            }
            // Burst push so even players that swap metadata/album art asynchronously update immediately.
            MAIN_HANDLER.postDelayed(StillmaxNotificationListenerService::emitGhostUpdate, 60);
            MAIN_HANDLER.postDelayed(StillmaxNotificationListenerService::emitGhostUpdate, 200);
            MAIN_HANDLER.postDelayed(StillmaxNotificationListenerService::emitGhostUpdate, 450);
            MAIN_HANDLER.postDelayed(StillmaxNotificationListenerService::emitGhostUpdate, 850);
        } catch (Exception ignored) {
        }
    }

    public static Set<String> getActiveNotificationPackagesSnapshot() {
        return new HashSet<>(ACTIVE_NOTIFICATION_PACKAGES);
    }

    public static Map<String, Integer> getNotificationCountsSnapshot() {
        return new HashMap<>(NOTIFICATION_COUNTS);
    }

    public static List<Map<String, Object>> getActionGhostsSnapshot() {
        long now = System.currentTimeMillis();
        ACTION_GHOSTS.entrySet().removeIf(entry -> entry.getValue().expiresAtMs <= now);

        List<GhostRecord> records = new ArrayList<>(ACTION_GHOSTS.values());
        records.sort(Comparator
                .comparingInt((GhostRecord r) -> "otp".equals(r.kind) ? 0 : ("reply".equals(r.kind) ? 1 : 2))
                .thenComparing(Comparator.comparingLong((GhostRecord r) -> r.postedAtMs).reversed()));

        List<Map<String, Object>> result = new ArrayList<>();
        int count = Math.min(records.size(), MAX_GHOST_CHIPS);
        for (int i = 0; i < count; i++) {
            result.add(records.get(i).toMap());
        }
        return result;
    }

    public static boolean triggerActionGhost(Context context, String ghostId, String replyText) {
        if (ghostId == null || ghostId.isEmpty()) {
            return false;
        }
        GhostRecord record = ACTION_GHOSTS.get(ghostId);
        if (record == null || record.action == null || record.action.actionIntent == null) {
            return false;
        }
        try {
            if (record.supportsReply && record.remoteInputKey != null) {
                RemoteInput[] inputs = record.action.getRemoteInputs();
                if (inputs == null || inputs.length == 0) {
                    return false;
                }
                Intent intent = new Intent();
                Bundle bundle = new Bundle();
                bundle.putCharSequence(record.remoteInputKey, replyText != null ? replyText : "");
                RemoteInput.addResultsToIntent(inputs, intent, bundle);
                record.action.actionIntent.send(context, 0, intent);
            } else {
                record.action.actionIntent.send();
            }
            ACTION_GHOSTS.remove(ghostId);
            emitGhostUpdate();
            return true;
        } catch (PendingIntent.CanceledException e) {
            ACTION_GHOSTS.remove(ghostId);
            emitGhostUpdate();
            return false;
        } catch (Exception e) {
            return false;
        }
    }

    public static boolean dismissActionGhost(String ghostId) {
        if (ghostId == null || ghostId.isEmpty()) {
            return false;
        }
        GhostRecord removed = ACTION_GHOSTS.remove(ghostId);
        if (removed != null) {
            DISMISSED_KEYS.put(removed.notificationKey, removed.kind);
            emitGhostUpdate();
            return true;
        }
        return false;
    }

    private String resolveAppLabel(String packageName) {
        try {
            PackageManager pm = getPackageManager();
            ApplicationInfo info = pm.getApplicationInfo(packageName, 0);
            CharSequence label = pm.getApplicationLabel(info);
            return label != null ? label.toString() : packageName;
        } catch (Exception ignored) {
            return packageName;
        }
    }

    private static String extractOtpCode(String text) {
        if (TextUtils.isEmpty(text)) {
            return null;
        }
        if (!OTP_CONTEXT_PATTERN.matcher(text).find()) {
            return null;
        }
        Matcher matcher = OTP_DIGITS_PATTERN.matcher(text);
        while (matcher.find()) {
            String candidate = matcher.group(1);
            if (candidate != null && candidate.length() >= 4 && candidate.length() <= 8) {
                return candidate;
            }
        }
        return null;
    }

    private void rebuildNotificationsState() {
        StatusBarNotification[] active = null;
        try {
            active = getActiveNotifications();
        } catch (Exception ignored) {
        }

        NOTIFICATION_COUNTS.clear();
        ACTIVE_NOTIFICATION_PACKAGES.clear();
        if (active == null) {
            ACTION_GHOSTS.clear();
            emitGhostUpdate();
            return;
        }

        Set<String> liveKeys = new HashSet<>();
        long now = System.currentTimeMillis();
        Map<String, GhostRecord> nextGhosts = new HashMap<>();

        for (StatusBarNotification sbn : active) {
            if (sbn == null) {
                continue;
            }
            String pkg = sbn.getPackageName();
            if (pkg == null) {
                continue;
            }
            NOTIFICATION_COUNTS.put(pkg, NOTIFICATION_COUNTS.getOrDefault(pkg, 0) + 1);
            ACTIVE_NOTIFICATION_PACKAGES.add(pkg);

            Notification notification = sbn.getNotification();
            if (notification == null) {
                continue;
            }
            if ((notification.flags & Notification.FLAG_GROUP_SUMMARY) != 0) {
                continue;
            }
            if (pkg.equals(getPackageName())) {
                continue;
            }
            String key = sbn.getKey();
            if (key == null) {
                continue;
            }
            liveKeys.add(key);

            if (DISMISSED_KEYS.containsKey(key)) {
                continue;
            }

            Bundle extras = notification.extras;
            if (extras == null) {
                continue;
            }
            String title = safeString(extras.getCharSequence(Notification.EXTRA_TITLE));
            String text = safeString(extras.getCharSequence(Notification.EXTRA_TEXT));
            String bigText = safeString(extras.getCharSequence(Notification.EXTRA_BIG_TEXT));
            String body = !bigText.isEmpty() ? bigText : text;
            long postedAt = sbn.getPostTime() > 0 ? sbn.getPostTime() : now;
            String appLabel = resolveAppLabel(pkg);

            // 1. Contextual OTP detection (RAM-only, short TTL, no logging)
            String otp = extractOtpCode(title + " " + body);
            if (otp != null && (now - postedAt) < OTP_TTL_MS) {
                String otpId = "otp:" + key.hashCode() + ":" + otp.hashCode();
                nextGhosts.put(otpId, new GhostRecord(
                        otpId,
                        key,
                        "otp",
                        "OTP " + otp,
                        appLabel,
                        pkg,
                        appLabel,
                        otp,
                        false,
                        null,
                        null,
                        postedAt,
                        postedAt + OTP_TTL_MS
                ));
            }

            // Skip ongoing media/foreground notifications for action chips
            if (sbn.isOngoing() || Notification.CATEGORY_TRANSPORT.equals(notification.category)) {
                continue;
            }

            Notification.Action[] actions = notification.actions;
            if (actions == null || actions.length == 0) {
                continue;
            }

            Notification.Action replyAction = null;
            String replyInputKey = null;
            Notification.Action quickAction = null;

            for (Notification.Action act : actions) {
                if (act == null || act.title == null || act.actionIntent == null) {
                    continue;
                }
                RemoteInput[] inputs = act.getRemoteInputs();
                if (replyAction == null && inputs != null && inputs.length > 0 && inputs[0].getAllowFreeFormInput()) {
                    replyAction = act;
                    replyInputKey = inputs[0].getResultKey();
                    continue;
                }
                String labelLower = act.title.toString().toLowerCase(Locale.ROOT);
                if (quickAction == null && (
                        labelLower.contains("read")
                                || labelLower.contains("mute")
                                || labelLower.contains("archive")
                                || labelLower.contains("join")
                                || labelLower.contains("done")
                                || labelLower.contains("track")
                                || labelLower.contains("dismiss")
                                || labelLower.contains("delete")
                )) {
                    quickAction = act;
                }
            }

            String senderLabel = !title.isEmpty() ? title : appLabel;
            if (replyAction != null) {
                String id = "reply:" + key.hashCode() + ":" + replyAction.title.toString().hashCode();
                nextGhosts.put(id, new GhostRecord(
                        id,
                        key,
                        "reply",
                        senderLabel,
                        !body.isEmpty() ? truncate(body, 42) : appLabel,
                        pkg,
                        appLabel,
                        null,
                        true,
                        replyInputKey,
                        replyAction,
                        postedAt,
                        now + ACTION_TTL_MS
                ));
            } else if (quickAction != null) {
                String actionTitle = quickAction.title.toString();
                String id = "act:" + key.hashCode() + ":" + actionTitle.hashCode();
                nextGhosts.put(id, new GhostRecord(
                        id,
                        key,
                        "action",
                        actionTitle + " · " + truncate(senderLabel, 18),
                        appLabel,
                        pkg,
                        appLabel,
                        null,
                        false,
                        null,
                        quickAction,
                        postedAt,
                        now + ACTION_TTL_MS
                ));
            }
        }

        // Purge dismissed keys for notifications that are no longer active
        DISMISSED_KEYS.keySet().retainAll(liveKeys);

        ACTION_GHOSTS.clear();
        ACTION_GHOSTS.putAll(nextGhosts);
        emitGhostUpdate();
    }

    private static String safeString(CharSequence value) {
        return value == null ? "" : value.toString().trim();
    }

    private static String truncate(String value, int maxLen) {
        if (value == null || value.length() <= maxLen) {
            return value == null ? "" : value;
        }
        return value.substring(0, Math.max(0, maxLen - 1)) + "…";
    }

    @Override
    public void onListenerConnected() {
        super.onListenerConnected();
        rebuildNotificationsState();
        try {
            mediaSessionManager = (MediaSessionManager) getSystemService(Context.MEDIA_SESSION_SERVICE);
            if (mediaSessionManager != null) {
                ComponentName componentName = new ComponentName(this, StillmaxNotificationListenerService.class);
                mediaSessionManager.addOnActiveSessionsChangedListener(sessionsChangedListener, componentName, MAIN_HANDLER);
                attachMediaListeners(mediaSessionManager.getActiveSessions(componentName));
            }
        } catch (Exception ignored) {
        }
    }

    @Override
    public void onListenerDisconnected() {
        super.onListenerDisconnected();
        detachMediaListeners();
    }

    @Override
    public void onNotificationPosted(StatusBarNotification sbn) {
        rebuildNotificationsState();
    }

    @Override
    public void onNotificationRemoved(StatusBarNotification sbn) {
        if (sbn != null && sbn.getKey() != null) {
            DISMISSED_KEYS.remove(sbn.getKey());
        }
        rebuildNotificationsState();
    }
}

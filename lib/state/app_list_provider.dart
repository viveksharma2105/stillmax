import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../services/app_service.dart';
import '../services/local_store.dart';
import '../services/vault_security.dart';
import '../theme/app_theme.dart';
import 'pro_providers.dart';

export '../services/local_store.dart';

String appIdentityKey(AppInfo app) => app.instanceKey;

bool storedKeyMatchesApp(String storedKey, AppInfo app) {
  return storedKey == appIdentityKey(app) || storedKey == app.packageName;
}

bool identityCollectionContainsApp(Iterable<String> storedKeys, AppInfo app) {
  for (final key in storedKeys) {
    if (storedKeyMatchesApp(key, app)) {
      return true;
    }
  }
  return false;
}

AppInfo appInfoFromDbRow({
  required String storedIdentity,
  required String name,
  required List<int> icon,
}) {
  final parts = parseAppIdentityKey(storedIdentity);
  return AppInfo(
    name: name,
    packageName: parts.packageName,
    instanceId: parts.instanceId,
    userSerial: parts.userSerial,
    userUid: parts.userUid,
    className: parts.className,
    icon: Uint8List.fromList(icon),
  );
}

enum GridColumnCount { three, four, five }

enum IconSizeSetting { small, medium, large }

enum LabelFontSize { small, medium, large }

enum DockIconCount { three, four, five }

enum DoubleTapAction { nothing, lock, assistant }

enum SwipeLeftAction { drawer, camera }

enum PinchAction { nothing, recents }

enum StarredResult { added, removed, limitReached, unchanged }

final appServiceProvider = Provider<AppService>((ref) => AppService());

enum IconShape { circle, rounded, teardrop, squarish }

final localStoreProvider = Provider<LocalStore>((ref) {
  final store = LocalStore();
  ref.onDispose(store.dispose);
  return store;
});

final settingsProvider = StreamProvider<SettingsDb>((ref) async* {
  final store = ref.watch(localStoreProvider);
  yield (await store.load()).settings;
  await for (final section in store.changes) {
    if (section == 'settings') {
      yield (await store.load()).settings;
    }
  }
});

final pageLayoutsProvider = StreamProvider<List<PageLayoutDb>>((ref) async* {
  final store = ref.watch(localStoreProvider);
  yield List<PageLayoutDb>.unmodifiable((await store.load()).pageLayouts);
  await for (final section in store.changes) {
    if (section == 'pageLayouts') {
      yield List<PageLayoutDb>.unmodifiable((await store.load()).pageLayouts);
    }
  }
});

final foldersProvider = StreamProvider<List<FolderDb>>((ref) async* {
  final store = ref.watch(localStoreProvider);
  yield List<FolderDb>.unmodifiable((await store.load()).folders);
  await for (final section in store.changes) {
    if (section == 'folders') {
      yield List<FolderDb>.unmodifiable((await store.load()).folders);
    }
  }
});

final recentsProvider = StreamProvider<List<RecentAppDb>>((ref) async* {
  final store = ref.watch(localStoreProvider);
  List<RecentAppDb> sorted(LocalDbSnapshot db) {
    final copy = [...db.recents]
      ..sort((a, b) => a.position.compareTo(b.position));
    return copy;
  }

  yield sorted(await store.load());
  await for (final section in store.changes) {
    if (section == 'recents') {
      yield sorted(await store.load());
    }
  }
});

final batteryProvider = StreamProvider<Map<String, dynamic>>((ref) async* {
  final service = ref.watch(appServiceProvider);
  while (true) {
    try {
      yield await service.getBatteryInfo();
    } catch (_) {
      yield {'level': 100, 'charging': false};
    }
    await Future<void>.delayed(const Duration(seconds: 60));
  }
});

final nowProvider = StreamProvider<DateTime>((ref) async* {
  yield DateTime.now();
  while (true) {
    final now = DateTime.now();
    final nextMinute = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute + 1,
    );
    await Future<void>.delayed(nextMinute.difference(now));
    yield DateTime.now();
  }
});

const _wallpaperOverrideFileName = 'stillmax_wallpaper_override.jpg';
const _systemWallpaperCacheFileName = 'stillmax_system_wallpaper_cache.bin';
const kMaxWallpaperBytes = 8 * 1024 * 1024;

Future<File> _wallpaperOverrideFile() async {
  final dir = await getApplicationDocumentsDirectory();
  return File('${dir.path}/$_wallpaperOverrideFileName');
}

Future<File> _systemWallpaperCacheFile() async {
  final dir = await getApplicationDocumentsDirectory();
  return File('${dir.path}/$_systemWallpaperCacheFileName');
}

Future<Uint8List?> _loadWallpaperOverrideBytes() async {
  try {
    final file = await _wallpaperOverrideFile();
    if (!await file.exists()) {
      return null;
    }
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty || bytes.length > kMaxWallpaperBytes) {
      return null;
    }
    return bytes;
  } catch (_) {
    return null;
  }
}

Future<Uint8List?> _loadSystemWallpaperCacheBytes() async {
  try {
    final file = await _systemWallpaperCacheFile();
    if (!await file.exists()) {
      return null;
    }
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty || bytes.length > kMaxWallpaperBytes) {
      return null;
    }
    return bytes;
  } catch (_) {
    return null;
  }
}

Future<void> _saveSystemWallpaperCacheBytes(Uint8List bytes) async {
  try {
    if (bytes.isEmpty || bytes.length > kMaxWallpaperBytes) {
      return;
    }
    final file = await _systemWallpaperCacheFile();
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
  } catch (_) {
    // Best-effort cache write.
  }
}

bool _sameBytes(Uint8List a, Uint8List b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

Uint8List? _asUint8List(dynamic value) {
  if (value == null) return null;
  if (value is Uint8List) return value;
  if (value is List<int>) return Uint8List.fromList(value);
  return null;
}

bool _sameOptionalBytes(Uint8List? a, Uint8List? b) {
  if (a == null || b == null) return a == b;
  return _sameBytes(a, b);
}

Map<String, dynamic>? _coerceMediaSessionPayload(
  Map<String, dynamic>? payload,
) {
  if (payload == null) return null;

  final albumArt = _asUint8List(payload['albumArt']);
  if (payload['albumArt'] == albumArt) {
    return payload;
  }

  final normalized = Map<String, dynamic>.from(payload);
  if (albumArt == null) {
    normalized.remove('albumArt');
  } else {
    normalized['albumArt'] = albumArt;
  }
  return normalized;
}

bool _sameMediaSessionPayload(
  Map<String, dynamic>? previous,
  Map<String, dynamic>? next,
) {
  if (identical(previous, next)) return true;
  if (previous == null || next == null) return previous == next;

  final sameMetadata =
      (previous['trackName'] as String?) == (next['trackName'] as String?) &&
      (previous['artistName'] as String?) == (next['artistName'] as String?) &&
      (previous['packageName'] as String?) ==
          (next['packageName'] as String?) &&
      (previous['isPlaying'] as bool? ?? false) ==
          (next['isPlaying'] as bool? ?? false) &&
      (previous['dominantColor'] as int?) == (next['dominantColor'] as int?) &&
      (previous['accentColor'] as int?) == (next['accentColor'] as int?) &&
      (previous['durationMs'] as int?) == (next['durationMs'] as int?) &&
      (previous['positionMs'] as int?) == (next['positionMs'] as int?) &&
      (previous['error'] as String?) == (next['error'] as String?);

  if (!sameMetadata) {
    return false;
  }

  return _sameOptionalBytes(
    _asUint8List(previous['albumArt']),
    _asUint8List(next['albumArt']),
  );
}

Future<void> _refreshSystemWallpaperCacheInBackground(
  Ref ref,
  Uint8List cachedBytes,
) async {
  try {
    final service = ref.read(appServiceProvider);
    final refreshed = await service.getWallpaperBytes();
    if (refreshed == null ||
        refreshed.isEmpty ||
        refreshed.length > kMaxWallpaperBytes) {
      return;
    }
    if (_sameBytes(cachedBytes, refreshed)) {
      return;
    }
    await _saveSystemWallpaperCacheBytes(refreshed);
    ref.invalidate(wallpaperBytesProvider);
  } catch (_) {
    // Best-effort background refresh.
  }
}

Future<bool> _saveWallpaperOverrideFromPath(String path) async {
  try {
    if (path.trim().isEmpty) {
      return false;
    }
    final source = File(path);
    if (!await source.exists()) {
      return false;
    }
    final target = await _wallpaperOverrideFile();
    await target.parent.create(recursive: true);
    await source.copy(target.path);
    return true;
  } catch (_) {
    return false;
  }
}

Future<void> _clearWallpaperOverrideFile() async {
  try {
    final file = await _wallpaperOverrideFile();
    if (await file.exists()) {
      await file.delete();
    }
  } catch (_) {
    // Best-effort cleanup.
  }
}

final wallpaperBytesProvider = FutureProvider<Uint8List?>((ref) async {
  try {
    final overrideBytes = await _loadWallpaperOverrideBytes();
    if (overrideBytes != null &&
        overrideBytes.isNotEmpty &&
        overrideBytes.length <= kMaxWallpaperBytes) {
      return overrideBytes;
    }

    final cachedSystemBytes = await _loadSystemWallpaperCacheBytes();
    if (cachedSystemBytes != null &&
        cachedSystemBytes.isNotEmpty &&
        cachedSystemBytes.length <= kMaxWallpaperBytes) {
      unawaited(
        _refreshSystemWallpaperCacheInBackground(ref, cachedSystemBytes),
      );
      return cachedSystemBytes;
    }

    final service = ref.watch(appServiceProvider);
    final bytes = await service.getWallpaperBytes();
    if (bytes != null &&
        bytes.isNotEmpty &&
        bytes.length <= kMaxWallpaperBytes) {
      await _saveSystemWallpaperCacheBytes(bytes);
      return bytes;
    }
    return null;
  } catch (_) {
    return null;
  }
});

final notificationProvider = StreamProvider<Set<String>>((ref) async* {
  final service = ref.watch(appServiceProvider);
  final controller = StreamController<Set<String>>();
  Future<void> emit() async {
    if (controller.isClosed) return;
    try {
      final packages = await service.getNotificationPackages();
      if (!controller.isClosed) controller.add(packages.toSet());
    } catch (_) {
      if (!controller.isClosed) controller.add(const <String>{});
    }
  }

  unawaited(emit());
  final sub = service.onGhostUpdate.listen((_) => unawaited(emit()), onError: (_) {});
  final fallback = Timer.periodic(const Duration(seconds: 30), (_) => unawaited(emit()));
  ref.onDispose(() {
    fallback.cancel();
    unawaited(sub.cancel());
    unawaited(controller.close());
  });
  yield* controller.stream;
});

final notificationCountsProvider = StreamProvider<Map<String, int>>((
  ref,
) async* {
  final service = ref.watch(appServiceProvider);
  final controller = StreamController<Map<String, int>>();
  Future<void> emit() async {
    if (controller.isClosed) return;
    try {
      final counts = await service.getNotificationCounts();
      if (!controller.isClosed) controller.add(counts);
    } catch (_) {
      if (!controller.isClosed) controller.add(const <String, int>{});
    }
  }

  unawaited(emit());
  final sub = service.onGhostUpdate.listen((_) => unawaited(emit()), onError: (_) {});
  final fallback = Timer.periodic(const Duration(seconds: 30), (_) => unawaited(emit()));
  ref.onDispose(() {
    fallback.cancel();
    unawaited(sub.cancel());
    unawaited(controller.close());
  });
  yield* controller.stream;
});

final mediaSessionProvider = StreamProvider<Map<String, dynamic>?>((
  ref,
) async* {
  final service = ref.watch(appServiceProvider);
  final controller = StreamController<Map<String, dynamic>?>();
  Map<String, dynamic>? previousPayload;

  Future<void> emit() async {
    if (controller.isClosed) return;
    Map<String, dynamic>? nextPayload;
    try {
      nextPayload = _coerceMediaSessionPayload(
        await service.getActiveMediaSession(),
      );
    } catch (_) {
      nextPayload = null;
    }
    if (!_sameMediaSessionPayload(previousPayload, nextPayload)) {
      previousPayload = nextPayload;
      if (!controller.isClosed) controller.add(nextPayload);
    }
  }

  unawaited(emit());
  final sub = service.onGhostUpdate.listen((_) => unawaited(emit()), onError: (_) {});
  final fallback = Timer.periodic(const Duration(seconds: 5), (_) => unawaited(emit()));
  ref.onDispose(() {
    fallback.cancel();
    unawaited(sub.cancel());
    unawaited(controller.close());
  });
  yield* controller.stream;
});

final iconPackProvider = StreamProvider<IconPackDb?>((ref) async* {
  final store = ref.watch(localStoreProvider);
  yield (await store.load()).iconPack;
  await for (final section in store.changes) {
    if (section == 'iconPack') {
      yield (await store.load()).iconPack;
    }
  }
});

final installedIconPacksProvider = FutureProvider<List<IconPackInfo>>((ref) {
  return ref.watch(appServiceProvider).getInstalledIconPacks();
});

final customAppNamesProvider = StreamProvider<Map<String, String>>((
  ref,
) async* {
  final store = ref.watch(localStoreProvider);
  yield Map<String, String>.unmodifiable((await store.load()).customAppNames);
  await for (final section in store.changes) {
    if (section == 'customAppNames') {
      yield Map<String, String>.unmodifiable(
        (await store.load()).customAppNames,
      );
    }
  }
});

final onboardingProvider = StreamProvider<OnboardingDb?>((ref) async* {
  final store = ref.watch(localStoreProvider);
  yield (await store.load()).onboarding;
  await for (final section in store.changes) {
    if (section == 'onboarding') {
      yield (await store.load()).onboarding;
    }
  }
});

class HomeWidgetEntry {
  const HomeWidgetEntry({
    required this.appWidgetId,
    required this.label,
    required this.providerPackage,
    required this.providerClass,
    required this.minWidth,
    required this.minHeight,
    required this.position,
  });

  final int appWidgetId;
  final String label;
  final String providerPackage;
  final String providerClass;
  final int minWidth;
  final int minHeight;
  final int position;
}

final widgetListProvider =
    AsyncNotifierProvider<WidgetListNotifier, List<HomeWidgetEntry>>(
      WidgetListNotifier.new,
    );

final homeWidgetsProvider = widgetListProvider;

class WidgetListNotifier extends AsyncNotifier<List<HomeWidgetEntry>> {
  Future<List<HomeWidgetEntry>> _load() async {
    final db = await ref.read(localStoreProvider).load();
    final rows = [...db.homeWidgets]
      ..sort((a, b) => a.position.compareTo(b.position));
    return rows
        .map(
          (row) => HomeWidgetEntry(
            appWidgetId: row.appWidgetId,
            label: row.label,
            providerPackage: row.providerPackage,
            providerClass: row.providerClass,
            minWidth: row.minWidth,
            minHeight: row.minHeight,
            position: row.position,
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<List<HomeWidgetEntry>> build() async => _load();

  Future<void> refresh() async {
    state = AsyncValue.data(await _load());
  }

  Future<void> addWidget({
    required int appWidgetId,
    required String label,
    required String providerPackage,
    required String providerClass,
    required int minWidth,
    required int minHeight,
  }) async {
    final store = ref.read(localStoreProvider);
    await store.update('homeWidgets', (db) {
      if (db.homeWidgets.any((e) => e.appWidgetId == appWidgetId)) return;
      db.homeWidgets.add(
        HomeWidgetDb()
          ..appWidgetId = appWidgetId
          ..label = label
          ..providerPackage = providerPackage
          ..providerClass = providerClass
          ..minWidth = minWidth
          ..minHeight = minHeight
          ..position = db.homeWidgets.length,
      );
    });
    await refresh();
  }

  Future<void> removeWidget(int appWidgetId) async {
    final store = ref.read(localStoreProvider);
    await store.update('homeWidgets', (db) {
      db.homeWidgets.removeWhere((e) => e.appWidgetId == appWidgetId);
      db.homeWidgets.sort((a, b) => a.position.compareTo(b.position));
      for (var i = 0; i < db.homeWidgets.length; i++) {
        db.homeWidgets[i].position = i;
      }
    });
    await refresh();
  }

  Future<void> reorderWidgets(int oldIndex, int newIndex) async {
    final current = [...(state.valueOrNull ?? await _load())];
    if (oldIndex < 0 || oldIndex >= current.length) return;
    if (newIndex < 0 || newIndex >= current.length) return;

    final item = current.removeAt(oldIndex);
    current.insert(newIndex, item);

    final order = {
      for (var i = 0; i < current.length; i++) current[i].appWidgetId: i,
    };
    await ref.read(localStoreProvider).update('homeWidgets', (db) {
      for (final row in db.homeWidgets) {
        final idx = order[row.appWidgetId];
        if (idx != null) row.position = idx;
      }
    });
    await refresh();
  }
}

final iconThemeProvider = NotifierProvider<IconThemeNotifier, AppIconTheme>(
  IconThemeNotifier.new,
);

class IconThemeNotifier extends Notifier<AppIconTheme> {
  @override
  AppIconTheme build() {
    unawaited(_loadTheme());
    return AppIconTheme.defaultTheme;
  }

  Future<void> _loadTheme() async {
    final db = await ref.read(localStoreProvider).load();
    final index = db.settings.iconTheme;
    if (index < 0 || index >= AppIconTheme.values.length) {
      state = AppIconTheme.defaultTheme;
      return;
    }
    state = AppIconTheme.values[index];
  }

  Future<void> setTheme(AppIconTheme theme) async {
    state = theme;
    await ref.read(localStoreProvider).update('settings', (db) {
      db.settings.iconTheme = theme.index;
    });
  }
}

final starredAppsProvider = NotifierProvider<StarredAppsNotifier, List<String>>(
  StarredAppsNotifier.new,
);

class StarredAppsNotifier extends Notifier<List<String>> {
  @override
  List<String> build() {
    unawaited(_load());
    return const <String>[];
  }

  Future<void> _load() async {
    final db = await ref.read(localStoreProvider).load();
    final rows = [...db.starredApps]
      ..sort((a, b) => a.position.compareTo(b.position));
    state = rows.map((row) => row.packageName).toList(growable: false);
  }

  Future<StarredResult> toggleStarred(AppInfo app) async {
    final normalized = appIdentityKey(app).trim();
    if (normalized.isEmpty) return StarredResult.unchanged;

    final current = [...state];
    final store = ref.read(localStoreProvider);

    int findStoredIndex() {
      for (var i = 0; i < current.length; i++) {
        if (storedKeyMatchesApp(current[i], app)) {
          return i;
        }
      }
      return -1;
    }

    final existingIndex = findStoredIndex();

    if (existingIndex >= 0) {
      final storedKey = current[existingIndex];
      current.removeAt(existingIndex);
      state = current;
      await store.update('starredApps', (db) {
        db.starredApps.removeWhere(
          (e) => e.packageName == storedKey || e.packageName == normalized,
        );
        for (var i = 0; i < db.starredApps.length; i++) {
          db.starredApps[i].position = i;
        }
      });
      return StarredResult.removed;
    }

    if (current.length >= kMaxStarredApps) {
      return StarredResult.limitReached;
    }

    current.add(normalized);
    state = current;
    await store.update('starredApps', (db) {
      if (db.starredApps.any((e) => e.packageName == normalized)) return;
      db.starredApps.add(
        StarredAppDb()
          ..packageName = normalized
          ..position = db.starredApps.length,
      );
    });
    return StarredResult.added;
  }
}

final blackBoxSettingsProvider = StreamProvider<BlackBoxSettingsDb?>((
  ref,
) async* {
  final store = ref.watch(localStoreProvider);
  yield (await store.load()).blackBoxSettings;
  await for (final section in store.changes) {
    if (section == 'blackBoxSettings') {
      yield (await store.load()).blackBoxSettings;
    }
  }
});

final hiddenAppsProvider =
    AsyncNotifierProvider<HiddenAppsNotifier, List<HiddenAppDb>>(
      HiddenAppsNotifier.new,
    );

class HiddenAppsNotifier extends AsyncNotifier<List<HiddenAppDb>> {
  @override
  Future<List<HiddenAppDb>> build() async {
    final db = await ref.read(localStoreProvider).load();
    return List<HiddenAppDb>.unmodifiable(db.hiddenApps);
  }

  Future<void> _load() async {
    final db = await ref.read(localStoreProvider).load();
    state = AsyncValue.data(List<HiddenAppDb>.unmodifiable(db.hiddenApps));
  }

  Future<void> hideApp(AppInfo app) async {
    final key = appIdentityKey(app);
    await ref.read(localStoreProvider).update('hiddenApps', (db) {
      db.hiddenApps.removeWhere((e) => e.packageName == key);
      db.hiddenApps.add(
        HiddenAppDb()
          ..packageName = key
          ..appName = app.name
          ..icon = app.icon,
      );
    });
    await _load();
  }

  Future<void> unhideApp(String packageName) async {
    await ref.read(localStoreProvider).update('hiddenApps', (db) {
      db.hiddenApps.removeWhere((e) => e.packageName == packageName);
    });
    await _load();
  }

  Future<void> refresh() async => _load();
}

final blackBoxNotifierProvider = Provider<BlackBoxNotifier>(
  (ref) => BlackBoxNotifier(ref),
);

class BlackBoxNotifier {
  BlackBoxNotifier(this.ref);
  final Ref ref;

  Future<bool> isPasswordSet() async {
    final pro = await ref.read(proConfigProvider.future);
    if (pro.primaryPinSlot != null) return true;
    final db = await ref.read(localStoreProvider).load();
    final settings = db.blackBoxSettings;
    return settings != null && settings.passwordHash.isNotEmpty;
  }

  Future<void> setPassword(String pin) async {
    await ref.read(proConfigProvider.notifier).setPrimaryPin(pin);
    await ref.read(localStoreProvider).update('blackBoxSettings', (db) {
      db.blackBoxSettings = BlackBoxSettingsDb()
        ..id = 1
        ..passwordHash = 'pbkdf2_v1'
        ..isEnabled = true;
    });
  }

  Future<bool> verifyPassword(String pin) async {
    final persona = await verifyPersona(pin);
    return persona == VaultPersona.primary;
  }

  Future<Duration> getLockoutRemaining() async {
    final pro = await ref.read(proConfigProvider.future);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    return pro.lockoutState.remaining(nowMs);
  }

  Future<VaultPersona> verifyPersona(String pin) async {
    final pro = await ref.read(proConfigProvider.future);
    final proNotifier = ref.read(proConfigProvider.notifier);
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    if (pro.lockoutState.isLocked(nowMs)) {
      return VaultPersona.none;
    }

    if (pro.primaryPinSlot == null) {
      final db = await ref.read(localStoreProvider).load();
      final legacy = db.blackBoxSettings;
      if (legacy != null &&
          legacy.passwordHash.isNotEmpty &&
          legacy.passwordHash != 'pbkdf2_v1') {
        if (VaultSecurity.verifyLegacySha256(pin, legacy.passwordHash)) {
          await setPassword(pin);
          return VaultPersona.primary;
        }
        final nextLock = pro.lockoutState.recordFailure(nowMs);
        await proNotifier.updateLockout(nextLock);
        await proNotifier.appendAudit(
          nextLock.isLocked(nowMs) ? 'lockout' : 'failed_pin',
          nextLock.failedAttempts,
        );
        return VaultPersona.none;
      }
    }

    final persona = await VaultSecurity.verifyDualPersona(
      pin,
      primary: pro.primaryPinSlot,
      decoy: pro.decoyPinSlot,
    );

    if (persona != VaultPersona.none) {
      if (pro.lockoutState.failedAttempts > 0 ||
          pro.lockoutState.lockedUntilMs > 0) {
        await proNotifier.updateLockout(const VaultLockoutState());
      }
      return persona;
    }

    final nextLock = pro.lockoutState.recordFailure(nowMs);
    await proNotifier.updateLockout(nextLock);
    await proNotifier.appendAudit(
      nextLock.isLocked(nowMs) ? 'lockout' : 'failed_pin',
      nextLock.failedAttempts,
    );
    return VaultPersona.none;
  }
}

final groupedAppsProvider = Provider<Map<String, List<AppInfo>>>((ref) {
  final sortedApps = [...ref.watch(displayAppsProvider)]
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  final grouped = <String, List<AppInfo>>{};
  for (final app in sortedApps) {
    final name = app.name.trim();
    final first = name.isEmpty ? '#' : name[0].toUpperCase();
    final letter = RegExp(r'^[A-Z]$').hasMatch(first) ? first : '#';
    grouped.putIfAbsent(letter, () => <AppInfo>[]).add(app);
  }

  final keys = grouped.keys.toList()
    ..sort((a, b) {
      if (a == '#') return 1;
      if (b == '#') return -1;
      return a.compareTo(b);
    });

  return {
    for (final key in keys)
      key: List<AppInfo>.unmodifiable(grouped[key] ?? const <AppInfo>[]),
  };
});

final searchQueryProvider = StateProvider<String>((ref) => '');

final layoutAdjustModeProvider = StateProvider<bool>((ref) => false);

final displayAppsProvider = Provider<List<AppInfo>>((ref) {
  final apps = ref.watch(appListProvider).valueOrNull ?? const <AppInfo>[];
  final customNames =
      ref.watch(customAppNamesProvider).valueOrNull ?? const <String, String>{};
  final hiddenAppsAsync = ref.watch(hiddenAppsProvider);

  // Wait for hidden apps to load to prevent flicker of hidden apps on cold start.
  if (hiddenAppsAsync.isLoading && !hiddenAppsAsync.hasValue) {
    return const <AppInfo>[];
  }
  final hiddenApps = hiddenAppsAsync.valueOrNull ?? const <HiddenAppDb>[];
  final hiddenPackages = hiddenApps.map((h) => h.packageName).toSet();

  return apps
      .where((app) => !identityCollectionContainsApp(hiddenPackages, app))
      .map((app) {
        final custom =
            customNames[appIdentityKey(app)] ?? customNames[app.packageName];
        if (custom == null || custom.trim().isEmpty) {
          return app;
        }
        return app.copyWith(name: custom);
      })
      .toList(growable: false);
});

final filteredAppsProvider = Provider<List<AppInfo>>((ref) {
  final apps = ref.watch(displayAppsProvider);
  final query = ref.watch(searchQueryProvider).trim().toLowerCase();

  if (query.isEmpty) return apps;

  return apps.where((app) => app.name.toLowerCase().contains(query)).toList();
});

final appListProvider = AsyncNotifierProvider<AppListNotifier, List<AppInfo>>(
  AppListNotifier.new,
);

class AppListNotifier extends AsyncNotifier<List<AppInfo>> {
  StreamSubscription<AppEvent>? _appEventSubscription;

  @override
  Future<List<AppInfo>> build() async {
    final service = ref.read(appServiceProvider);
    _appEventSubscription = service.watchAppEvents().listen((event) {
      if (event.type == 'packages_changed') {
        unawaited(refreshApps());
      }
    });

    ref.onDispose(() => _appEventSubscription?.cancel());

    final cachedApps = await _loadPersistedApps();
    if (cachedApps.isNotEmpty) {
      state = AsyncValue.data(cachedApps);
      unawaited(refreshApps());
      return cachedApps;
    }

    return refreshApps();
  }

  Future<List<AppInfo>> _loadPersistedApps() async {
    final db = await ref.read(localStoreProvider).load();
    final persisted = [...db.apps]
      ..sort((a, b) => a.position.compareTo(b.position));
    return persisted
        .map(
          (row) => appInfoFromDbRow(
            storedIdentity: row.packageName,
            name: row.appName,
            icon: row.icon,
          ),
        )
        .toList(growable: false);
  }

  bool _matchesPersistedOrderAndNames(
    List<AppInfoDb> persisted,
    List<AppInfo> apps,
  ) {
    if (persisted.length != apps.length) return false;
    for (var i = 0; i < persisted.length; i++) {
      if (persisted[i].packageName != appIdentityKey(apps[i]) ||
          persisted[i].appName != apps[i].name) {
        return false;
      }
    }
    return true;
  }

  Future<List<AppInfo>> refreshApps() async {
    try {
      final store = ref.read(localStoreProvider);
      final service = ref.read(appServiceProvider);

      final installedApps = await service.getInstalledApps();
      final uniqueInstalledByIdentity = <String, AppInfo>{};
      for (final app in installedApps) {
        final packageName = app.packageName.trim();
        final identity = appIdentityKey(app).trim();
        if (packageName.isEmpty || identity.isEmpty) continue;
        uniqueInstalledByIdentity.putIfAbsent(identity, () => app);
      }
      final uniqueInstalledApps = uniqueInstalledByIdentity.values.toList();

      final db = await store.load();
      final persisted = [...db.apps]
        ..sort((a, b) => a.position.compareTo(b.position));

      if (uniqueInstalledApps.isEmpty && persisted.isNotEmpty) {
        final fallback = await _loadPersistedApps();
        state = AsyncValue.data(fallback);
        return fallback;
      }

      final installedByIdentity = <String, AppInfo>{
        for (final app in uniqueInstalledApps) appIdentityKey(app): app,
      };

      final orderedApps = <AppInfo>[];
      final seenIdentities = <String>{};

      for (final persistedApp in persisted) {
        final installed = installedByIdentity[persistedApp.packageName];
        if (installed != null) {
          orderedApps.add(installed);
          seenIdentities.add(appIdentityKey(installed));
        }
      }

      for (final app in uniqueInstalledApps) {
        if (!seenIdentities.contains(appIdentityKey(app))) {
          orderedApps.add(app);
        }
      }

      final dedupedOrderedApps = <AppInfo>[];
      final dedupedIdentities = <String>{};
      for (final app in orderedApps) {
        if (dedupedIdentities.add(appIdentityKey(app))) {
          dedupedOrderedApps.add(app);
        }
      }

      if (!_matchesPersistedOrderAndNames(persisted, dedupedOrderedApps)) {
        await store.update('apps', (nextDb) {
          nextDb.apps = [
            for (var i = 0; i < dedupedOrderedApps.length; i++)
              AppInfoDb()
                ..packageName = appIdentityKey(dedupedOrderedApps[i])
                ..appName = dedupedOrderedApps[i].name
                ..icon = dedupedOrderedApps[i].icon
                ..position = i,
          ];
        });
      }

      await ref
          .read(dockAppsProvider.notifier)
          .syncWithInstalledApps(dedupedOrderedApps);

      state = AsyncValue.data(dedupedOrderedApps);
      return dedupedOrderedApps;
    } catch (_) {
      final current = state.valueOrNull;
      if (current != null && current.isNotEmpty) {
        return current;
      }

      try {
        final fallback = await _loadPersistedApps();
        if (fallback.isNotEmpty) {
          state = AsyncValue.data(fallback);
        }
        return fallback;
      } catch (_) {
        return current ?? const <AppInfo>[];
      }
    }
  }

  Future<void> reorderApps(int oldIndex, int newIndex) async {
    final current = [...(state.value ?? await refreshApps())];
    if (oldIndex < 0 || oldIndex >= current.length) return;
    if (newIndex < 0 || newIndex >= current.length) return;

    final item = current.removeAt(oldIndex);
    current.insert(newIndex, item);

    state = AsyncValue.data(current);

    final order = {
      for (var i = 0; i < current.length; i++) appIdentityKey(current[i]): i,
    };
    await ref.read(localStoreProvider).update('apps', (db) {
      for (final row in db.apps) {
        final idx = order[row.packageName];
        if (idx != null) row.position = idx;
      }
    });
  }
}

final dockAppsProvider =
    StateNotifierProvider<DockAppsNotifier, List<AppInfo?>>(
      (ref) => DockAppsNotifier(ref),
    );

class DockAppsNotifier extends StateNotifier<List<AppInfo?>> {
  DockAppsNotifier(this.ref) : super(List<AppInfo?>.filled(5, null)) {
    unawaited(_init());
  }

  final Ref ref;

  Future<void> _init() async {
    final db = await ref.read(localStoreProvider).load();
    final persisted = [...db.dockApps]
      ..sort((a, b) => a.position.compareTo(b.position));
    final next = List<AppInfo?>.filled(5, null, growable: false);
    for (final dock in persisted) {
      if (dock.position >= 0 && dock.position < 5) {
        next[dock.position] = appInfoFromDbRow(
          storedIdentity: dock.packageName,
          name: dock.appName,
          icon: dock.icon,
        );
      }
    }
    state = next;
  }

  Future<void> addToDock(AppInfo app, int position) async {
    if (position < 0 || position >= 5) return;

    final next = [...state];
    for (var i = 0; i < next.length; i++) {
      if (next[i] != null && appIdentityKey(next[i]!) == appIdentityKey(app)) {
        next[i] = null;
      }
    }
    next[position] = app;
    state = next;

    await _persistState(next);
  }

  Future<void> removeFromDock(int position) async {
    if (position < 0 || position >= 5) return;

    final next = [...state]..[position] = null;
    state = next;

    await _persistState(next);
  }

  Future<void> syncWithInstalledApps(List<AppInfo> installedApps) async {
    final installedByIdentity = {
      for (final app in installedApps) appIdentityKey(app): app,
    };

    final next = List<AppInfo?>.filled(5, null, growable: false);
    for (var i = 0; i < state.length; i++) {
      final docked = state[i];
      if (docked == null) continue;
      next[i] = installedByIdentity[appIdentityKey(docked)];
    }

    if (_sameDock(state, next)) {
      return;
    }

    state = next;
    await _persistState(next);
  }

  bool _sameDock(List<AppInfo?> a, List<AppInfo?> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final aKey = a[i] == null ? null : appIdentityKey(a[i]!);
      final bKey = b[i] == null ? null : appIdentityKey(b[i]!);
      if (aKey != bKey) {
        return false;
      }
    }
    return true;
  }

  Future<void> _persistState(List<AppInfo?> next) async {
    await ref.read(localStoreProvider).update('dockApps', (db) {
      final seenIdentities = <String>{};
      final items = <DockApp>[];
      for (var i = 0; i < next.length; i++) {
        final app = next[i];
        if (app == null || !seenIdentities.add(appIdentityKey(app))) continue;
        items.add(
          DockApp()
            ..packageName = appIdentityKey(app)
            ..appName = app.name
            ..icon = app.icon
            ..position = i,
        );
      }
      db.dockApps = items;
    });
  }
}

final wallpaperNotifierProvider = Provider<WallpaperNotifier>(
  (ref) => WallpaperNotifier(ref),
);

class WallpaperNotifier {
  WallpaperNotifier(this.ref);

  final Ref ref;

  Future<void> _refreshWallpaperWithRetry() async {
    ref.invalidate(wallpaperBytesProvider);
    try {
      await ref.read(wallpaperBytesProvider.future);
    } catch (_) {
      // Ignore transient failures from native wallpaper provider.
    }
  }

  Future<bool> setWallpaperFromImagePath(String path) async {
    final result = await _saveWallpaperOverrideFromPath(path);
    if (result) {
      await _refreshWallpaperWithRetry();
    }
    return result;
  }

  Future<bool> resetWallpaper() async {
    await _clearWallpaperOverrideFile();

    final service = ref.read(appServiceProvider);
    final result = await service.resetWallpaperToDefault();
    await _refreshWallpaperWithRetry();
    return result;
  }
}

final settingsNotifierProvider = Provider<SettingsNotifier>(
  (ref) => SettingsNotifier(ref),
);

class SettingsNotifier {
  SettingsNotifier(this.ref);

  final Ref ref;

  Future<void> _update(void Function(SettingsDb s) mutate) =>
      ref.read(localStoreProvider).update('settings', (db) => mutate(db.settings));

  Future<void> updateClockStyle(String style) =>
      _update((s) => s.clockStyle = style);

  Future<void> updateShowWeatherWidget(bool enabled) =>
      _update((s) => s.showWeatherWidget = enabled);

  Future<void> updateFontScale(double scale) =>
      _update((s) => s.fontScaleFactor = scale);

  Future<void> updateClockSpacing(double spacing) =>
      _update((s) => s.clockSpacing = spacing);

  Future<void> updateFavoritesSpacing(double spacing) =>
      _update((s) => s.favoritesSpacing = spacing);

  Future<void> updateSidebarSpacing(double spacing) =>
      _update((s) => s.sidebarSpacing = spacing);

  Future<void> updateSidebarHorizontalOffset(double offset) =>
      _update((s) => s.sidebarHorizontalOffset = offset);

  Future<void> setLeftWidgetSlot(int? widgetId) =>
      _update((s) => s.leftWidgetSlotId = widgetId);

  Future<void> setRightWidgetSlot(int? widgetId) =>
      _update((s) => s.rightWidgetSlotId = widgetId);
}

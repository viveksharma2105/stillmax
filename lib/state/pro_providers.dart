import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/app_service.dart';
import '../services/gesture_recognizer.dart';
import '../services/habit_engine.dart';
import '../services/pro_store.dart';
import '../services/vault_security.dart';
import '../theme/app_theme.dart';
import '../widgets/calm_pause_dialog.dart';
import 'app_list_provider.dart';

final proStoreProvider = Provider<ProStore>((ref) => ProStore());

final proConfigProvider = AsyncNotifierProvider<ProConfigNotifier, ProConfig>(
  ProConfigNotifier.new,
);

class AccentPalette {
  const AccentPalette({
    required this.primary,
    required this.secondary,
    required this.topScrimAlpha,
    required this.isBusyTop,
  });

  final Color primary;
  final Color secondary;
  final double topScrimAlpha;
  final bool isBusyTop;
}

class ProConfigNotifier extends AsyncNotifier<ProConfig> {
  static const int _maxHistory = 500;
  static const int _maxAudit = 50;

  @override
  Future<ProConfig> build() async {
    final store = ref.read(proStoreProvider);
    final config = await store.load();
    unawaited(_mergeNativeUsageEvents(config));
    return config;
  }

  Future<ProConfig> _current() async {
    return state.valueOrNull ?? await ref.read(proStoreProvider).load();
  }

  Future<void> _commit(ProConfig next) async {
    state = AsyncValue.data(next);
    await ref.read(proStoreProvider).save(next);
  }

  Future<void> _mergeNativeUsageEvents(ProConfig base) async {
    try {
      final service = ref.read(appServiceProvider);
      if (!await service.hasUsageStatsAccess()) return;
      final sinceMs = DateTime.now()
          .subtract(const Duration(days: 5))
          .millisecondsSinceEpoch;
      final events = await service.getUsageEvents(sinceMs: sinceMs);
      if (events.isEmpty) return;

      final existingKeys = {
        for (final e in base.launchHistory)
          '${e.packageName}@${e.timestampMs ~/ 1000}',
      };
      final merged = [...base.launchHistory];
      for (final e in events) {
        final key = '${e.packageName}@${e.timestampMs ~/ 1000}';
        if (existingKeys.add(key)) {
          merged.add(
            LaunchEventRecord(
              packageName: e.packageName,
              timestampMs: e.timestampMs,
            ),
          );
        }
      }
      merged.sort((a, b) => a.timestampMs.compareTo(b.timestampMs));
      final trimmed = merged.length > _maxHistory
          ? merged.sublist(merged.length - _maxHistory)
          : merged;
      final latest = await _current();
      await _commit(latest.copyWith(launchHistory: trimmed));
    } catch (_) {
      // Usage stats are strictly optional.
    }
  }

  Future<void> refreshUsageStats() async {
    final current = await _current();
    await _mergeNativeUsageEvents(current);
  }

  Future<void> updateVisualSettings({
    bool? adaptiveAccentEnabled,
    bool? liquidGlassEnabled,
    bool? reducedBlurMode,
    bool? actionGhostEnabled,
    bool? gestureOrbEnabled,
    bool? ambientAuroraEnabled,
    bool? biometricUnlockEnabled,
  }) async {
    final current = await _current();
    await _commit(
      current.copyWith(
        adaptiveAccentEnabled: adaptiveAccentEnabled,
        liquidGlassEnabled: liquidGlassEnabled,
        reducedBlurMode: reducedBlurMode,
        actionGhostEnabled: actionGhostEnabled,
        gestureOrbEnabled: gestureOrbEnabled,
        ambientAuroraEnabled: ambientAuroraEnabled,
        biometricUnlockEnabled: biometricUnlockEnabled,
      ),
    );
  }

  Future<void> setFocusMode(FocusMode mode) async {
    final current = await _current();
    await _commit(current.copyWith(focusMode: mode));
  }

  Future<void> setWeatherStyle(String style) async {
    final current = await _current();
    await _commit(current.copyWith(weatherStyle: style));
  }

  Future<void> setThemeMode(StillmaxThemeMode mode) async {
    final current = await _current();
    await _commit(current.copyWith(themeMode: mode.name));
  }

  Future<void> cycleFocusMode() async {
    final current = await _current();
    await _commit(current.copyWith(focusMode: current.focusMode.next));
  }

  Future<void> toggleDistractionPackage(String packageName) async {
    final current = await _current();
    final next = {...current.distractionPackages};
    if (!next.add(packageName)) {
      next.remove(packageName);
    }
    await _commit(current.copyWith(distractionPackages: next));
  }

  Future<void> toggleFrictionPackage(String packageName) async {
    final current = await _current();
    final next = {...current.frictionPackages};
    if (!next.add(packageName)) {
      next.remove(packageName);
    }
    await _commit(current.copyWith(frictionPackages: next));
  }

  Future<void> setFrictionThreshold(int threshold) async {
    final current = await _current();
    await _commit(current.copyWith(frictionThreshold: threshold.clamp(2, 12)));
  }

  Future<void> recordLaunch(String packageName) async {
    if (packageName.trim().isEmpty) return;
    final current = await _current();
    final updated = [
      ...current.launchHistory,
      LaunchEventRecord(
        packageName: packageName,
        timestampMs: DateTime.now().millisecondsSinceEpoch,
      ),
    ];
    final trimmed = updated.length > _maxHistory
        ? updated.sublist(updated.length - _maxHistory)
        : updated;
    await _commit(current.copyWith(launchHistory: trimmed));
  }

  Future<void> saveGestureBinding(GestureBinding binding) async {
    final current = await _current();
    final next = [
      for (final g in current.gestureBindings)
        if (g.id != binding.id) g,
      binding,
    ];
    await _commit(current.copyWith(gestureBindings: next));
  }

  Future<void> deleteGestureBinding(String id) async {
    final current = await _current();
    final next = current.gestureBindings.where((g) => g.id != id).toList();
    await _commit(current.copyWith(gestureBindings: next));
  }

  Future<void> resetGesturesToDefaults() async {
    final current = await _current();
    await _commit(
      current.copyWith(gestureBindings: DollarOneRecognizer.defaultBindings()),
    );
  }

  Future<void> toggleDecoyPackage(String packageName) async {
    final current = await _current();
    final next = {...current.decoyPackages};
    if (!next.add(packageName)) {
      next.remove(packageName);
    }
    await _commit(current.copyWith(decoyPackages: next));
  }

  Future<void> setPrimaryPin(String pin) async {
    final slot = await VaultSecurity.createSlot(pin);
    final current = await _current();
    await _commit(
      current.copyWith(
        primaryPinSlot: slot,
        lockoutState: const VaultLockoutState(),
      ),
    );
  }

  Future<void> setDecoyPin(String pin) async {
    final slot = await VaultSecurity.createSlot(pin);
    final current = await _current();
    await _commit(current.copyWith(decoyPinSlot: slot));
  }

  Future<void> clearDecoyPin() async {
    final current = await _current();
    await _commit(current.copyWith(clearDecoyPinSlot: true));
  }

  Future<void> appendAudit(String event, int attemptCount) async {
    final current = await _current();
    final nextLog = [
      VaultAuditEntry(
        timestampMs: DateTime.now().millisecondsSinceEpoch,
        event: event,
        attemptCount: attemptCount,
      ),
      ...current.auditLog,
    ];
    final trimmed = nextLog.length > _maxAudit
        ? nextLog.sublist(0, _maxAudit)
        : nextLog;
    await _commit(current.copyWith(auditLog: trimmed));
  }

  Future<void> updateLockout(VaultLockoutState lockoutState) async {
    final current = await _current();
    await _commit(current.copyWith(lockoutState: lockoutState));
  }

  Future<void> clearAuditLog() async {
    final current = await _current();
    await _commit(current.copyWith(auditLog: const <VaultAuditEntry>[]));
  }

  Future<void> importBackupJson(String rawJson) async {
    final current = await _current();
    final merged = current.mergeBackupJsonString(rawJson);
    await _commit(merged);
  }
}

final wallpaperPaletteProvider = FutureProvider<WallpaperPalette?>((ref) async {
  // Re-evaluate whenever wallpaper bytes change.
  ref.watch(wallpaperBytesProvider);
  final service = ref.watch(appServiceProvider);
  return service.getWallpaperPalette();
});

final accentPaletteProvider = Provider<AccentPalette>((ref) {
  final pro = ref.watch(proConfigProvider).valueOrNull;
  final adaptiveEnabled = pro?.adaptiveAccentEnabled ?? true;
  final palette = ref.watch(wallpaperPaletteProvider).valueOrNull;

  if (!adaptiveEnabled || palette == null) {
    return const AccentPalette(
      primary: AppColors.primary,
      secondary: AppColors.secondary,
      topScrimAlpha: 0.40,
      isBusyTop: false,
    );
  }

  final scrim = (0.34 + palette.topLuminance * 0.34 + (palette.isBusyTop ? 0.12 : 0.0))
      .clamp(0.32, 0.72);
  return AccentPalette(
    primary: Color(palette.primaryColorValue),
    secondary: Color(palette.secondaryColorValue),
    topScrimAlpha: scrim,
    isBusyTop: palette.isBusyTop,
  );
});

final actionGhostsProvider = StreamProvider<List<ActionGhost>>((ref) async* {
  final enabled =
      ref.watch(proConfigProvider).valueOrNull?.actionGhostEnabled ?? true;
  if (!enabled) {
    yield const <ActionGhost>[];
    return;
  }

  final service = ref.watch(appServiceProvider);
  final controller = StreamController<List<ActionGhost>>();
  Timer? pruneTimer;

  Future<void> emitLatest() async {
    if (controller.isClosed) return;
    final list = await service.getActionGhosts();
    if (!controller.isClosed) {
      controller.add(list);
    }
    pruneTimer?.cancel();
    final hasOtp = list.any((g) => g.isOtp);
    if (hasOtp) {
      pruneTimer = Timer(const Duration(seconds: 2), () {
        unawaited(emitLatest());
      });
    }
  }

  unawaited(emitLatest());
  final sub = service.onGhostUpdate.listen(
    (_) => unawaited(emitLatest()),
    onError: (_) {},
  );

  ref.onDispose(() {
    pruneTimer?.cancel();
    unawaited(sub.cancel());
    unawaited(controller.close());
  });

  yield* controller.stream;
});

final frecencyScoresProvider = Provider<Map<String, double>>((ref) {
  final history =
      ref.watch(proConfigProvider).valueOrNull?.launchHistory ?? const [];
  return HabitEngine.computeFrecency(history);
});

final sessionCapsulesProvider = Provider<List<SessionCapsule>>((ref) {
  final history =
      ref.watch(proConfigProvider).valueOrNull?.launchHistory ?? const [];
  return HabitEngine.buildSessionCapsules(history);
});

final activeVaultPersonaProvider = StateProvider<VaultPersona>(
  (ref) => VaultPersona.primary,
);

/// Launches an app with optional Adaptive Impulse Friction pause and records
/// the launch locally for frecency & Session Capsules.
Future<bool> smartLaunchApp(
  BuildContext context,
  WidgetRef ref,
  AppInfo app,
) async {
  final pro = ref.read(proConfigProvider).valueOrNull;
  if (pro != null) {
    final check = HabitEngine.evaluateImpulse(
      packageName: app.packageName,
      events: pro.launchHistory,
      frictionPackages: pro.frictionPackages,
      thresholdOpens: pro.frictionThreshold,
    );
    if (check.shouldPause && context.mounted) {
      final proceed = await showCalmPauseDialog(
        context,
        appName: app.name,
        opensInWindow: check.opensInWindow,
        windowMinutes: check.windowMinutes,
      );
      if (!proceed) {
        return false;
      }
    }
  }

  unawaited(ref.read(proConfigProvider.notifier).recordLaunch(app.packageName));
  return ref.read(appServiceProvider).launchApp(app);
}

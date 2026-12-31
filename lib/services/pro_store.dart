import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'gesture_recognizer.dart';
import 'habit_engine.dart';
import 'vault_security.dart';

/// Versioned atomic JSON persistence for Stillmax Pro features.
/// Deliberately decoupled from Isar 3 schema generation so we stay
/// codegen-safe on Dart 3.13 while keeping existing user data intact.
class ProConfig {
  const ProConfig({
    this.schemaVersion = 1,
    this.adaptiveAccentEnabled = true,
    this.liquidGlassEnabled = true,
    this.reducedBlurMode = false,
    this.actionGhostEnabled = true,
    this.gestureOrbEnabled = true,
    this.ambientAuroraEnabled = true,
    this.biometricUnlockEnabled = true,
    this.weatherStyle = 'glass_card',
    this.themeMode = 'dark',
    this.focusMode = FocusMode.all,
    this.distractionPackages = const <String>{},
    this.frictionPackages = const <String>{},
    this.frictionThreshold = 3,
    this.gestureBindings = const <GestureBinding>[],
    this.launchHistory = const <LaunchEventRecord>[],
    this.primaryPinSlot,
    this.decoyPinSlot,
    this.decoyPackages = const <String>{},
    this.lockoutState = const VaultLockoutState(),
    this.auditLog = const <VaultAuditEntry>[],
  });

  final int schemaVersion;
  final bool adaptiveAccentEnabled;
  final bool liquidGlassEnabled;
  final bool reducedBlurMode;
  final bool actionGhostEnabled;
  final bool gestureOrbEnabled;
  final bool ambientAuroraEnabled;
  final bool biometricUnlockEnabled;
  final String weatherStyle;
  final String themeMode;
  final FocusMode focusMode;
  final Set<String> distractionPackages;
  final Set<String> frictionPackages;
  final int frictionThreshold;
  final List<GestureBinding> gestureBindings;
  final List<LaunchEventRecord> launchHistory;
  final PinSlot? primaryPinSlot;
  final PinSlot? decoyPinSlot;
  final Set<String> decoyPackages;
  final VaultLockoutState lockoutState;
  final List<VaultAuditEntry> auditLog;

  factory ProConfig.defaults() => ProConfig(
    gestureBindings: DollarOneRecognizer.defaultBindings(),
  );

  ProConfig copyWith({
    bool? adaptiveAccentEnabled,
    bool? liquidGlassEnabled,
    bool? reducedBlurMode,
    bool? actionGhostEnabled,
    bool? gestureOrbEnabled,
    bool? ambientAuroraEnabled,
    bool? biometricUnlockEnabled,
    String? weatherStyle,
    String? themeMode,
    FocusMode? focusMode,
    Set<String>? distractionPackages,
    Set<String>? frictionPackages,
    int? frictionThreshold,
    List<GestureBinding>? gestureBindings,
    List<LaunchEventRecord>? launchHistory,
    PinSlot? primaryPinSlot,
    bool clearPrimaryPinSlot = false,
    PinSlot? decoyPinSlot,
    bool clearDecoyPinSlot = false,
    Set<String>? decoyPackages,
    VaultLockoutState? lockoutState,
    List<VaultAuditEntry>? auditLog,
  }) {
    return ProConfig(
      schemaVersion: schemaVersion,
      adaptiveAccentEnabled:
          adaptiveAccentEnabled ?? this.adaptiveAccentEnabled,
      liquidGlassEnabled: liquidGlassEnabled ?? this.liquidGlassEnabled,
      reducedBlurMode: reducedBlurMode ?? this.reducedBlurMode,
      actionGhostEnabled: actionGhostEnabled ?? this.actionGhostEnabled,
      gestureOrbEnabled: gestureOrbEnabled ?? this.gestureOrbEnabled,
      ambientAuroraEnabled: ambientAuroraEnabled ?? this.ambientAuroraEnabled,
      biometricUnlockEnabled:
          biometricUnlockEnabled ?? this.biometricUnlockEnabled,
      weatherStyle: weatherStyle ?? this.weatherStyle,
      themeMode: themeMode ?? this.themeMode,
      focusMode: focusMode ?? this.focusMode,
      distractionPackages: distractionPackages ?? this.distractionPackages,
      frictionPackages: frictionPackages ?? this.frictionPackages,
      frictionThreshold: frictionThreshold ?? this.frictionThreshold,
      gestureBindings: gestureBindings ?? this.gestureBindings,
      launchHistory: launchHistory ?? this.launchHistory,
      primaryPinSlot: clearPrimaryPinSlot
          ? null
          : (primaryPinSlot ?? this.primaryPinSlot),
      decoyPinSlot: clearDecoyPinSlot
          ? null
          : (decoyPinSlot ?? this.decoyPinSlot),
      decoyPackages: decoyPackages ?? this.decoyPackages,
      lockoutState: lockoutState ?? this.lockoutState,
      auditLog: auditLog ?? this.auditLog,
    );
  }

  /// Export-safe JSON (excludes secret PIN slots & audit logs by default).
  Map<String, dynamic> toBackupJson() => {
    'schemaVersion': schemaVersion,
    'adaptiveAccentEnabled': adaptiveAccentEnabled,
    'liquidGlassEnabled': liquidGlassEnabled,
    'reducedBlurMode': reducedBlurMode,
    'actionGhostEnabled': actionGhostEnabled,
    'gestureOrbEnabled': gestureOrbEnabled,
    'ambientAuroraEnabled': ambientAuroraEnabled,
    'biometricUnlockEnabled': biometricUnlockEnabled,
    'weatherStyle': weatherStyle,
    'themeMode': themeMode,
    'focusMode': focusMode.name,
    'distractionPackages': distractionPackages.toList()..sort(),
    'frictionPackages': frictionPackages.toList()..sort(),
    'frictionThreshold': frictionThreshold,
    'gestureBindings': gestureBindings.map((g) => g.toJson()).toList(),
  };

  Map<String, dynamic> toJson() => {
    ...toBackupJson(),
    'launchHistory': launchHistory.map((e) => e.toJson()).toList(),
    if (primaryPinSlot != null) 'primaryPinSlot': primaryPinSlot!.toJson(),
    if (decoyPinSlot != null) 'decoyPinSlot': decoyPinSlot!.toJson(),
    'decoyPackages': decoyPackages.toList()..sort(),
    'lockoutState': lockoutState.toJson(),
    'auditLog': auditLog.map((e) => e.toJson()).toList(),
  };

  factory ProConfig.fromJson(Map<String, dynamic> json) {
    final version = (json['schemaVersion'] as num?)?.toInt() ?? 1;
    if (version < 1 || version > 1) {
      throw FormatException('Unsupported ProConfig schemaVersion: $version');
    }

    FocusMode parseMode(String? raw) {
      return switch (raw) {
        'deepWork' => FocusMode.deepWork,
        'night' => FocusMode.night,
        _ => FocusMode.all,
      };
    }

    Set<String> parseSet(dynamic raw) {
      if (raw is! List) return const <String>{};
      return raw
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toSet();
    }

    final rawGestures = json['gestureBindings'];
    final gestures = rawGestures is List
        ? rawGestures
              .whereType<Map<dynamic, dynamic>>()
              .map((m) => GestureBinding.fromJson(Map<String, dynamic>.from(m)))
              .where((g) => g.id.isNotEmpty && g.points.length >= 2)
              .toList(growable: false)
        : DollarOneRecognizer.defaultBindings();

    final rawHistory = json['launchHistory'];
    final history = rawHistory is List
        ? rawHistory
              .whereType<Map<dynamic, dynamic>>()
              .map(
                (m) => LaunchEventRecord.fromJson(Map<String, dynamic>.from(m)),
              )
              .where((e) => e.packageName.isNotEmpty && e.timestampMs > 0)
              .toList(growable: false)
        : const <LaunchEventRecord>[];

    final rawAudit = json['auditLog'];
    final audit = rawAudit is List
        ? rawAudit
              .whereType<Map<dynamic, dynamic>>()
              .map((m) => VaultAuditEntry.fromJson(Map<String, dynamic>.from(m)))
              .toList(growable: false)
        : const <VaultAuditEntry>[];

    PinSlot? parseSlot(dynamic raw) {
      if (raw is! Map) return null;
      final slot = PinSlot.fromJson(Map<String, dynamic>.from(raw));
      if (slot.saltBase64.isEmpty || slot.hashBase64.isEmpty) return null;
      return slot;
    }

    final rawLockout = json['lockoutState'];
    final lockout = rawLockout is Map
        ? VaultLockoutState.fromJson(Map<String, dynamic>.from(rawLockout))
        : const VaultLockoutState();

    return ProConfig(
      schemaVersion: version,
      adaptiveAccentEnabled: json['adaptiveAccentEnabled'] != false,
      liquidGlassEnabled: json['liquidGlassEnabled'] != false,
      reducedBlurMode: json['reducedBlurMode'] == true,
      actionGhostEnabled: json['actionGhostEnabled'] != false,
      gestureOrbEnabled: json['gestureOrbEnabled'] != false,
      ambientAuroraEnabled: json['ambientAuroraEnabled'] != false,
      biometricUnlockEnabled: json['biometricUnlockEnabled'] != false,
      weatherStyle: json['weatherStyle']?.toString().isNotEmpty == true
          ? json['weatherStyle'].toString()
          : 'glass_card',
      themeMode: switch (json['themeMode']?.toString()) {
        'light' => 'light',
        'amoled' => 'amoled',
        _ => 'dark',
      },
      focusMode: parseMode(json['focusMode']?.toString()),
      distractionPackages: parseSet(json['distractionPackages']),
      frictionPackages: parseSet(json['frictionPackages']),
      frictionThreshold: ((json['frictionThreshold'] as num?)?.toInt() ?? 3)
          .clamp(2, 12),
      gestureBindings: gestures.isNotEmpty
          ? gestures
          : DollarOneRecognizer.defaultBindings(),
      launchHistory: history,
      primaryPinSlot: parseSlot(json['primaryPinSlot']),
      decoyPinSlot: parseSlot(json['decoyPinSlot']),
      decoyPackages: parseSet(json['decoyPackages']),
      lockoutState: lockout,
      auditLog: audit,
    );
  }

  /// Validates and merges a backup JSON string onto the current config
  /// without wiping vault secrets or launch history.
  ProConfig mergeBackupJsonString(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Backup root must be a JSON object.');
    }
    final imported = ProConfig.fromJson(decoded);
    return copyWith(
      adaptiveAccentEnabled: imported.adaptiveAccentEnabled,
      liquidGlassEnabled: imported.liquidGlassEnabled,
      reducedBlurMode: imported.reducedBlurMode,
      actionGhostEnabled: imported.actionGhostEnabled,
      gestureOrbEnabled: imported.gestureOrbEnabled,
      ambientAuroraEnabled: imported.ambientAuroraEnabled,
      biometricUnlockEnabled: imported.biometricUnlockEnabled,
      weatherStyle: imported.weatherStyle,
      themeMode: imported.themeMode,
      focusMode: imported.focusMode,
      distractionPackages: imported.distractionPackages,
      frictionPackages: imported.frictionPackages,
      frictionThreshold: imported.frictionThreshold,
      gestureBindings: imported.gestureBindings,
    );
  }
}

class ProStore {
  static const String _fileName = 'stillmax_pro_config.json';

  Future<File> _configFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$_fileName');
  }

  Future<ProConfig> load() async {
    try {
      final file = await _configFile();
      if (!await file.exists()) return ProConfig.defaults();
      final text = await file.readAsString();
      if (text.trim().isEmpty) return ProConfig.defaults();
      final decoded = jsonDecode(text);
      if (decoded is! Map<String, dynamic>) return ProConfig.defaults();
      return ProConfig.fromJson(decoded);
    } catch (_) {
      return ProConfig.defaults();
    }
  }

  Future<void> save(ProConfig config) async {
    final file = await _configFile();
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(config.toJson()), flush: true);
    await tmp.rename(file.path);
  }
}

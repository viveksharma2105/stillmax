import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Zero-native-binary atomic JSON local store replacing Isar 3.
/// Eliminates the 4 KB-aligned `libisar.so` Google Play blocker and
/// `build_runner` codegen dependency while keeping writes atomic (tmp + rename)
/// and serialized.
class LocalDbSnapshot {
  LocalDbSnapshot({
    this.schemaVersion = 1,
    SettingsDb? settings,
    this.onboarding,
    this.weatherCache,
    this.iconPack,
    this.blackBoxSettings,
    List<AppInfoDb>? apps,
    List<DockApp>? dockApps,
    List<StarredAppDb>? starredApps,
    List<HiddenAppDb>? hiddenApps,
    List<HomeWidgetDb>? homeWidgets,
    List<PageLayoutDb>? pageLayouts,
    List<FolderDb>? folders,
    List<RecentAppDb>? recents,
    Map<String, String>? customAppNames,
  }) : settings = settings ?? defaultSettingsDb(),
       apps = apps ?? <AppInfoDb>[],
       dockApps = dockApps ?? <DockApp>[],
       starredApps = starredApps ?? <StarredAppDb>[],
       hiddenApps = hiddenApps ?? <HiddenAppDb>[],
       homeWidgets = homeWidgets ?? <HomeWidgetDb>[],
       pageLayouts = pageLayouts ?? <PageLayoutDb>[],
       folders = folders ?? <FolderDb>[],
       recents = recents ?? <RecentAppDb>[],
       customAppNames = customAppNames ?? <String, String>{};

  final int schemaVersion;
  SettingsDb settings;
  OnboardingDb? onboarding;
  WeatherCacheDb? weatherCache;
  IconPackDb? iconPack;
  BlackBoxSettingsDb? blackBoxSettings;
  List<AppInfoDb> apps;
  List<DockApp> dockApps;
  List<StarredAppDb> starredApps;
  List<HiddenAppDb> hiddenApps;
  List<HomeWidgetDb> homeWidgets;
  List<PageLayoutDb> pageLayouts;
  List<FolderDb> folders;
  List<RecentAppDb> recents;
  Map<String, String> customAppNames;

  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'settings': settings.toJson(),
    if (onboarding != null) 'onboarding': onboarding!.toJson(),
    if (weatherCache != null) 'weatherCache': weatherCache!.toJson(),
    if (iconPack != null) 'iconPack': iconPack!.toJson(),
    if (blackBoxSettings != null) 'blackBoxSettings': blackBoxSettings!.toJson(),
    'apps': apps.map((e) => e.toJson()).toList(),
    'dockApps': dockApps.map((e) => e.toJson()).toList(),
    'starredApps': starredApps.map((e) => e.toJson()).toList(),
    'hiddenApps': hiddenApps.map((e) => e.toJson()).toList(),
    'homeWidgets': homeWidgets.map((e) => e.toJson()).toList(),
    'pageLayouts': pageLayouts.map((e) => e.toJson()).toList(),
    'folders': folders.map((e) => e.toJson()).toList(),
    'recents': recents.map((e) => e.toJson()).toList(),
    'customAppNames': customAppNames,
  };

  factory LocalDbSnapshot.fromJson(Map<String, dynamic> json) {
    List<T> parseList<T>(
      dynamic raw,
      T Function(Map<String, dynamic>) mapper,
    ) {
      if (raw is! List) return <T>[];
      return raw
          .whereType<Map<dynamic, dynamic>>()
          .map((m) => mapper(Map<String, dynamic>.from(m)))
          .toList();
    }

    final rawCustom = json['customAppNames'];
    final customMap = <String, String>{};
    if (rawCustom is Map) {
      rawCustom.forEach((k, v) {
        final key = k.toString();
        final val = v.toString();
        if (key.isNotEmpty && val.isNotEmpty) {
          customMap[key] = val;
        }
      });
    }

    return LocalDbSnapshot(
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 1,
      settings: json['settings'] is Map
          ? SettingsDb.fromJson(
              Map<String, dynamic>.from(json['settings'] as Map),
            )
          : defaultSettingsDb(),
      onboarding: json['onboarding'] is Map
          ? OnboardingDb.fromJson(
              Map<String, dynamic>.from(json['onboarding'] as Map),
            )
          : null,
      weatherCache: json['weatherCache'] is Map
          ? WeatherCacheDb.fromJson(
              Map<String, dynamic>.from(json['weatherCache'] as Map),
            )
          : null,
      iconPack: json['iconPack'] is Map
          ? IconPackDb.fromJson(
              Map<String, dynamic>.from(json['iconPack'] as Map),
            )
          : null,
      blackBoxSettings: json['blackBoxSettings'] is Map
          ? BlackBoxSettingsDb.fromJson(
              Map<String, dynamic>.from(json['blackBoxSettings'] as Map),
            )
          : null,
      apps: parseList(json['apps'], AppInfoDb.fromJson),
      dockApps: parseList(json['dockApps'], DockApp.fromJson),
      starredApps: parseList(json['starredApps'], StarredAppDb.fromJson),
      hiddenApps: parseList(json['hiddenApps'], HiddenAppDb.fromJson),
      homeWidgets: parseList(json['homeWidgets'], HomeWidgetDb.fromJson),
      pageLayouts: parseList(json['pageLayouts'], PageLayoutDb.fromJson),
      folders: parseList(json['folders'], FolderDb.fromJson),
      recents: parseList(json['recents'], RecentAppDb.fromJson),
      customAppNames: customMap,
    );
  }
}

class LocalStore {
  LocalStore({Future<File> Function()? fileResolver})
    : _fileResolver = fileResolver ?? _defaultFile;

  static const String fileName = 'stillmax_local_db.json';
  final Future<File> Function() _fileResolver;

  LocalDbSnapshot? _snapshot;
  Future<void> _writeChain = Future<void>.value();
  final StreamController<String> _changes =
      StreamController<String>.broadcast();

  static Future<File> _defaultFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$fileName');
  }

  Stream<String> get changes => _changes.stream;

  Future<LocalDbSnapshot> load() async {
    if (_snapshot != null) return _snapshot!;
    try {
      final file = await _fileResolver();
      if (await file.exists()) {
        final raw = await file.readAsString();
        if (raw.trim().isNotEmpty) {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) {
            _snapshot = LocalDbSnapshot.fromJson(decoded);
            return _snapshot!;
          }
        }
      }
    } catch (_) {
      // Corrupt or unreadable cache falls back cleanly to defaults.
    }
    _snapshot = LocalDbSnapshot();
    return _snapshot!;
  }

  /// Serializes mutations atomically (tmp + rename) and notifies listeners
  /// subscribed to [section].
  Future<void> update(
    String section,
    void Function(LocalDbSnapshot db) mutate,
  ) async {
    final db = await load();
    mutate(db);
    if (!_changes.isClosed) {
      _changes.add(section);
    }
    final payload = jsonEncode(db.toJson());
    _writeChain = _writeChain.then((_) async {
      final file = await _fileResolver();
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(payload, flush: true);
      await tmp.rename(file.path);
    });
    await _writeChain;
  }

  void dispose() {
    unawaited(_changes.close());
  }
}

List<int> _decodeIcon(dynamic raw) {
  if (raw is String && raw.isNotEmpty) {
    try {
      return base64Decode(raw);
    } catch (_) {
      return const <int>[];
    }
  }
  return const <int>[];
}

String _encodeIcon(List<int> icon) => icon.isEmpty ? '' : base64Encode(icon);

class AppInfoDb {
  AppInfoDb();
  int id = 0;
  late String packageName;
  late String appName;
  late List<int> icon;
  late int position;

  Map<String, dynamic> toJson() => {
    'packageName': packageName,
    'appName': appName,
    'icon': _encodeIcon(icon),
    'position': position,
  };

  factory AppInfoDb.fromJson(Map<String, dynamic> json) => AppInfoDb()
    ..packageName = json['packageName']?.toString() ?? ''
    ..appName = json['appName']?.toString() ?? ''
    ..icon = _decodeIcon(json['icon'])
    ..position = (json['position'] as num?)?.toInt() ?? 0;
}

class DockApp {
  DockApp();
  int id = 0;
  late String packageName;
  late String appName;
  late List<int> icon;
  late int position;

  Map<String, dynamic> toJson() => {
    'packageName': packageName,
    'appName': appName,
    'icon': _encodeIcon(icon),
    'position': position,
  };

  factory DockApp.fromJson(Map<String, dynamic> json) => DockApp()
    ..packageName = json['packageName']?.toString() ?? ''
    ..appName = json['appName']?.toString() ?? ''
    ..icon = _decodeIcon(json['icon'])
    ..position = (json['position'] as num?)?.toInt() ?? 0;
}

class SettingsDb {
  SettingsDb();
  int id = 1;
  int gridColumns = 4;
  int iconSize = 56;
  bool showLabels = true;
  int fontSize = 1;
  int dockIconCount = 5;
  bool showDockLabels = false;
  int doubleTapAction = 0;
  int swipeLeftAction = 0;
  int pinchAction = 0;
  bool showRecents = true;
  bool showWeatherWidget = true;
  int iconShape = 1;
  double fontScaleFactor = 1.0;
  bool hapticsEnabled = true;
  String clockStyle = 'digital';
  int iconTheme = 0;
  double clockSpacing = 40.0;
  double sidebarSpacing = 100.0;
  double favoritesSpacing = 8.0;
  double sidebarHorizontalOffset = 16.0;
  int? leftWidgetSlotId;
  int? rightWidgetSlotId;

  Map<String, dynamic> toJson() => {
    'gridColumns': gridColumns,
    'iconSize': iconSize,
    'showLabels': showLabels,
    'fontSize': fontSize,
    'dockIconCount': dockIconCount,
    'showDockLabels': showDockLabels,
    'doubleTapAction': doubleTapAction,
    'swipeLeftAction': swipeLeftAction,
    'pinchAction': pinchAction,
    'showRecents': showRecents,
    'showWeatherWidget': showWeatherWidget,
    'iconShape': iconShape,
    'fontScaleFactor': fontScaleFactor,
    'hapticsEnabled': hapticsEnabled,
    'clockStyle': clockStyle,
    'iconTheme': iconTheme,
    'clockSpacing': clockSpacing,
    'sidebarSpacing': sidebarSpacing,
    'favoritesSpacing': favoritesSpacing,
    'sidebarHorizontalOffset': sidebarHorizontalOffset,
    'leftWidgetSlotId': leftWidgetSlotId,
    'rightWidgetSlotId': rightWidgetSlotId,
  };

  factory SettingsDb.fromJson(Map<String, dynamic> json) => SettingsDb()
    ..gridColumns = (json['gridColumns'] as num?)?.toInt() ?? 4
    ..iconSize = (json['iconSize'] as num?)?.toInt() ?? 56
    ..showLabels = json['showLabels'] != false
    ..fontSize = (json['fontSize'] as num?)?.toInt() ?? 1
    ..dockIconCount = (json['dockIconCount'] as num?)?.toInt() ?? 5
    ..showDockLabels = json['showDockLabels'] == true
    ..doubleTapAction = (json['doubleTapAction'] as num?)?.toInt() ?? 0
    ..swipeLeftAction = (json['swipeLeftAction'] as num?)?.toInt() ?? 0
    ..pinchAction = (json['pinchAction'] as num?)?.toInt() ?? 0
    ..showRecents = json['showRecents'] != false
    ..showWeatherWidget = json['showWeatherWidget'] != false
    ..iconShape = (json['iconShape'] as num?)?.toInt() ?? 1
    ..fontScaleFactor = (json['fontScaleFactor'] as num?)?.toDouble() ?? 1.0
    ..hapticsEnabled = json['hapticsEnabled'] != false
    ..clockStyle = json['clockStyle']?.toString() ?? 'digital'
    ..iconTheme = (json['iconTheme'] as num?)?.toInt() ?? 0
    ..clockSpacing = (json['clockSpacing'] as num?)?.toDouble() ?? 40.0
    ..sidebarSpacing = (json['sidebarSpacing'] as num?)?.toDouble() ?? 100.0
    ..favoritesSpacing = (json['favoritesSpacing'] as num?)?.toDouble() ?? 8.0
    ..sidebarHorizontalOffset =
        (json['sidebarHorizontalOffset'] as num?)?.toDouble() ?? 16.0
    ..leftWidgetSlotId = (json['leftWidgetSlotId'] as num?)?.toInt()
    ..rightWidgetSlotId = (json['rightWidgetSlotId'] as num?)?.toInt();
}

SettingsDb defaultSettingsDb() => SettingsDb();

class PageLayoutDb {
  PageLayoutDb();
  int id = 0;
  late int pageIndex;
  late List<String> packageNames;

  Map<String, dynamic> toJson() => {
    'pageIndex': pageIndex,
    'packageNames': packageNames,
  };

  factory PageLayoutDb.fromJson(Map<String, dynamic> json) => PageLayoutDb()
    ..pageIndex = (json['pageIndex'] as num?)?.toInt() ?? 0
    ..packageNames = (json['packageNames'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        <String>[];
}

class FolderDb {
  FolderDb();
  int id = 0;
  late String folderId;
  late String name;
  late int pageIndex;
  late double x;
  late double y;
  late bool inDock;

  Map<String, dynamic> toJson() => {
    'folderId': folderId,
    'name': name,
    'pageIndex': pageIndex,
    'x': x,
    'y': y,
    'inDock': inDock,
  };

  factory FolderDb.fromJson(Map<String, dynamic> json) => FolderDb()
    ..folderId = json['folderId']?.toString() ?? ''
    ..name = json['name']?.toString() ?? ''
    ..pageIndex = (json['pageIndex'] as num?)?.toInt() ?? 0
    ..x = (json['x'] as num?)?.toDouble() ?? 0.0
    ..y = (json['y'] as num?)?.toDouble() ?? 0.0
    ..inDock = json['inDock'] == true;
}

class RecentAppDb {
  RecentAppDb();
  int id = 0;
  late String packageName;
  late String appName;
  late List<int> icon;
  late int position;

  Map<String, dynamic> toJson() => {
    'packageName': packageName,
    'appName': appName,
    'icon': _encodeIcon(icon),
    'position': position,
  };

  factory RecentAppDb.fromJson(Map<String, dynamic> json) => RecentAppDb()
    ..packageName = json['packageName']?.toString() ?? ''
    ..appName = json['appName']?.toString() ?? ''
    ..icon = _decodeIcon(json['icon'])
    ..position = (json['position'] as num?)?.toInt() ?? 0;
}

class IconPackDb {
  IconPackDb();
  int id = 1;
  String selectedPackageName = '';
  String selectedPackLabel = '';

  Map<String, dynamic> toJson() => {
    'selectedPackageName': selectedPackageName,
    'selectedPackLabel': selectedPackLabel,
  };

  factory IconPackDb.fromJson(Map<String, dynamic> json) => IconPackDb()
    ..selectedPackageName = json['selectedPackageName']?.toString() ?? ''
    ..selectedPackLabel = json['selectedPackLabel']?.toString() ?? '';
}

class OnboardingDb {
  OnboardingDb();
  int id = 1;
  bool hasOnboarded = false;

  Map<String, dynamic> toJson() => {'hasOnboarded': hasOnboarded};

  factory OnboardingDb.fromJson(Map<String, dynamic> json) =>
      OnboardingDb()..hasOnboarded = json['hasOnboarded'] == true;
}

class StarredAppDb {
  StarredAppDb();
  int id = 0;
  late String packageName;
  late int position;

  Map<String, dynamic> toJson() => {
    'packageName': packageName,
    'position': position,
  };

  factory StarredAppDb.fromJson(Map<String, dynamic> json) => StarredAppDb()
    ..packageName = json['packageName']?.toString() ?? ''
    ..position = (json['position'] as num?)?.toInt() ?? 0;
}

class BlackBoxSettingsDb {
  BlackBoxSettingsDb();
  int id = 1;
  String passwordHash = '';
  bool isEnabled = false;

  Map<String, dynamic> toJson() => {
    'passwordHash': passwordHash,
    'isEnabled': isEnabled,
  };

  factory BlackBoxSettingsDb.fromJson(Map<String, dynamic> json) =>
      BlackBoxSettingsDb()
        ..passwordHash = json['passwordHash']?.toString() ?? ''
        ..isEnabled = json['isEnabled'] == true;
}

class HiddenAppDb {
  HiddenAppDb();
  int id = 0;
  late String packageName;
  late String appName;
  late List<int> icon;

  Map<String, dynamic> toJson() => {
    'packageName': packageName,
    'appName': appName,
    'icon': _encodeIcon(icon),
  };

  factory HiddenAppDb.fromJson(Map<String, dynamic> json) => HiddenAppDb()
    ..packageName = json['packageName']?.toString() ?? ''
    ..appName = json['appName']?.toString() ?? ''
    ..icon = _decodeIcon(json['icon']);
}

class WeatherCacheDb {
  WeatherCacheDb();
  int id = 1;
  String city = '';
  double temperature = 0.0;
  String condition = '';
  String conditionCode = '';
  DateTime lastFetched = DateTime.fromMillisecondsSinceEpoch(0);

  Map<String, dynamic> toJson() => {
    'city': city,
    'temperature': temperature,
    'condition': condition,
    'conditionCode': conditionCode,
    'lastFetchedMs': lastFetched.millisecondsSinceEpoch,
  };

  factory WeatherCacheDb.fromJson(Map<String, dynamic> json) => WeatherCacheDb()
    ..city = json['city']?.toString() ?? ''
    ..temperature = (json['temperature'] as num?)?.toDouble() ?? 0.0
    ..condition = json['condition']?.toString() ?? ''
    ..conditionCode = json['conditionCode']?.toString() ?? ''
    ..lastFetched = DateTime.fromMillisecondsSinceEpoch(
      (json['lastFetchedMs'] as num?)?.toInt() ?? 0,
    );
}

class HomeWidgetDb {
  HomeWidgetDb();
  int id = 0;
  late int appWidgetId;
  late String label;
  late String providerPackage;
  late String providerClass;
  late int minWidth;
  late int minHeight;
  late int position;

  Map<String, dynamic> toJson() => {
    'appWidgetId': appWidgetId,
    'label': label,
    'providerPackage': providerPackage,
    'providerClass': providerClass,
    'minWidth': minWidth,
    'minHeight': minHeight,
    'position': position,
  };

  factory HomeWidgetDb.fromJson(Map<String, dynamic> json) => HomeWidgetDb()
    ..appWidgetId = (json['appWidgetId'] as num?)?.toInt() ?? 0
    ..label = json['label']?.toString() ?? ''
    ..providerPackage = json['providerPackage']?.toString() ?? ''
    ..providerClass = json['providerClass']?.toString() ?? ''
    ..minWidth = (json['minWidth'] as num?)?.toInt() ?? 0
    ..minHeight = (json['minHeight'] as num?)?.toInt() ?? 0
    ..position = (json['position'] as num?)?.toInt() ?? 0;
}

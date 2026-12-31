import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../services/app_service.dart';
import '../services/command_search.dart';
import '../services/habit_engine.dart';
import '../services/icon_resolver.dart';
import '../services/icon_theme_service.dart';
import '../state/app_list_provider.dart';
import '../state/pro_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/app_action_sheet.dart';
import '../widgets/glass_card.dart';
import 'black_box_password_screen.dart';
import 'pro_studio_screen.dart';
import 'stillmax_settings_screen.dart';

/// Universal Instant Command Palette:
/// - Fuzzy subsequence matching with highlight spans
/// - Frecency + time-of-day ranking & Session Capsules
/// - Safe inline calculator, unit converter & web bangs (!g, !yt, !gh, !m)
/// - Quick system commands (>studio, >focus, >vault, >wifi, >bluetooth, >flash)
class AppDrawer extends ConsumerStatefulWidget {
  const AppDrawer({
    super.key,
    required this.onClose,
    this.initialLetter,
    this.showAppsInitially = false,
  });

  final VoidCallback onClose;
  final String? initialLetter;
  final bool showAppsInitially;

  @override
  ConsumerState<AppDrawer> createState() => _AppDrawerState();
}

class _AppDrawerState extends ConsumerState<AppDrawer> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final DraggableScrollableController _sheetController =
      DraggableScrollableController();
  final ValueNotifier<String> _effectiveSearchQuery = ValueNotifier<String>('');
  Timer? _searchDebounce;
  Timer? _initialFocusTimer;

  @override
  void initState() {
    super.initState();
    _sheetController.addListener(_onSheetChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.initialLetter == null) {
        _initialFocusTimer = Timer(const Duration(milliseconds: 140), () {
          if (!mounted) return;
          _searchFocusNode.requestFocus();
        });
      }
    });
  }

  void _onSheetChanged() {
    if (_sheetController.size < 0.6) {
      _dismissDrawer();
    }
  }

  @override
  void dispose() {
    _sheetController.removeListener(_onSheetChanged);
    _sheetController.dispose();
    _initialFocusTimer?.cancel();
    _searchDebounce?.cancel();
    _effectiveSearchQuery.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  Future<void> _launchAndClose(AppInfo app) async {
    final hapticsEnabled =
        ref.read(settingsProvider).valueOrNull?.hapticsEnabled ?? true;
    if (hapticsEnabled) {
      await HapticFeedback.selectionClick();
    }
    if (!mounted) return;
    final launched = await smartLaunchApp(context, ref, app);
    if (launched && mounted) {
      _resetSearch();
      widget.onClose();
    }
  }

  Future<void> _executeCommand(QuickCommandItem cmd) async {
    final service = ref.read(appServiceProvider);
    _resetSearch();
    widget.onClose();
    switch (cmd.id) {
      case 'open_studio':
        if (!mounted) return;
        await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const ProStudioScreen()),
        );
        break;
      case 'open_settings':
        if (!mounted) return;
        await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const StillmaxSettingsScreen()),
        );
        break;
      case 'open_vault':
        final isSet = await ref.read(blackBoxNotifierProvider).isPasswordSet();
        if (!mounted) return;
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => BlackBoxPasswordScreen(
              mode: isSet ? BlackBoxMode.verify : BlackBoxMode.setup,
            ),
          ),
        );
        break;
      case 'toggle_focus':
        await ref.read(proConfigProvider.notifier).cycleFocusMode();
        break;
      case 'toggle_flashlight':
        await service.toggleFlashlight(true);
        break;
      case 'toggle_wifi':
        await service.toggleWifi(true);
        break;
      case 'toggle_bluetooth':
        await service.toggleBluetooth(true);
        break;
      default:
        break;
    }
  }

  void _dismissDrawer() {
    _searchFocusNode.unfocus();
    _resetSearch();
    widget.onClose();
  }

  void _resetSearch() {
    _searchDebounce?.cancel();
    _searchDebounce = null;
    if (_searchController.text.isNotEmpty) {
      _searchController.clear();
    }
    _effectiveSearchQuery.value = '';
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    if (value.trim().isEmpty) {
      _effectiveSearchQuery.value = '';
      return;
    }
    // Near-instant 35ms debounce keeps fuzzy ranking snappy at 120 Hz.
    _searchDebounce = Timer(const Duration(milliseconds: 35), () {
      if (!mounted) return;
      _effectiveSearchQuery.value = value;
    });
  }

  IconData _iconForCommand(String key) => switch (key) {
    'auto_awesome' => Icons.auto_awesome_rounded,
    'spa' => Icons.spa_rounded,
    'gesture' => Icons.gesture_rounded,
    'shield' => Icons.shield_outlined,
    'tune' => Icons.tune_rounded,
    'flashlight' => Icons.flashlight_on_rounded,
    'wifi' => Icons.wifi_rounded,
    'bluetooth' => Icons.bluetooth_rounded,
    _ => Icons.bolt_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final allApps = ref.watch(displayAppsProvider);
    final iconTheme = ref.watch(iconThemeProvider);
    final starred = ref.watch(starredAppsProvider);
    final frecency = ref.watch(frecencyScoresProvider);
    final capsules = ref.watch(sessionCapsulesProvider);
    final accent = ref.watch(accentPaletteProvider);
    final reducedBlur =
        ref.watch(proConfigProvider).valueOrNull?.reducedBlurMode ?? false;
    final wallpaper = ref.watch(wallpaperBytesProvider).valueOrNull;
    final hasValidWallpaper =
        wallpaper != null &&
        wallpaper.isNotEmpty &&
        wallpaper.length <= kMaxWallpaperBytes;

    return Material(
      type: MaterialType.transparency,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _dismissDrawer,
        child: Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: hasValidWallpaper
                  ? Image.memory(
                      wallpaper,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) =>
                          Container(color: const Color(0xFF090909)),
                    )
                  : Container(color: const Color(0xFF090909)),
            ),
          ),
          Positioned.fill(child: Container(color: const Color(0x99000000))),
          if (!reducedBlur)
            Positioned.fill(
              child: RepaintBoundary(
                child: IgnorePointer(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          GestureDetector(
            onTap: () {},
            child: DraggableScrollableSheet(
              controller: _sheetController,
              initialChildSize: 0.95,
              minChildSize: 0.5,
              maxChildSize: 0.98,
              snap: true,
              snapSizes: const [0.95],
              builder: (context, scrollController) {
                return GlassCard(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(AppRadius.xl),
                  ),
                  accentTint: accent.primary,
                  reducedBlur: reducedBlur,
                  padding: const EdgeInsets.only(top: 10),
                  child: Column(
                    children: [
                      Container(
                        width: 48,
                        height: 5,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(AppRadius.full),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            Expanded(
                              child: _PaletteSearchBar(
                                controller: _searchController,
                                focusNode: _searchFocusNode,
                                accent: accent.secondary,
                                onChanged: _onSearchChanged,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: _dismissDrawer,
                                borderRadius: BorderRadius.circular(16),
                                child: Ink(
                                  width: 46,
                                  height: 46,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    color: Colors.white.withValues(alpha: 0.8),
                                    size: 26,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: ValueListenableBuilder<String>(
                          valueListenable: _effectiveSearchQuery,
                          builder: (context, effectiveQuery, _) {
                            final trimmed = effectiveQuery.trim();
                            if (trimmed.isEmpty) {
                              return _DiscoverView(
                                apps: allApps,
                                frecency: frecency,
                                capsules: capsules,
                                iconTheme: iconTheme,
                                accent: accent,
                                scrollController: scrollController,
                                onLaunch: _launchAndClose,
                                onCommandTap: _executeCommand,
                                onLongPress: (app) => showAppActionSheet(
                                  context,
                                  ref,
                                  app,
                                  isStarred: identityCollectionContainsApp(
                                    starred,
                                    app,
                                  ),
                                ),
                              );
                            }

                            final inlineTool = evaluateInlineTool(trimmed);
                            final commands = matchCommands(trimmed);
                            final ranked = rankApps(
                              allApps,
                              trimmed,
                              frecencyScores: frecency,
                            );

                            return ListView(
                              controller: scrollController,
                              padding: const EdgeInsets.only(bottom: 28),
                              children: [
                                if (inlineTool != null)
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      4,
                                      16,
                                      10,
                                    ),
                                    child: GlassCard(
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.md,
                                      ),
                                      blurIntensity: 10,
                                      reducedBlur: reducedBlur,
                                      accentTint: accent.secondary,
                                      borderColor: accent.secondary.withValues(
                                        alpha: 0.4,
                                      ),
                                      padding: const EdgeInsets.all(14),
                                      onTap: () async {
                                        if (inlineTool.url != null) {
                                          await ref
                                              .read(appServiceProvider)
                                              .openSystemUrl(inlineTool.url!);
                                          if (mounted) _dismissDrawer();
                                          return;
                                        }
                                        await Clipboard.setData(
                                          ClipboardData(text: inlineTool.value),
                                        );
                                        if (!context.mounted) return;
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            duration: const Duration(
                                              seconds: 1,
                                            ),
                                            content: Text(
                                              'Copied ${inlineTool.value}',
                                            ),
                                          ),
                                        );
                                      },
                                      child: Row(
                                        children: [
                                          Icon(
                                            inlineTool.kind == 'bang'
                                                ? Icons.travel_explore_rounded
                                                : Icons.calculate_rounded,
                                            color: accent.secondary,
                                            size: 24,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  inlineTool.title,
                                                  style: AppTypography
                                                      .titleLarge
                                                      .copyWith(
                                                        color: Colors.white,
                                                      ),
                                                ),
                                                Text(
                                                  inlineTool.subtitle,
                                                  style: AppTypography
                                                      .bodySmall
                                                      .copyWith(
                                                        color: Colors.white54,
                                                      ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                if (commands.isNotEmpty) ...[
                                  const _SectionLabel(text: 'QUICK COMMANDS'),
                                  for (final cmd in commands.take(4))
                                    ListTile(
                                      leading: Icon(
                                        _iconForCommand(cmd.iconKey),
                                        color: accent.primary,
                                      ),
                                      title: Text(
                                        cmd.title,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      subtitle: Text(
                                        cmd.subtitle,
                                        style: TextStyle(
                                          color: Colors.white.withValues(
                                            alpha: 0.55,
                                          ),
                                          fontSize: 12,
                                        ),
                                      ),
                                      onTap: () =>
                                          unawaited(_executeCommand(cmd)),
                                    ),
                                ],
                                if (ranked.isNotEmpty) ...[
                                  const _SectionLabel(text: 'APPS'),
                                  for (final result in ranked)
                                    _AppResultTile(
                                      app: result.app,
                                      matchedIndices: result.matchedIndices,
                                      iconTheme: iconTheme,
                                      accent: accent.secondary,
                                      onTap: () =>
                                          unawaited(_launchAndClose(result.app)),
                                      onLongPress: () => showAppActionSheet(
                                        context,
                                        ref,
                                        result.app,
                                        isStarred: identityCollectionContainsApp(
                                          starred,
                                          result.app,
                                        ),
                                      ),
                                    ),
                                ],
                                if (inlineTool == null &&
                                    commands.isEmpty &&
                                    ranked.isEmpty)
                                  const Padding(
                                    padding: EdgeInsets.all(40),
                                    child: Center(
                                      child: Text(
                                        'No matches · try "18% of 2400", "5 km to mi", or "!g query"',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(color: Colors.white54),
                                      ),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
          color: Colors.white.withValues(alpha: 0.42),
        ),
      ),
    );
  }
}

class _DiscoverView extends StatelessWidget {
  const _DiscoverView({
    required this.apps,
    required this.frecency,
    required this.capsules,
    required this.iconTheme,
    required this.accent,
    required this.scrollController,
    required this.onLaunch,
    required this.onCommandTap,
    required this.onLongPress,
  });

  final List<AppInfo> apps;
  final Map<String, double> frecency;
  final List<SessionCapsule> capsules;
  final AppIconTheme iconTheme;
  final AccentPalette accent;
  final ScrollController scrollController;
  final Future<void> Function(AppInfo) onLaunch;
  final Future<void> Function(QuickCommandItem) onCommandTap;
  final ValueChanged<AppInfo> onLongPress;

  @override
  Widget build(BuildContext context) {
    final topApps = rankApps(apps, '', frecencyScores: frecency)
        .take(6)
        .map((r) => r.app)
        .toList(growable: false);
    final byPkg = {for (final a in apps) a.packageName: a};

    return ListView(
      controller: scrollController,
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final cmd in kSystemCommands.take(4))
                ActionChip(
                  avatar: Icon(
                    Icons.bolt_rounded,
                    size: 14,
                    color: accent.secondary,
                  ),
                  label: Text(cmd.title),
                  backgroundColor: Colors.white.withValues(alpha: 0.06),
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
                  labelStyle: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                  ),
                  onPressed: () => unawaited(onCommandTap(cmd)),
                ),
            ],
          ),
        ),
        if (capsules.isNotEmpty) ...[
          const _SectionLabel(text: 'SESSION CAPSULES'),
          SizedBox(
            height: 70,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: capsules.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final cap = capsules[i];
                final capApps = cap.packageNames
                    .map((p) => byPkg[p])
                    .whereType<AppInfo>()
                    .toList(growable: false);
                return GlassCard(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  blurIntensity: 10,
                  accentTint: accent.primary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        cap.title,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: accent.primary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        capApps.isNotEmpty
                            ? capApps.map((a) => a.name).join(' · ')
                            : cap.packageNames
                                  .map((p) => p.split('.').last)
                                  .join(' · '),
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
        if (topApps.isNotEmpty) ...[
          const _SectionLabel(text: 'FREQUENT & PREDICTED'),
          for (final app in topApps)
            _AppResultTile(
              app: app,
              matchedIndices: const <int>[],
              iconTheme: iconTheme,
              accent: accent.secondary,
              onTap: () => unawaited(onLaunch(app)),
              onLongPress: () => onLongPress(app),
            ),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
          child: Text(
            'Tips: type math ("18% of 2400"), units ("12 km to mi"), ">cmd", or "!g / !yt / !gh"',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              color: Colors.white.withValues(alpha: 0.42),
            ),
          ),
        ),
      ],
    );
  }
}

class _PaletteSearchBar extends StatelessWidget {
  const _PaletteSearchBar({
    required this.controller,
    required this.focusNode,
    required this.accent,
    required this.onChanged,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final Color accent;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final hasText = value.text.isNotEmpty;
        return Container(
          height: 46,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: accent.withValues(alpha: 0.25)),
          ),
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            autofocus: false,
            onChanged: onChanged,
            style: AppTypography.bodyLarge.copyWith(
              color: AppColors.onSurface,
              fontSize: 15,
            ),
            decoration: InputDecoration(
              hintText: 'Apps, math, units, >cmd, !g…',
              hintStyle: AppTypography.bodyLarge.copyWith(
                color: Colors.white.withValues(alpha: 0.48),
                fontSize: 14,
              ),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              prefixIcon: Icon(Icons.search_rounded, size: 20, color: accent),
              prefixIconConstraints: const BoxConstraints(minWidth: 38),
              suffixIcon: hasText
                  ? IconButton(
                      onPressed: () {
                        controller.clear();
                        onChanged('');
                        focusNode.requestFocus();
                      },
                      splashRadius: 18,
                      icon: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: Colors.white.withValues(alpha: 0.72),
                      ),
                    )
                  : null,
              suffixIconConstraints: const BoxConstraints(minWidth: 36),
            ),
          ),
        );
      },
    );
  }
}

class _AppResultTile extends StatelessWidget {
  const _AppResultTile({
    required this.app,
    required this.matchedIndices,
    required this.iconTheme,
    required this.accent,
    required this.onTap,
    required this.onLongPress,
  });

  final AppInfo app;
  final List<int> matchedIndices;
  final AppIconTheme iconTheme;
  final Color accent;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  Widget _buildHighlightedName() {
    if (matchedIndices.isEmpty) {
      return Text(
        app.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTypography.bodyLarge.copyWith(
          fontSize: 15.5,
          color: AppColors.onSurface,
        ),
      );
    }

    final set = matchedIndices.toSet();
    final spans = <TextSpan>[];
    for (var i = 0; i < app.name.length; i++) {
      final hit = set.contains(i);
      spans.add(
        TextSpan(
          text: app.name[i],
          style: TextStyle(
            color: hit ? accent : AppColors.onSurface,
            fontWeight: hit ? FontWeight.w700 : FontWeight.w400,
          ),
        ),
      );
    }
    return RichText(
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(
        style: AppTypography.bodyLarge.copyWith(fontSize: 15.5),
        children: spans,
      ),
    );
  }

  Widget _buildIcon() {
    switch (iconTheme) {
      case AppIconTheme.fun:
        final iconData = funIconMap[app.packageName] ?? funFallbackIcon;
        final bgColor = getColorFromPackageName(app.packageName);
        return Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            color: bgColor,
          ),
          child: FaIcon(iconData, size: 19, color: Colors.white),
        );
      case AppIconTheme.cute:
        final iconData = cuteIconMap[app.packageName] ?? cuteFallbackIcon;
        final bgColor = getPastelColorFromPackageName(app.packageName);
        return Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            color: bgColor,
          ),
          child: Icon(
            iconData,
            size: 19,
            color: Colors.black.withValues(alpha: 0.72),
          ),
        );
      case AppIconTheme.dark:
      case AppIconTheme.defaultTheme:
        final filter = IconThemeService.getColorFilterForTheme(iconTheme);
        return ClipRRect(
          borderRadius: BorderRadius.circular(11),
          child: app.icon.isNotEmpty
              ? ColorFiltered(
                  colorFilter: filter,
                  child: Image.memory(
                    app.icon,
                    width: 40,
                    height: 40,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                    cacheWidth: 80,
                  ),
                )
              : Container(
                  width: 40,
                  height: 40,
                  color: AppColors.surfaceContainerHigh,
                  child: const Icon(Icons.apps, size: 20),
                ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 54,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                _buildIcon(),
                const SizedBox(width: 12),
                Expanded(child: _buildHighlightedName()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

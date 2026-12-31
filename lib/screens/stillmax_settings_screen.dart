import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:image_picker/image_picker.dart';

import '../services/app_service.dart';
import '../services/icon_resolver.dart';
import '../services/icon_theme_service.dart';
import '../state/app_list_provider.dart';
import '../state/pro_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/clock_themes.dart';
import '../widgets/glass_card.dart';
import '../widgets/widget_picker_sheet.dart';
import 'black_box_password_screen.dart';

class _StillmaxSettingsScrollBehavior extends ScrollBehavior {
  const _StillmaxSettingsScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }
}

class StillmaxSettingsScreen extends ConsumerStatefulWidget {
  const StillmaxSettingsScreen({super.key});

  @override
  ConsumerState<StillmaxSettingsScreen> createState() =>
      _StillmaxSettingsScreenState();
}

class _StillmaxSettingsScreenState
    extends ConsumerState<StillmaxSettingsScreen> {
  StreamSubscription<void>? _homeSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final appService = ref.read(appServiceProvider);
      _homeSubscription = appService.onHomePressed.listen((_) {
        if (mounted) {
          Navigator.of(context).popUntil((route) => route.isFirst);
        }
      });
    });
  }

  @override
  void dispose() {
    _homeSubscription?.cancel();
    super.dispose();
  }

  Future<bool?> _confirmDialog({
    required String title,
    required String content,
    required String confirmLabel,
  }) {
    final cs = Theme.of(context).colorScheme;
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: cs.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: cs.onSurface.withValues(alpha: 0.12)),
        ),
        title: Text(title),
        content: Text(
          content,
          style: TextStyle(color: cs.onSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
  }

  Future<void> _addRightWidgetSlot() async {
    final selected = await showModalBottomSheet<AvailableWidgetInfo>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => const FractionallySizedBox(
        heightFactor: 0.86,
        child: WidgetPickerSheet(),
      ),
    );
    if (selected == null || !mounted) return;

    final appService = ref.read(appServiceProvider);
    final widgetsNotifier = ref.read(widgetListProvider.notifier);
    final settingsNotifier = ref.read(settingsNotifierProvider);

    final appWidgetId = await appService.allocateWidgetId();
    if (appWidgetId == null || !mounted) return;
    if (!await appService.bindWidget(
          appWidgetId,
          selected.packageName,
          selected.className,
        ) ||
        !await appService.createWidgetView(appWidgetId)) {
      await appService.deleteWidgetId(appWidgetId);
      return;
    }
    if (!mounted) return;
    await widgetsNotifier.addWidget(
      appWidgetId: appWidgetId,
      label: selected.label,
      providerPackage: selected.packageName,
      providerClass: selected.className,
      minWidth: selected.minWidth,
      minHeight: selected.minHeight,
    );
    if (!mounted) return;
    await settingsNotifier.setRightWidgetSlot(appWidgetId);
  }

  Future<void> _removeRightWidgetSlot(int widgetId) async {
    final confirm = await _confirmDialog(
      title: 'Remove widget?',
      content: 'This clears the widget from your header slot.',
      confirmLabel: 'Remove',
    );
    if (confirm != true || !mounted) return;
    await ref.read(appServiceProvider).deleteWidgetId(widgetId);
    if (!mounted) return;
    await ref.read(widgetListProvider.notifier).removeWidget(widgetId);
    if (!mounted) return;
    await ref.read(settingsNotifierProvider).setRightWidgetSlot(null);
  }

  Future<void> _addFavourite() async {
    final apps = ref.read(displayAppsProvider);
    final starredPackages = ref.read(starredAppsProvider);

    final selected = await showModalBottomSheet<AppInfo>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => FractionallySizedBox(
        heightFactor: 0.86,
        child: _AppPickerSheet(
          apps: apps,
          currentStarred: starredPackages.toSet(),
        ),
      ),
    );

    if (selected == null || !mounted) return;

    final result = await ref
        .read(starredAppsProvider.notifier)
        .toggleStarred(selected);

    if (!mounted) return;
    if (result == StarredResult.limitReached) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Favourites limit reached')));
    }
  }

  Future<void> _removeFavourite(AppInfo app) async {
    await ref.read(starredAppsProvider.notifier).toggleStarred(app);
  }

  Future<void> _updateClockStyle(String style) async {
    await ref.read(settingsNotifierProvider).updateClockStyle(style);
  }

  Future<void> _updateShowWeatherWidget(bool enabled) async {
    await ref.read(settingsNotifierProvider).updateShowWeatherWidget(enabled);
  }

  Future<void> _updateFontSize(double scale) async {
    await ref.read(settingsNotifierProvider).updateFontScale(scale);
  }

  Future<void> _updateIconTheme(AppIconTheme theme) async {
    await ref.read(iconThemeProvider.notifier).setTheme(theme);
  }

  Future<void> _enterLayoutAdjustMode() async {
    ref.read(layoutAdjustModeProvider.notifier).state = true;
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _pickWallpaper() async {
    final picker = ImagePicker();
    final image = await picker.pickImage(source: ImageSource.gallery);
    if (image == null || !mounted) return;

    final success = await ref
        .read(wallpaperNotifierProvider)
        .setWallpaperFromImagePath(image.path);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success ? 'Wallpaper updated' : 'Failed to update wallpaper',
        ),
      ),
    );
  }

  Future<void> _resetWallpaper() async {
    final confirm = await _confirmDialog(
      title: 'Reset wallpaper override?',
      content:
          'Clears the Stillmax wallpaper override and follows Android default wallpaper.',
      confirmLabel: 'Reset',
    );
    if (confirm != true || !mounted) return;

    final success = await ref.read(wallpaperNotifierProvider).resetWallpaper();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success
              ? 'Wallpaper override cleared. Using Android default.'
              : 'Failed to reset wallpaper',
        ),
      ),
    );
  }

  Future<void> _makeWallpaperDefault() async {
    final success = await ref.read(wallpaperNotifierProvider).resetWallpaper();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success
              ? 'Set to Android default wallpaper behavior.'
              : 'Failed to apply Android default behavior',
        ),
      ),
    );
  }

  Future<void> _openBlackBoxSettings() async {
    final isPasswordSet = await ref
        .read(blackBoxNotifierProvider)
        .isPasswordSet();
    if (!mounted) return;

    if (!isPasswordSet) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) =>
              const BlackBoxPasswordScreen(mode: BlackBoxMode.setup),
        ),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final cs = Theme.of(context).colorScheme;
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              decoration: BoxDecoration(
                color: cs.surface.withValues(alpha: 0.90),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
                border: Border.all(color: cs.onSurface.withValues(alpha: 0.14)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 38,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: cs.onSurface.withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                      ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        leading: const Icon(Icons.lock_open_rounded),
                        title: const Text('Open Black Box'),
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const BlackBoxPasswordScreen(
                                mode: BlackBoxMode.verify,
                              ),
                            ),
                          );
                        },
                      ),
                      ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        leading: const Icon(Icons.password_rounded),
                        title: const Text('Change PIN'),
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const BlackBoxPasswordScreen(
                                mode: BlackBoxMode.change,
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider).valueOrNull;
    final pro = ref.watch(proConfigProvider).valueOrNull;
    final themeMode = parseStillmaxThemeMode(pro?.themeMode);
    final isLight = themeMode == StillmaxThemeMode.light;
    final isAmoled = themeMode == StillmaxThemeMode.amoled;
    final cs = Theme.of(context).colorScheme;
    final accentRaw = ref.watch(accentPaletteProvider);
    final accentPrimary = isLight ? cs.primary : accentRaw.primary;
    final accentSecondary = isLight ? cs.secondary : accentRaw.secondary;
    final scale = settings?.fontScaleFactor ?? 1.0;
    final clockStyle = settings?.clockStyle ?? 'digital';
    final showWeatherWidget = settings?.showWeatherWidget ?? true;
    final rightWidgetSlotId = settings?.rightWidgetSlotId;
    final iconTheme = ref.watch(iconThemeProvider);
    final iconColorFilter = IconThemeService.getColorFilterForTheme(iconTheme);
    final starredPackages = ref.watch(starredAppsProvider);
    final apps = ref.watch(displayAppsProvider);
    final starredApps = apps
        .where((app) => identityCollectionContainsApp(starredPackages, app))
        .toList(growable: false);
    final selectedFont = (scale - 0.85).abs() < 0.05
        ? 0.85
        : (scale - 1.15).abs() < 0.05
            ? 1.15
            : 1.0;
    final scaffoldBg = Theme.of(context).scaffoldBackgroundColor;

    return Scaffold(
      backgroundColor: scaffoldBg,
      body: Stack(
        children: [
          LiquidAuroraBackground(
            primary: accentPrimary,
            secondary: accentSecondary,
            opacity: isAmoled
                ? 0.0
                : ((pro?.ambientAuroraEnabled ?? true) ? 0.62 : 0.0),
          ),
          SafeArea(
            child: ScrollConfiguration(
              behavior: const _StillmaxSettingsScrollBehavior(),
              child: CustomScrollView(
                slivers: [
                  SliverAppBar(
                    pinned: true,
                    elevation: 0,
                    scrolledUnderElevation: 0,
                    backgroundColor: Colors.transparent,
                    flexibleSpace: ClipRect(
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: scaffoldBg.withValues(alpha: 0.72),
                            border: Border(
                              bottom: BorderSide(
                                color: cs.onSurface.withValues(alpha: 0.08),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    leading: Padding(
                      padding: const EdgeInsets.only(left: 10),
                      child: IconButton.filledTonal(
                        style: IconButton.styleFrom(
                          backgroundColor: cs.onSurface.withValues(alpha: 0.08),
                          foregroundColor: cs.onSurface,
                        ),
                        icon: const Icon(Icons.arrow_back_rounded, size: 20),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ),
                    title: Text(
                      'Stillmax Settings',
                      style: AppTypography.headlineSmall.copyWith(
                        color: cs.onSurface,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 48),
                    sliver: SliverList.list(
                      children: [
                        // Favourites
                        _GlassSection(
                          icon: Icons.star_rounded,
                          title: 'Favourites',
                          subtitle: 'Pin quick-launch apps to the home list',
                          trailing: _CountBadge(
                            text: '${starredApps.length}/$kMaxStarredApps',
                            accent: accentSecondary,
                          ),
                          accent: accentPrimary,
                          scale: scale,
                          children: [
                            if (starredApps.isEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                                child: Text(
                                  'No favourites yet. Add up to $kMaxStarredApps apps below.',
                                  style: AppTypography.bodyMedium.copyWith(
                                    color: AppColors.onSurfaceVariant,
                                    fontSize: 13.5 * scale,
                                  ),
                                ),
                              )
                            else
                              for (var i = 0; i < starredApps.length; i++) ...[
                                _FavouriteRow(
                                  app: starredApps[i],
                                  colorFilter: iconColorFilter,
                                  scale: scale,
                                  onRemove: () =>
                                      unawaited(_removeFavourite(starredApps[i])),
                                ),
                                if (i < starredApps.length - 1)
                                  _GlassDivider(),
                              ],
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.tonalIcon(
                                onPressed:
                                    starredApps.length >= kMaxStarredApps
                                        ? null
                                        : () => unawaited(_addFavourite()),
                                icon: const Icon(Icons.add_rounded, size: 19),
                                label: const Text('Add app to favourites'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Wallpaper
                        _GlassSection(
                          icon: Icons.wallpaper_rounded,
                          title: 'Wallpaper',
                          subtitle:
                              'Override locally or follow Android wallpaper',
                          accent: accentSecondary,
                          scale: scale,
                          children: [
                            _WallpaperPreview(scale: scale),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: FilledButton.icon(
                                    onPressed: () => unawaited(_pickWallpaper()),
                                    icon: const Icon(
                                      Icons.photo_library_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Replace'),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: FilledButton.tonalIcon(
                                    onPressed: () =>
                                        unawaited(_makeWallpaperDefault()),
                                    icon: const Icon(
                                      Icons.wallpaper_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Default'),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Center(
                              child: TextButton.icon(
                                onPressed: () => unawaited(_resetWallpaper()),
                                icon: const Icon(
                                  Icons.refresh_rounded,
                                  size: 17,
                                ),
                                label: const Text('Clear Stillmax override'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Home & Header
                        _GlassSection(
                          icon: Icons.dashboard_customize_rounded,
                          title: 'Home & Header',
                          subtitle: 'Spacing, weather, and right header widget',
                          accent: accentPrimary,
                          scale: scale,
                          children: [
                            _GlassActionTile(
                              icon: Icons.tune_rounded,
                              accent: accentPrimary,
                              title: 'Adjust Layout Spacing',
                              subtitle: 'Fine-tune home screen section gaps',
                              scale: scale,
                              trailing: const Icon(
                                Icons.chevron_right_rounded,
                                color: Colors.white54,
                              ),
                              onTap: () => unawaited(_enterLayoutAdjustMode()),
                            ),
                            _GlassDivider(),
                            _GlassActionTile(
                              icon: Icons.wb_sunny_rounded,
                              accent: accentSecondary,
                              title: 'Weather widget',
                              subtitle: showWeatherWidget
                                  ? 'Shown in header (double-tap to switch style)'
                                  : 'Hidden from header',
                              scale: scale,
                              trailing: Switch.adaptive(
                                value: showWeatherWidget,
                                onChanged: (value) => unawaited(
                                  _updateShowWeatherWidget(value),
                                ),
                                activeThumbColor: accentSecondary,
                              ),
                            ),
                            _GlassDivider(),
                            _HeaderWidgetSlotRow(
                              title: 'Right Widget Slot',
                              widgetId: rightWidgetSlotId,
                              scale: scale,
                              onAdd: () => unawaited(_addRightWidgetSlot()),
                              onRemove: rightWidgetSlotId == null
                                  ? null
                                  : () => unawaited(
                                      _removeRightWidgetSlot(rightWidgetSlotId),
                                    ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Appearance: Theme, Clock Style, Icon Theme, Font Size
                        _GlassSection(
                          icon: Icons.palette_rounded,
                          title: 'Appearance',
                          subtitle: 'Theme, clock, icon packs, and text scale',
                          accent: accentSecondary,
                          scale: scale,
                          children: [
                            Text(
                              'Theme',
                              style: AppTypography.labelMedium.copyWith(
                                color: cs.onSurfaceVariant,
                                letterSpacing: 0.6,
                              ),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: SegmentedButton<StillmaxThemeMode>(
                                showSelectedIcon: false,
                                style: ButtonStyle(
                                  side: WidgetStatePropertyAll(
                                    BorderSide(
                                      color: cs.onSurface.withValues(
                                        alpha: 0.14,
                                      ),
                                    ),
                                  ),
                                  backgroundColor:
                                      WidgetStateProperty.resolveWith((states) {
                                        if (states.contains(
                                          WidgetState.selected,
                                        )) {
                                          return accentSecondary.withValues(
                                            alpha: isLight ? 0.16 : 0.24,
                                          );
                                        }
                                        return cs.onSurface.withValues(
                                          alpha: 0.04,
                                        );
                                      }),
                                  foregroundColor:
                                      WidgetStateProperty.resolveWith((states) {
                                        if (states.contains(
                                          WidgetState.selected,
                                        )) {
                                          return isLight
                                              ? accentSecondary
                                              : Colors.white;
                                        }
                                        return cs.onSurfaceVariant;
                                      }),
                                ),
                                segments: const [
                                  ButtonSegment(
                                    value: StillmaxThemeMode.light,
                                    icon: Icon(Icons.light_mode_rounded, size: 16),
                                    label: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text('Light'),
                                    ),
                                  ),
                                  ButtonSegment(
                                    value: StillmaxThemeMode.dark,
                                    icon: Icon(Icons.dark_mode_rounded, size: 16),
                                    label: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text('Dark'),
                                    ),
                                  ),
                                  ButtonSegment(
                                    value: StillmaxThemeMode.amoled,
                                    icon: Icon(Icons.contrast_rounded, size: 16),
                                    label: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text('AMOLED'),
                                    ),
                                  ),
                                ],
                                selected: {themeMode},
                                onSelectionChanged: (sel) => unawaited(
                                  ref
                                      .read(proConfigProvider.notifier)
                                      .setThemeMode(sel.first),
                                ),
                              ),
                            ),
                            const SizedBox(height: 18),
                            Text(
                              'Clock style',
                              style: AppTypography.labelMedium.copyWith(
                                color: cs.onSurfaceVariant,
                                letterSpacing: 0.6,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Double-tap the home clock to cycle themes.',
                              style: TextStyle(
                                fontSize: 11.5 * scale,
                                color: cs.onSurfaceVariant.withValues(
                                  alpha: 0.78,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final style in kClockStyles)
                                  ChoiceChip(
                                    label: Text(style.label),
                                    selected: clockStyle == style.id,
                                    onSelected: (_) =>
                                        unawaited(_updateClockStyle(style.id)),
                                    selectedColor: accentSecondary.withValues(
                                      alpha: isLight ? 0.16 : 0.22,
                                    ),
                                    backgroundColor: cs.onSurface.withValues(
                                      alpha: 0.05,
                                    ),
                                    labelStyle: TextStyle(
                                      color: clockStyle == style.id
                                          ? accentSecondary
                                          : cs.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    side: BorderSide(
                                      color: clockStyle == style.id
                                          ? accentSecondary
                                          : cs.onSurface.withValues(
                                              alpha: 0.14,
                                            ),
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 18),
                            Text(
                              'Icon theme',
                              style: AppTypography.labelMedium.copyWith(
                                color: cs.onSurfaceVariant,
                                letterSpacing: 0.6,
                              ),
                            ),
                            const SizedBox(height: 10),
                            GridView.count(
                              crossAxisCount: 2,
                              crossAxisSpacing: 10,
                              mainAxisSpacing: 10,
                              childAspectRatio: 1.38,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              children: [
                                for (final theme in AppIconTheme.values)
                                  _IconThemeCard(
                                    theme: theme,
                                    selected: theme == iconTheme,
                                    accent: accentSecondary,
                                    previewApps: apps
                                        .take(3)
                                        .toList(growable: false),
                                    onTap: () =>
                                        unawaited(_updateIconTheme(theme)),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 18),
                            Text(
                              'App font size',
                              style: AppTypography.labelMedium.copyWith(
                                color: cs.onSurfaceVariant,
                                letterSpacing: 0.6,
                              ),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: SegmentedButton<double>(
                                showSelectedIcon: false,
                                style: ButtonStyle(
                                  side: WidgetStatePropertyAll(
                                    BorderSide(
                                      color: cs.onSurface.withValues(
                                        alpha: 0.14,
                                      ),
                                    ),
                                  ),
                                  backgroundColor:
                                      WidgetStateProperty.resolveWith((states) {
                                        if (states.contains(
                                          WidgetState.selected,
                                        )) {
                                          return accentPrimary.withValues(
                                            alpha: isLight ? 0.16 : 0.24,
                                          );
                                        }
                                        return cs.onSurface.withValues(
                                          alpha: 0.04,
                                        );
                                      }),
                                  foregroundColor:
                                      WidgetStateProperty.resolveWith((states) {
                                        if (states.contains(
                                          WidgetState.selected,
                                        )) {
                                          return isLight
                                              ? accentPrimary
                                              : Colors.white;
                                        }
                                        return cs.onSurfaceVariant;
                                      }),
                                ),
                                segments: const [
                                  ButtonSegment(
                                    value: 0.85,
                                    label: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text('Small'),
                                    ),
                                  ),
                                  ButtonSegment(
                                    value: 1.0,
                                    label: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text('Medium'),
                                    ),
                                  ),
                                  ButtonSegment(
                                    value: 1.15,
                                    label: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text('Large'),
                                    ),
                                  ),
                                ],
                                selected: {selectedFont},
                                onSelectionChanged: (sel) =>
                                    unawaited(_updateFontSize(sel.first)),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Privacy & About
                        _GlassSection(
                          icon: Icons.shield_outlined,
                          title: 'Privacy & About',
                          subtitle: 'Vault access and launcher details',
                          accent: accentPrimary,
                          scale: scale,
                          children: [
                            _GlassActionTile(
                              icon: Icons.lock_outline_rounded,
                              accent: accentSecondary,
                              title: 'Black Box Vault',
                              subtitle: 'Tap media player 4x to unlock',
                              scale: scale,
                              trailing: FilledButton.tonal(
                                onPressed: () =>
                                    unawaited(_openBlackBoxSettings()),
                                style: FilledButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                ),
                                child: const Text('Manage'),
                              ),
                            ),
                            _GlassDivider(),
                            _GlassActionTile(
                              icon: Icons.info_outline_rounded,
                              accent: accentPrimary,
                              title: 'Stillmax Launcher',
                              subtitle: 'Version 0.1.15',
                              scale: scale,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GlassSection extends StatelessWidget {
  const _GlassSection({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.scale,
    required this.children,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;
  final double scale;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final isAmoled = cs.surface == Colors.black;
    return GlassCard(
      reducedBlur: true,
      accentTint: accent,
      backgroundColor: isLight
          ? Colors.white.withValues(alpha: 0.78)
          : (isAmoled
                ? const Color(0xFF0A0A0D)
                : AppColors.surfaceContainer.withValues(alpha: 0.56)),
      borderColor: cs.onSurface.withValues(alpha: isLight ? 0.08 : 0.12),
      borderRadius: BorderRadius.circular(24),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: accent.withValues(alpha: 0.28)),
                ),
                child: Icon(icon, size: 18, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTypography.titleMedium.copyWith(
                        color: cs.onSurface,
                        fontSize: 16 * scale,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: AppTypography.bodySmall.copyWith(
                        color: cs.onSurfaceVariant.withValues(
                          alpha: 0.82,
                        ),
                        fontSize: 11.5 * scale,
                      ),
                    ),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

class _CountBadge extends StatelessWidget {
  const _CountBadge({required this.text, required this.accent});

  final String text;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: accent,
        ),
      ),
    );
  }
}

class _GlassDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 16,
      thickness: 0.7,
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.09),
    );
  }
}

class _GlassActionTile extends StatelessWidget {
  const _GlassActionTile({
    required this.icon,
    required this.accent,
    required this.title,
    required this.subtitle,
    required this.scale,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String subtitle;
  final double scale;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: cs.onSurface.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, size: 18, color: accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.bodyLarge.copyWith(
                    color: cs.onSurface,
                    fontSize: 14.5 * scale,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  subtitle,
                  style: AppTypography.bodySmall.copyWith(
                    color: cs.onSurfaceVariant.withValues(alpha: 0.82),
                    fontSize: 12 * scale,
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            trailing!,
          ],
        ],
      ),
    );

    if (onTap == null) return row;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: row,
      ),
    );
  }
}

class _FavouriteRow extends StatelessWidget {
  const _FavouriteRow({
    required this.app,
    required this.colorFilter,
    required this.scale,
    required this.onRemove,
  });

  final AppInfo app;
  final ColorFilter colorFilter;
  final double scale;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              color: Colors.white.withValues(alpha: 0.08),
            ),
            clipBehavior: Clip.antiAlias,
            child: app.icon.isNotEmpty
                ? ColorFiltered(
                    colorFilter: colorFilter,
                    child: Image.memory(
                      app.icon,
                      fit: BoxFit.cover,
                      cacheWidth: 96,
                    ),
                  )
                : const Icon(Icons.apps_rounded, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              app.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.bodyLarge.copyWith(
                color: Theme.of(context).colorScheme.onSurface,
                fontSize: 14.5 * scale,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Remove',
            icon: Icon(
              Icons.remove_circle_outline_rounded,
              color: AppColors.error.withValues(alpha: 0.88),
              size: 20,
            ),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}

class _WallpaperPreview extends ConsumerWidget {
  const _WallpaperPreview({required this.scale});

  final double scale;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wallpaperAsync = ref.watch(wallpaperBytesProvider);

    return Container(
      height: 168,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      clipBehavior: Clip.antiAlias,
      child: wallpaperAsync.when(
        data: (wallpaperBytes) {
          if (wallpaperBytes == null || wallpaperBytes.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.wallpaper_rounded,
                    size: 40,
                    color: AppColors.onSurfaceVariant.withValues(alpha: 0.5),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Using Android default wallpaper',
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppColors.onSurfaceVariant.withValues(alpha: 0.78),
                      fontSize: 13 * scale,
                    ),
                  ),
                ],
              ),
            );
          }
          return Image.memory(
            wallpaperBytes,
            fit: BoxFit.cover,
            width: double.infinity,
          );
        },
        loading: () => Center(
          child: CircularProgressIndicator(
            color: AppColors.onSurfaceVariant.withValues(alpha: 0.5),
          ),
        ),
        error: (_, errorTrace) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 40,
                color: AppColors.error.withValues(alpha: 0.6),
              ),
              const SizedBox(height: 8),
              Text(
                'Error loading wallpaper',
                style: AppTypography.bodyMedium.copyWith(
                  color: AppColors.error,
                  fontSize: 13 * scale,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderWidgetSlotRow extends StatelessWidget {
  const _HeaderWidgetSlotRow({
    required this.title,
    required this.widgetId,
    required this.onAdd,
    required this.onRemove,
    required this.scale,
  });

  final String title;
  final int? widgetId;
  final VoidCallback onAdd;
  final VoidCallback? onRemove;
  final double scale;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppTypography.bodyLarge.copyWith(
                  fontSize: 14.5 * scale,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                widgetId == null ? 'Empty' : 'Widget #$widgetId',
                style: AppTypography.bodySmall.copyWith(
                  color: Theme.of(context)
                      .colorScheme
                      .onSurfaceVariant
                      .withValues(alpha: 0.82),
                  fontSize: 12 * scale,
                ),
              ),
            ],
          ),
        ),
        Wrap(
          spacing: 6,
          children: [
            FilledButton.tonal(
              onPressed: onAdd,
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              child: Text(widgetId == null ? 'Add' : 'Replace'),
            ),
            if (onRemove != null)
              TextButton(
                onPressed: onRemove,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: AppColors.error,
                ),
                child: const Text('Remove'),
              ),
          ],
        ),
      ],
    );
  }
}

class _IconThemeCard extends StatelessWidget {
  const _IconThemeCard({
    required this.theme,
    required this.selected,
    required this.accent,
    required this.previewApps,
    required this.onTap,
  });

  final AppIconTheme theme;
  final bool selected;
  final Color accent;
  final List<AppInfo> previewApps;
  final VoidCallback onTap;

  Widget _buildIconWithTheme(AppInfo app) {
    switch (theme) {
      case AppIconTheme.defaultTheme:
        return app.icon.isNotEmpty
            ? Image.memory(
                app.icon,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                cacheWidth: 80,
              )
            : const Icon(Icons.apps_rounded, size: 16);

      case AppIconTheme.dark:
        final filter = IconThemeService.getColorFilterForTheme(theme);
        return app.icon.isNotEmpty
            ? ColorFiltered(
                colorFilter: filter,
                child: Image.memory(
                  app.icon,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  cacheWidth: 80,
                ),
              )
            : const Icon(Icons.apps_rounded, size: 16);

      case AppIconTheme.fun:
        final iconData = funIconMap[app.packageName] ?? funFallbackIcon;
        final bgColor = getColorFromPackageName(app.packageName);
        return Container(
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Center(child: FaIcon(iconData, size: 15, color: Colors.white)),
        );

      case AppIconTheme.cute:
        final iconData = cuteIconMap[app.packageName] ?? cuteFallbackIcon;
        final bgColor = getPastelColorFromPackageName(app.packageName);
        return Container(
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Center(
            child: Icon(
              iconData,
              size: 15,
              color: Colors.black.withValues(alpha: 0.7),
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.14)
              : cs.onSurface.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? accent
                : cs.onSurface.withValues(alpha: 0.12),
            width: selected ? 1.6 : 1.0,
          ),
        ),
        child: Stack(
          children: [
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final app in previewApps)
                      Container(
                        width: 28,
                        height: 28,
                        margin: const EdgeInsets.symmetric(horizontal: 2.5),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          color:
                              theme == AppIconTheme.fun ||
                                      theme == AppIconTheme.cute
                                  ? Colors.transparent
                                  : cs.onSurface.withValues(alpha: 0.08),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: _buildIconWithTheme(app),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  IconThemeService.getThemeName(theme),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: selected ? cs.onSurface : cs.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            if (selected)
              Positioned(
                top: 0,
                right: 0,
                child: Icon(Icons.check_circle_rounded, color: accent, size: 16),
              ),
          ],
        ),
      ),
    );
  }
}

class _AppPickerSheet extends ConsumerStatefulWidget {
  const _AppPickerSheet({required this.apps, required this.currentStarred});

  final List<AppInfo> apps;
  final Set<String> currentStarred;

  @override
  ConsumerState<_AppPickerSheet> createState() => _AppPickerSheetState();
}

class _AppPickerSheetState extends ConsumerState<_AppPickerSheet> {
  String _searchQuery = '';

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider).valueOrNull;
    final scale = settings?.fontScaleFactor ?? 1.0;
    final iconTheme = ref.watch(iconThemeProvider);

    final filteredApps = widget.apps
        .where((app) {
          final notStarred =
              !identityCollectionContainsApp(widget.currentStarred, app);
          if (_searchQuery.isEmpty) return notStarred;
          return notStarred &&
              app.name.toLowerCase().contains(_searchQuery.toLowerCase());
        })
        .toList(growable: false);

    final cs = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          decoration: BoxDecoration(
            color: cs.surface.withValues(alpha: 0.92),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(color: cs.onSurface.withValues(alpha: 0.14)),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  children: [
                    Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: cs.onSurface.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      onChanged: (value) =>
                          setState(() => _searchQuery = value),
                      style: AppTypography.bodyLarge.copyWith(
                        color: cs.onSurface,
                        fontSize: 15 * scale,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Search apps...',
                        prefixIcon: const Icon(Icons.search_rounded),
                        filled: true,
                        fillColor: cs.onSurface.withValues(alpha: 0.06),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: filteredApps.length,
                  itemBuilder: (context, index) {
                    final app = filteredApps[index];
                    return ListTile(
                      leading: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          color: cs.onSurface.withValues(alpha: 0.08),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: app.icon.isNotEmpty
                            ? ColorFiltered(
                                colorFilter:
                                    IconThemeService.getColorFilterForTheme(
                                      iconTheme,
                                    ),
                                child: Image.memory(
                                  app.icon,
                                  fit: BoxFit.cover,
                                  cacheWidth: 96,
                                ),
                              )
                            : const Icon(Icons.apps_rounded),
                      ),
                      title: Text(
                        app.name,
                        style: AppTypography.bodyLarge.copyWith(
                          color: cs.onSurface,
                          fontSize: 15 * scale,
                        ),
                      ),
                      onTap: () => Navigator.of(context).pop(app),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

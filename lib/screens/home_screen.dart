import 'dart:async';
import 'dart:math' show min;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/app_service.dart';
import '../services/gesture_recognizer.dart';
import '../services/habit_engine.dart';
import '../state/app_list_provider.dart';
import '../state/pro_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/action_ghost_bar.dart';
import '../widgets/alphabet_sidebar.dart';
import '../widgets/app_list_tile.dart';
import '../widgets/gesture_pad_overlay.dart';
import '../widgets/glass_card.dart';
import '../widgets/time_header.dart';
import 'app_drawer.dart';
import 'black_box_password_screen.dart';
import 'pro_studio_screen.dart';
import 'stillmax_settings_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

sealed class _HomeListItem {
  const _HomeListItem();
}

final class _HeaderItem extends _HomeListItem {
  const _HeaderItem(this.letter);
  final String letter;
}

final class _AppItem extends _HomeListItem {
  const _AppItem(this.app);
  final AppInfo app;
}

class _IndexedAppList {
  const _IndexedAppList({
    required this.items,
    required this.letterOffsets,
    required this.sortedLetters,
    required this.sortedOffsets,
  });

  final List<_HomeListItem> items;
  final Map<String, double> letterOffsets;
  final List<String> sortedLetters;
  final List<double> sortedOffsets;
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  static const double _homeSidebarTouchWidth = 40.0;
  static const double _homeSidebarItemWidth = 28.0;
  static const double _homeSidebarEdgeActivationSlop = 12.0;
  static const double _sectionHeaderHeight = 30.0;
  static const double _appRowHeight = 64.0;
  static const String _miscSidebarLetter = '\$';

  final ScrollController _appsScrollController = ScrollController();
  final ValueNotifier<String> _sidebarActiveLetter = ValueNotifier<String>('★');
  final ValueNotifier<bool> _isAppsScrolling = ValueNotifier<bool>(false);

  Timer? _scrollIdleTimer;
  Timer? _sidebarSyncSuppressionTimer;
  bool _showAppDrawer = false;
  bool _showGesturePad = false;
  String? _drawerInitialLetter;
  bool _isAllAppsMode = false;
  double? _swipeUpStartX;
  double _downwardDragDy = 0.0;
  bool _isScrollDrivenSidebarSyncSuppressed = false;
  bool _isSidebarInteractionActive = false;
  StreamSubscription<void>? _homeSubscription;

  // Cached virtualized index so scrolling/sidebar drags never regroup apps.
  List<AppInfo>? _cachedSourceApps;
  double _cachedFavoritesSpacing = -1;
  _IndexedAppList _indexed = const _IndexedAppList(
    items: <_HomeListItem>[],
    letterOffsets: <String, double>{},
    sortedLetters: <String>[],
    sortedOffsets: <double>[],
  );
  double _lastContentTopOffset = 32.0;

  @override
  void initState() {
    super.initState();
    _appsScrollController.addListener(_onAppsScroll);
    // Set system UI for edge-to-edge
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    );

    // Subscribe to home button events
    final appService = ref.read(appServiceProvider);
    _homeSubscription = appService.onHomePressed.listen((_) {
      if (mounted && _showAppDrawer) {
        _closeAppDrawer();
      }
    });
  }

  @override
  void dispose() {
    _scrollIdleTimer?.cancel();
    _sidebarSyncSuppressionTimer?.cancel();
    _homeSubscription?.cancel();
    _sidebarActiveLetter.dispose();
    _isAppsScrolling.dispose();
    _appsScrollController
      ..removeListener(_onAppsScroll)
      ..dispose();
    super.dispose();
  }

  _IndexedAppList _ensureIndexed(List<AppInfo> apps, double favoritesSpacing) {
    if (identical(_cachedSourceApps, apps) &&
        _cachedFavoritesSpacing == favoritesSpacing) {
      return _indexed;
    }
    _cachedSourceApps = apps;
    _cachedFavoritesSpacing = favoritesSpacing;
    _lastContentTopOffset = favoritesSpacing + 24.0;

    final grouped = <String, List<AppInfo>>{
      for (int i = 0; i < 26; i++) String.fromCharCode(65 + i): <AppInfo>[],
      _miscSidebarLetter: <AppInfo>[],
    };
    for (final app in apps) {
      final trimmed = app.name.trim();
      if (trimmed.isEmpty) continue;
      final firstChar = trimmed[0].toUpperCase();
      (grouped[firstChar] ?? grouped[_miscSidebarLetter]!).add(app);
    }

    final items = <_HomeListItem>[];
    final letterOffsets = <String, double>{};
    final sortedLetters = <String>[];
    final sortedOffsets = <double>[];
    var y = _lastContentTopOffset;

    for (final entry in grouped.entries) {
      if (entry.value.isEmpty) continue;
      letterOffsets[entry.key] = y;
      sortedLetters.add(entry.key);
      sortedOffsets.add(y);
      items.add(_HeaderItem(entry.key));
      y += _sectionHeaderHeight;
      for (final app in entry.value) {
        items.add(_AppItem(app));
        y += _appRowHeight;
      }
    }

    _indexed = _IndexedAppList(
      items: items,
      letterOffsets: letterOffsets,
      sortedLetters: sortedLetters,
      sortedOffsets: sortedOffsets,
    );
    return _indexed;
  }

  void _onAppsScroll() {
    if (!_isAppsScrolling.value) {
      _isAppsScrolling.value = true;
    }

    _scrollIdleTimer?.cancel();
    _scrollIdleTimer = Timer(const Duration(milliseconds: 140), () {
      if (!mounted) return;
      _syncSidebarActiveLetterFromScroll();
      _isAppsScrolling.value = false;
    });

    _syncSidebarActiveLetterFromScroll();
  }

  void _setSidebarActiveLetter(String letter) {
    if (_sidebarActiveLetter.value == letter || !mounted) {
      return;
    }
    _sidebarActiveLetter.value = letter;
  }

  void _suppressScrollDrivenSidebarSync([
    Duration duration = const Duration(milliseconds: 220),
  ]) {
    _sidebarSyncSuppressionTimer?.cancel();
    _isScrollDrivenSidebarSyncSuppressed = true;
    _sidebarSyncSuppressionTimer = Timer(duration, () {
      if (!mounted) return;
      _isScrollDrivenSidebarSyncSuppressed = false;
      _syncSidebarActiveLetterFromScroll();
    });
  }

  void _syncSidebarActiveLetterFromScroll() {
    if (!_isAllAppsMode ||
        _isScrollDrivenSidebarSyncSuppressed ||
        _isSidebarInteractionActive ||
        !_appsScrollController.hasClients) {
      return;
    }
    final offsets = _indexed.sortedOffsets;
    final letters = _indexed.sortedLetters;
    if (offsets.isEmpty) return;

    final probe = _appsScrollController.offset + 28.0;
    var lo = 0;
    var hi = offsets.length - 1;
    var idx = 0;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (offsets[mid] <= probe) {
        idx = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    _setSidebarActiveLetter(letters[idx]);
  }

  void _openAppDrawer({String? letter}) {
    setState(() {
      _drawerInitialLetter = letter;
      _showAppDrawer = true;
    });
  }

  void _closeAppDrawer() {
    if (!mounted) return;
    setState(() {
      _showAppDrawer = false;
      _drawerInitialLetter = null;
    });
  }

  void _openStillmaxSettings() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const StillmaxSettingsScreen()),
    );
  }

  void _openProStudio() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ProStudioScreen()),
    );
  }

  Future<void> _openBlackBoxFromShortcut() async {
    final isSet = await ref.read(blackBoxNotifierProvider).isPasswordSet();
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BlackBoxPasswordScreen(
          mode: isSet ? BlackBoxMode.verify : BlackBoxMode.setup,
        ),
      ),
    );
  }

  Future<void> _handleGestureMatch(GestureMatch match) async {
    if (mounted) {
      setState(() => _showGesturePad = false);
    }
    final binding = match.binding;
    if (binding.targetKind == GestureTargetKind.app) {
      final apps = ref.read(displayAppsProvider);
      for (final app in apps) {
        if (appIdentityKey(app) == binding.targetId ||
            app.packageName == binding.targetId) {
          if (!mounted) return;
          await smartLaunchApp(context, ref, app);
          return;
        }
      }
      return;
    }

    switch (binding.targetId) {
      case 'open_search':
        _openAppDrawer();
        break;
      case 'toggle_focus':
        await ref.read(proConfigProvider.notifier).cycleFocusMode();
        break;
      case 'open_vault':
        await _openBlackBoxFromShortcut();
        break;
      case 'open_studio':
        _openProStudio();
        break;
      case 'open_settings':
        _openStillmaxSettings();
        break;
      default:
        break;
    }
  }

  void _goToFavorites() {
    final alreadyAtFavorites = !_isAllAppsMode;
    final hasClients = _appsScrollController.hasClients;
    final atTop = !hasClients || _appsScrollController.offset <= 0.5;

    if (alreadyAtFavorites && atTop) {
      return;
    }

    if (!alreadyAtFavorites) {
      _sidebarActiveLetter.value = '★';
      setState(() {
        _isAllAppsMode = false;
      });
    } else {
      _setSidebarActiveLetter('★');
    }

    if (hasClients) {
      if (atTop) {
        _appsScrollController.jumpTo(0);
      } else {
        _appsScrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
        );
      }
    }

    _suppressScrollDrivenSidebarSync();
  }

  void _jumpToLetterInstant(String letter) {
    final target = _indexed.letterOffsets[letter];
    if (target == null) return;
    if (!_isAllAppsMode) {
      setState(() => _isAllAppsMode = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_appsScrollController.hasClients) return;
        final max = _appsScrollController.position.maxScrollExtent;
        _appsScrollController.jumpTo(target.clamp(0.0, max));
      });
      return;
    }
    if (!_appsScrollController.hasClients) return;
    final max = _appsScrollController.position.maxScrollExtent;
    _appsScrollController.jumpTo(target.clamp(0.0, max));
  }

  void _scrollToSection(String letter) {
    _setSidebarActiveLetter(letter);
    _suppressScrollDrivenSidebarSync();
    _jumpToLetterInstant(letter);
  }

  double _sidebarProtectedBoundary(
    double screenWidth,
    double sidebarHorizontalOffset,
  ) {
    const guardPx = 20.0;
    final rightProtectionBoundary =
        screenWidth -
        (sidebarHorizontalOffset +
            _homeSidebarTouchWidth +
            _homeSidebarEdgeActivationSlop +
            guardPx);
    return min(screenWidth * 0.75, rightProtectionBoundary);
  }

  void _onSidebarLetterTap(String letter) {
    if (letter == '#') {
      _openStillmaxSettings();
      return;
    }

    if (letter == '★') {
      _goToFavorites();
      return;
    }

    _scrollToSection(letter);
  }

  void _onSidebarInteractionStart() {
    _isSidebarInteractionActive = true;
  }

  void _onSidebarLetterPreview(String letter) {
    if (letter == '#') {
      return;
    }

    if (letter == '★') {
      if (!_isAllAppsMode) {
        _setSidebarActiveLetter('★');
        return;
      }
      _goToFavorites();
      return;
    }

    _isSidebarInteractionActive = true;
    _setSidebarActiveLetter(letter);
    _suppressScrollDrivenSidebarSync(const Duration(milliseconds: 350));
    _jumpToLetterInstant(letter);
  }

  void _onSidebarInteractionEnd(String? releasedLetter) {
    _isSidebarInteractionActive = false;
    if (releasedLetter == null ||
        releasedLetter == '★' ||
        releasedLetter == '#') {
      _suppressScrollDrivenSidebarSync(const Duration(milliseconds: 120));
      return;
    }
    _setSidebarActiveLetter(releasedLetter);
    _suppressScrollDrivenSidebarSync(const Duration(milliseconds: 160));
  }

  @override
  Widget build(BuildContext context) {
    final pro = ref.watch(proConfigProvider).valueOrNull;
    final themeMode = parseStillmaxThemeMode(pro?.themeMode);
    final isLight = themeMode == StillmaxThemeMode.light;
    final isAmoled = themeMode == StillmaxThemeMode.amoled;
    final cs = Theme.of(context).colorScheme;
    final dockBg = isLight
        ? Colors.white.withValues(alpha: 0.80)
        : (isAmoled
              ? const Color(0xCC060608)
              : const Color(0xB814141C));
    final dockBorder = cs.onSurface.withValues(alpha: isLight ? 0.12 : 0.16);
    final focusMode = pro?.focusMode ?? FocusMode.all;
    final distractionPkgs = pro?.distractionPackages ?? const <String>{};
    final reducedBlur = pro?.reducedBlurMode ?? false;
    final showAurora = pro?.ambientAuroraEnabled ?? true;
    final showGestureOrb = pro?.gestureOrbEnabled ?? true;
    final accent = ref.watch(accentPaletteProvider);

    final rawApps = ref.watch(displayAppsProvider);
    final apps = HabitEngine.applyFocusFilter(
      rawApps,
      focusMode,
      distractionPkgs,
    );
    final starredPackages = ref.watch(starredAppsProvider);
    final wallpaper = ref.watch(wallpaperBytesProvider).valueOrNull;
    final hasValidWallpaper =
        wallpaper != null &&
        wallpaper.isNotEmpty &&
        wallpaper.length <= kMaxWallpaperBytes;
    final settings = ref.watch(settingsProvider).valueOrNull;
    final scale = settings?.fontScaleFactor ?? 1.0;
    final clockSpacing = (settings?.clockSpacing ?? 40.0).clamp(0.0, 200.0);
    final favoritesSpacing = (settings?.favoritesSpacing ?? 8.0).clamp(
      0.0,
      100.0,
    );
    final sidebarSpacing = (settings?.sidebarSpacing ?? 16.0).clamp(0.0, 100.0);
    final sidebarHorizontalOffset = (settings?.sidebarHorizontalOffset ?? 16.0)
        .clamp(0.0, 100.0);
    final layoutAdjustMode = ref.watch(layoutAdjustModeProvider);

    final navBarHeight = MediaQuery.of(context).padding.bottom;
    final screenWidth = MediaQuery.of(context).size.width;

    final alphabetLetters = List<String>.generate(
      26,
      (index) => String.fromCharCode(65 + index),
      growable: false,
    );
    final sectionLetters = [...alphabetLetters, _miscSidebarLetter];
    final sidebarLetters = ['★', ...sectionLetters, '#'];

    final indexed = _ensureIndexed(apps, favoritesSpacing);
    final availableSidebarLetters = {
      '★',
      ...indexed.sortedLetters,
      '#',
    };

    final List<AppInfo> favoriteApps;
    final String sectionTitle;

    if (!_isAllAppsMode) {
      favoriteApps = apps
          .where((app) => identityCollectionContainsApp(starredPackages, app))
          .toList(growable: false);
      sectionTitle = 'FAVOURITES';
    } else {
      favoriteApps = const <AppInfo>[];
      sectionTitle = 'ALL APPS';
    }

    return PopScope(
      canPop: !_showAppDrawer && !_showGesturePad,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _showGesturePad) {
          setState(() => _showGesturePad = false);
        } else if (!didPop && _showAppDrawer) {
          _closeAppDrawer();
        }
      },
      child: Stack(
        children: [
          // Single cached background layer — zero per-frame full-screen BackdropFilter!
          Positioned.fill(
            child: RepaintBoundary(
              child: hasValidWallpaper
                  ? (reducedBlur
                        ? Image.memory(
                            wallpaper,
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                            errorBuilder: (_, _, _) =>
                                Container(color: const Color(0xFF090909)),
                          )
                        : ImageFiltered(
                            imageFilter: ImageFilter.blur(
                              sigmaX: 6,
                              sigmaY: 6,
                            ),
                            child: Image.memory(
                              wallpaper,
                              fit: BoxFit.cover,
                              gaplessPlayback: true,
                              errorBuilder: (_, _, _) =>
                                  Container(color: const Color(0xFF090909)),
                            ),
                          ))
                  : LiquidAuroraBackground(
                      primary: accent.primary,
                      secondary: accent.secondary,
                      opacity: isAmoled ? 0.0 : (showAurora ? 1.0 : 0.0),
                    ),
            ),
          ),
          if (!isAmoled || hasValidWallpaper)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: isLight
                          ? [
                              Colors.white.withValues(
                                alpha: hasValidWallpaper ? 0.62 : 0.0,
                              ),
                              Colors.white.withValues(
                                alpha: hasValidWallpaper ? 0.78 : 0.0,
                              ),
                            ]
                          : [
                              Colors.black.withValues(
                                alpha: isAmoled ? 0.65 : accent.topScrimAlpha,
                              ),
                              Colors.black.withValues(
                                alpha: isAmoled ? 0.82 : 0.44,
                              ),
                            ],
                    ),
                  ),
                ),
              ),
            ),
          Scaffold(
            backgroundColor: Colors.transparent,
            body: GestureDetector(
              behavior: HitTestBehavior.translucent,
              child: Column(
                children: [
                  // ZONE 1 — Fixed header, never scrolls
                  Padding(
                    padding: EdgeInsets.only(top: clockSpacing),
                    child: const TimeHeader(),
                  ),
                  const ActionGhostBar(),

                  // ZONE 2 — Favorites list (static, no scroll)
                  Expanded(
                    child: Stack(
                      children: [
                        GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onVerticalDragDown: (details) {
                            _swipeUpStartX = details.globalPosition.dx;
                            _downwardDragDy = 0.0;
                          },
                          onVerticalDragUpdate: (details) {
                            _downwardDragDy =
                                (_downwardDragDy + details.delta.dy).clamp(
                                  0.0,
                                  5000.0,
                                );
                          },
                          onVerticalDragCancel: () {
                            _swipeUpStartX = null;
                            _downwardDragDy = 0.0;
                          },
                          onVerticalDragEnd: (details) {
                            final startX = _swipeUpStartX;
                            _swipeUpStartX = null;
                            final dragDistance = _downwardDragDy;
                            _downwardDragDy = 0.0;
                            final velocity = details.primaryVelocity;

                            if (startX == null) {
                              return;
                            }

                            final allowedBoundary = _sidebarProtectedBoundary(
                              screenWidth,
                              sidebarHorizontalOffset,
                            );
                            if (startX > allowedBoundary) {
                              return;
                            }

                            if (_isAllAppsMode) {
                              final atTop =
                                  !_appsScrollController.hasClients ||
                                  _appsScrollController.offset <= 4.0;

                              // In all-apps list at top (A), downward slide returns to favourites.
                              if (atTop &&
                                  ((velocity != null && velocity > 100) ||
                                      dragDistance > 24.0)) {
                                _goToFavorites();
                              }
                              return;
                            }

                            if (velocity != null && velocity < -100) {
                              _openAppDrawer();
                            }
                          },
                          child: CustomScrollView(
                            controller: _appsScrollController,
                            physics: !_isAllAppsMode
                                ? const NeverScrollableScrollPhysics()
                                : const ClampingScrollPhysics(),
                            slivers: [
                              SliverToBoxAdapter(
                                child: SizedBox(height: favoritesSpacing),
                              ),
                              SliverToBoxAdapter(
                                child: SizedBox(
                                  height: 24,
                                  child: Padding(
                                    padding: const EdgeInsets.only(
                                      left: 16,
                                      top: 4,
                                      bottom: 2,
                                    ),
                                    child: AnimatedSwitcher(
                                      duration: const Duration(
                                        milliseconds: 180,
                                      ),
                                      child: Row(
                                        key: ValueKey(sectionTitle),
                                        children: [
                                          if (!_isAllAppsMode) ...[
                                            Icon(
                                              Icons.star,
                                              color: accent.secondary,
                                              size: 16,
                                            ),
                                            const SizedBox(width: 6),
                                          ],
                                          Text(
                                            sectionTitle,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: cs.onSurface.withValues(
                                                alpha: 0.45,
                                              ),
                                              letterSpacing: 1.0,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              if (!_isAllAppsMode)
                                if (favoriteApps.isEmpty)
                                  SliverToBoxAdapter(
                                    child: Padding(
                                      padding: const EdgeInsets.only(
                                        left: 16,
                                        right: 52,
                                        top: 6,
                                      ),
                                      child: Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: cs.onSurface.withValues(
                                            alpha: 0.06,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: Text(
                                          'No favourites yet. Long-press any app to pin, or open sidebar ⚙ / Pro Studio.',
                                          style: TextStyle(
                                            fontSize: 12 * scale,
                                            color: cs.onSurface.withValues(
                                              alpha: 0.55,
                                            ),
                                            fontStyle: FontStyle.italic,
                                          ),
                                        ),
                                      ),
                                    ),
                                  )
                                else
                                  SliverFixedExtentList(
                                    itemExtent: _appRowHeight,
                                    delegate: SliverChildBuilderDelegate(
                                      (context, index) {
                                        final app = favoriteApps[index];
                                        return Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                          ),
                                          child: AppListTile(
                                            app: app,
                                            starred: true,
                                            showDivider: false,
                                          ),
                                        );
                                      },
                                      childCount: favoriteApps.length,
                                      addAutomaticKeepAlives: false,
                                    ),
                                  )
                              else if (indexed.items.isEmpty)
                                SliverToBoxAdapter(
                                  child: Padding(
                                    padding: const EdgeInsets.only(
                                      left: 16,
                                      right: 52,
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: cs.onSurface.withValues(
                                          alpha: 0.06,
                                        ),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        'No apps available',
                                        style: TextStyle(
                                          fontSize: 12 * scale,
                                          color: cs.onSurface.withValues(
                                            alpha: 0.55,
                                          ),
                                          fontStyle: FontStyle.italic,
                                        ),
                                      ),
                                    ),
                                  ),
                                )
                              else
                                SliverList(
                                  delegate: SliverChildBuilderDelegate(
                                    (context, index) {
                                      final item = indexed.items[index];
                                      return switch (item) {
                                        _HeaderItem(:final letter) => SizedBox(
                                          height: _sectionHeaderHeight,
                                          child: Padding(
                                            padding: const EdgeInsets.only(
                                              left: 16,
                                              top: 8,
                                              bottom: 2,
                                            ),
                                            child: Text(
                                              letter,
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: cs.onSurface.withValues(
                                                  alpha: 0.45,
                                                ),
                                                letterSpacing: 1.0,
                                              ),
                                            ),
                                          ),
                                        ),
                                        _AppItem(:final app) => Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                          ),
                                          child: AppListTile(
                                            app: app,
                                            starred:
                                                identityCollectionContainsApp(
                                                  starredPackages,
                                                  app,
                                                ),
                                            showDivider: false,
                                          ),
                                        ),
                                      };
                                    },
                                    childCount: indexed.items.length,
                                    addAutomaticKeepAlives: false,
                                  ),
                                ),
                              SliverToBoxAdapter(
                                child: SizedBox(height: navBarHeight + 108),
                              ),
                            ],
                          ),
                        ),

                        // Smooth bottom fade scrim so scrolling apps dissolve cleanly behind dock & nav bar
                        if (!layoutAdjustMode)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            height: navBarHeight + 108,
                            child: IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      const Color(0x0009090D),
                                      const Color(0xC809090D),
                                      const Color(0xF009090D),
                                    ],
                                    stops: const [0.0, 0.52, 1.0],
                                  ),
                                ),
                              ),
                            ),
                          ),

                        // Alphabet sidebar — listens directly via ValueNotifiers so HomeScreen never rebuilds during scroll/drag.
                        Positioned(
                          right: 0,
                          top: min(sidebarSpacing, 16.0),
                          bottom: navBarHeight + 88,
                          child: RepaintBoundary(
                            child: ValueListenableBuilder<String>(
                              valueListenable: _sidebarActiveLetter,
                              builder: (context, activeLetter, _) {
                                return ValueListenableBuilder<bool>(
                                  valueListenable: _isAppsScrolling,
                                  builder: (context, isScrolling, _) {
                                    return AlphabetSidebar(
                                      letters: sidebarLetters,
                                      availableLetters: availableSidebarLetters,
                                      externallyActiveLetter: activeLetter,
                                      onLetterChanged: _onSidebarLetterTap,
                                      onLetterTap: _onSidebarLetterTap,
                                      onLetterPreview: _onSidebarLetterPreview,
                                      onInteractionStart:
                                          _onSidebarInteractionStart,
                                      onInteractionEnd:
                                          _onSidebarInteractionEnd,
                                      underflowLetter: '★',
                                      fontScaleFactor: scale,
                                      isScrolling: isScrolling,
                                      touchWidth: _homeSidebarTouchWidth,
                                      itemWidth: _homeSidebarItemWidth,
                                      rightInset: sidebarHorizontalOffset,
                                      edgeActivationSlop:
                                          _homeSidebarEdgeActivationSlop,
                                    );
                                  },
                                );
                              },
                            ),
                          ),
                        ),

                        // Liquid Glass Quick Dock (specular-tinted, zero live BackdropFilter per scroll frame!)
                        if (!layoutAdjustMode)
                          Positioned(
                            left: 16,
                            right: 16,
                            bottom: navBarHeight + 16,
                            child: RepaintBoundary(
                              child: Row(
                                children: [
                                  Expanded(
                                    child: GlassCard(
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.full,
                                      ),
                                      blurIntensity: 0,
                                      reducedBlur: true,
                                      accentTint: accent.primary,
                                      backgroundColor: dockBg,
                                      borderColor: dockBorder,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 12,
                                      ),
                                      onTap: () => _openAppDrawer(),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.search_rounded,
                                            size: 18,
                                            color: accent.secondary,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              focusMode == FocusMode.all
                                                  ? 'Search · calc · >cmd'
                                                  : '${focusMode.label} active',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 13,
                                                color: cs.onSurface.withValues(
                                                  alpha: 0.78,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  GlassCard(
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.full,
                                    ),
                                    blurIntensity: 0,
                                    reducedBlur: true,
                                    accentTint: focusMode == FocusMode.all
                                        ? accent.primary
                                        : accent.secondary,
                                    backgroundColor: focusMode == FocusMode.all
                                        ? dockBg
                                        : accent.secondary.withValues(
                                            alpha: 0.24,
                                          ),
                                    borderColor: focusMode == FocusMode.all
                                        ? dockBorder
                                        : accent.secondary.withValues(
                                            alpha: 0.55,
                                          ),
                                    padding: const EdgeInsets.all(12),
                                    onTap: () => unawaited(
                                      ref
                                          .read(proConfigProvider.notifier)
                                          .cycleFocusMode(),
                                    ),
                                    child: Icon(
                                      focusMode == FocusMode.night
                                          ? Icons.bedtime_rounded
                                          : (focusMode == FocusMode.deepWork
                                                ? Icons.spa_rounded
                                                : Icons
                                                      .filter_tilt_shift_rounded),
                                      size: 20,
                                      color: focusMode == FocusMode.all
                                          ? cs.onSurface.withValues(alpha: 0.72)
                                          : accent.secondary,
                                    ),
                                  ),
                                  if (showGestureOrb) ...[
                                    const SizedBox(width: 8),
                                    GlassCard(
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.full,
                                      ),
                                      blurIntensity: 0,
                                      reducedBlur: true,
                                      accentTint: accent.secondary,
                                      backgroundColor: dockBg,
                                      borderColor: accent.secondary.withValues(
                                        alpha: 0.38,
                                      ),
                                      padding: const EdgeInsets.all(12),
                                      onTap: () => setState(
                                        () => _showGesturePad = true,
                                      ),
                                      child: Icon(
                                        Icons.gesture_rounded,
                                        size: 20,
                                        color: accent.secondary,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(width: 8),
                                  GlassCard(
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.full,
                                    ),
                                    blurIntensity: 0,
                                    reducedBlur: true,
                                    accentTint: accent.primary,
                                    backgroundColor: dockBg,
                                    borderColor: dockBorder,
                                    padding: const EdgeInsets.all(12),
                                    onTap: _openProStudio,
                                    child: Icon(
                                      Icons.auto_awesome_rounded,
                                      size: 20,
                                      color: accent.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                        // Layout adjustment mode overlay with fade transition
                        if (layoutAdjustMode)
                          Positioned.fill(
                            child: AnimatedOpacity(
                              opacity: layoutAdjustMode ? 1.0 : 0.0,
                              duration: const Duration(milliseconds: 200),
                              child: IgnorePointer(
                                ignoring: !layoutAdjustMode,
                                child: _LayoutAdjustmentOverlay(
                                  currentClockSpacing: clockSpacing,
                                  currentFavoritesSpacing: favoritesSpacing,
                                  currentSidebarSpacing: sidebarSpacing,
                                  currentSidebarHorizontalOffset:
                                      sidebarHorizontalOffset,
                                  onClockSpacingChanged: (newSpacing) async {
                                    await ref
                                        .read(settingsNotifierProvider)
                                        .updateClockSpacing(newSpacing);
                                  },
                                  onFavoritesSpacingChanged:
                                      (newSpacing) async {
                                        await ref
                                            .read(settingsNotifierProvider)
                                            .updateFavoritesSpacing(newSpacing);
                                      },
                                  onSidebarSpacingChanged: (newSpacing) async {
                                    await ref
                                        .read(settingsNotifierProvider)
                                        .updateSidebarSpacing(newSpacing);
                                  },
                                  onSidebarHorizontalOffsetChanged:
                                      (newOffset) async {
                                        await ref
                                            .read(settingsNotifierProvider)
                                            .updateSidebarHorizontalOffset(
                                              newOffset,
                                            );
                                      },
                                  onDone: () {
                                    ref
                                            .read(
                                              layoutAdjustModeProvider.notifier,
                                            )
                                            .state =
                                        false;
                                  },
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            transitionBuilder: (child, animation) {
              return SlideTransition(
                position:
                    Tween<Offset>(
                      begin: const Offset(0, 1),
                      end: Offset.zero,
                    ).animate(
                      CurvedAnimation(parent: animation, curve: Curves.easeOut),
                    ),
                child: child,
              );
            },
            child: _showAppDrawer
                ? AppDrawer(
                    key: const ValueKey('drawer'),
                    onClose: _closeAppDrawer,
                    initialLetter: _drawerInitialLetter,
                    showAppsInitially: false,
                  )
                : const SizedBox.shrink(key: ValueKey('empty')),
          ),
          if (_showGesturePad)
            Positioned.fill(
              child: GesturePadOverlay(
                bindings:
                    pro?.gestureBindings ??
                    DollarOneRecognizer.defaultBindings(),
                accentColor: accent.secondary,
                onMatched: (m) => unawaited(_handleGestureMatch(m)),
                onClose: () => setState(() => _showGesturePad = false),
              ),
            ),
        ],
      ),
    );
  }
}

class _LayoutAdjustmentOverlay extends StatefulWidget {
  const _LayoutAdjustmentOverlay({
    required this.currentClockSpacing,
    required this.currentFavoritesSpacing,
    required this.currentSidebarSpacing,
    required this.currentSidebarHorizontalOffset,
    required this.onClockSpacingChanged,
    required this.onFavoritesSpacingChanged,
    required this.onSidebarSpacingChanged,
    required this.onSidebarHorizontalOffsetChanged,
    required this.onDone,
  });

  final double currentClockSpacing;
  final double currentFavoritesSpacing;
  final double currentSidebarSpacing;
  final double currentSidebarHorizontalOffset;
  final ValueChanged<double> onClockSpacingChanged;
  final ValueChanged<double> onFavoritesSpacingChanged;
  final ValueChanged<double> onSidebarSpacingChanged;
  final ValueChanged<double> onSidebarHorizontalOffsetChanged;
  final VoidCallback onDone;

  @override
  State<_LayoutAdjustmentOverlay> createState() =>
      _LayoutAdjustmentOverlayState();
}

class _LayoutAdjustmentOverlayState extends State<_LayoutAdjustmentOverlay> {
  late double _tempClockSpacing;
  late double _tempFavoritesSpacing;
  late double _tempSidebarSpacing;
  late double _tempSidebarHorizontalOffset;
  String _selectedSpacingType = 'time'; // 'time', 'favorites', 'sidebar'
  Timer? _adjustTimer;

  @override
  void initState() {
    super.initState();
    _tempClockSpacing = widget.currentClockSpacing;
    _tempFavoritesSpacing = widget.currentFavoritesSpacing;
    _tempSidebarSpacing = widget.currentSidebarSpacing;
    _tempSidebarHorizontalOffset = widget.currentSidebarHorizontalOffset;
  }

  void _startContinuousAdjust(double delta) {
    _adjustTimer?.cancel();
    _adjustTimer = Timer.periodic(const Duration(milliseconds: 80), (_) {
      _updateSelectedSpacing(delta);
    });
  }

  void _stopContinuousAdjust() {
    _adjustTimer?.cancel();
    _adjustTimer = null;
  }

  @override
  void dispose() {
    _adjustTimer?.cancel();
    super.dispose();
  }

  double get _currentSelectedSpacing {
    switch (_selectedSpacingType) {
      case 'time':
        return _tempClockSpacing;
      case 'favorites':
        return _tempFavoritesSpacing;
      case 'sidebar':
        return _tempSidebarSpacing;
      case 'sidebar-horizontal':
        return _tempSidebarHorizontalOffset;
      default:
        return _tempClockSpacing;
    }
  }

  void _updateSelectedSpacing(double delta) {
    setState(() {
      switch (_selectedSpacingType) {
        case 'time':
          _tempClockSpacing = (_tempClockSpacing + delta).clamp(0.0, 200.0);
          widget.onClockSpacingChanged(_tempClockSpacing);
          break;
        case 'favorites':
          _tempFavoritesSpacing = (_tempFavoritesSpacing + delta).clamp(
            0.0,
            100.0,
          );
          widget.onFavoritesSpacingChanged(_tempFavoritesSpacing);
          break;
        case 'sidebar':
          _tempSidebarSpacing = (_tempSidebarSpacing + delta).clamp(0.0, 100.0);
          widget.onSidebarSpacingChanged(_tempSidebarSpacing);
          break;
        case 'sidebar-horizontal':
          _tempSidebarHorizontalOffset = (_tempSidebarHorizontalOffset + delta)
              .clamp(0.0, 100.0);
          widget.onSidebarHorizontalOffsetChanged(_tempSidebarHorizontalOffset);
          break;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final statusBarHeight = MediaQuery.of(context).padding.top;
    // TimeHeader is approximately 120px tall (statusBarHeight + 8 + clock height + weather)
    // Let's calculate the position for the drag handle
    final timeHeaderHeight = statusBarHeight + 112;
    final handleTop = timeHeaderHeight + _tempClockSpacing;

    return Stack(
      children: [
        // Semi-transparent overlay
        Container(color: const Color(0x88000000)),

        // Selection chips at the top
        Positioned(
          left: 16,
          right: 16,
          top: statusBarHeight + 16,
          child: Column(
            children: [
              // Chip buttons
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _buildSpacingChip('time', 'Time'),
                  const SizedBox(width: 8),
                  _buildSpacingChip('favorites', 'Favorites'),
                  const SizedBox(width: 8),
                  _buildSpacingChip('sidebar', 'Sidebar'),
                ],
              ),
              const SizedBox(height: 12),
              // Current value display
              Text(
                '${_currentSelectedSpacing.toStringAsFixed(1)} px',
                style: TextStyle(
                  fontSize: 14,
                  color: AppColors.secondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),

        // Drag handle line and pill with arrow buttons
        Positioned(
          left: 0,
          right: 0,
          top: handleTop,
          child: Column(
            children: [
              // Up arrow button
              GestureDetector(
                onTap: () => _updateSelectedSpacing(-5.0),
                onLongPress: () {}, // Absorb to prevent settings opening
                onLongPressStart: (_) => _startContinuousAdjust(-2.0),
                onLongPressEnd: (_) => _stopContinuousAdjust(),
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.keyboard_arrow_up,
                    color: AppColors.secondary,
                    size: 40,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              // Drag handle with gesture detector
              GestureDetector(
                onVerticalDragUpdate: (details) =>
                    _updateSelectedSpacing(details.delta.dy),
                child: Column(
                  children: [
                    // Drag handle pill
                    Container(
                      width: 80,
                      height: 6,
                      decoration: BoxDecoration(
                        color: AppColors.secondary,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(height: 2),
                    // Full-width line
                    Container(
                      height: 2,
                      color: AppColors.secondary.withValues(alpha: 0.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              // Down arrow button
              GestureDetector(
                onTap: () => _updateSelectedSpacing(5.0),
                onLongPress: () {}, // Absorb to prevent settings opening
                onLongPressStart: (_) => _startContinuousAdjust(2.0),
                onLongPressEnd: (_) => _stopContinuousAdjust(),
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.keyboard_arrow_down,
                    color: AppColors.secondary,
                    size: 40,
                  ),
                ),
              ),

              // Show left/right arrows only when sidebar is selected
              if (_selectedSpacingType == 'sidebar') ...[
                const SizedBox(height: 24),
                // Horizontal adjustment label
                Text(
                  'Horizontal Position',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.white.withValues(alpha: 0.6),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                // Left and Right arrow buttons
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Left arrow button
                    GestureDetector(
                      onTap: () {
                        setState(
                          () => _selectedSpacingType = 'sidebar-horizontal',
                        );
                        _updateSelectedSpacing(-5.0);
                        setState(() => _selectedSpacingType = 'sidebar');
                      },
                      onLongPress: () {}, // Absorb to prevent settings opening
                      onLongPressStart: (_) {
                        setState(
                          () => _selectedSpacingType = 'sidebar-horizontal',
                        );
                        _startContinuousAdjust(-2.0);
                      },
                      onLongPressEnd: (_) {
                        _stopContinuousAdjust();
                        setState(() => _selectedSpacingType = 'sidebar');
                      },
                      child: Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.chevron_left,
                          color: AppColors.secondary,
                          size: 40,
                        ),
                      ),
                    ),
                    const SizedBox(width: 24),
                    // Current horizontal value display
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.secondary.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${_tempSidebarHorizontalOffset.toStringAsFixed(1)} px',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.secondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 24),
                    // Right arrow button
                    GestureDetector(
                      onTap: () {
                        setState(
                          () => _selectedSpacingType = 'sidebar-horizontal',
                        );
                        _updateSelectedSpacing(5.0);
                        setState(() => _selectedSpacingType = 'sidebar');
                      },
                      onLongPress: () {}, // Absorb to prevent settings opening
                      onLongPressStart: (_) {
                        setState(
                          () => _selectedSpacingType = 'sidebar-horizontal',
                        );
                        _startContinuousAdjust(2.0);
                      },
                      onLongPressEnd: (_) {
                        _stopContinuousAdjust();
                        setState(() => _selectedSpacingType = 'sidebar');
                      },
                      child: Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.chevron_right,
                          color: AppColors.secondary,
                          size: 40,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),

        // Done button at bottom
        Positioned(
          left: 16,
          right: 16,
          bottom: MediaQuery.of(context).padding.bottom + 24,
          child: ElevatedButton(
            onPressed: widget.onDone,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.secondary,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(vertical: 20),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'Done',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSpacingChip(String type, String label) {
    final isSelected = _selectedSpacingType == type;
    return GestureDetector(
      onTap: () => setState(() => _selectedSpacingType = type),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.secondary
              : Colors.white.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? AppColors.secondary
                : Colors.white.withValues(alpha: 0.3),
            width: 1.5,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: isSelected ? Colors.black : Colors.white,
          ),
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../services/app_service.dart';
import '../services/icon_resolver.dart';
import '../services/icon_theme_service.dart';
import '../state/app_list_provider.dart';
import '../state/pro_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/app_action_sheet.dart';

class AppListTile extends ConsumerWidget {
  const AppListTile({
    super.key,
    required this.app,
    required this.starred,
    this.showDivider = true,
  });

  final AppInfo app;
  final bool starred;
  final bool showDivider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final iconTheme = ref.watch(iconThemeProvider);

    Future<void> launch() async {
      final hapticsEnabled =
          ref.read(settingsProvider).valueOrNull?.hapticsEnabled ?? true;
      if (hapticsEnabled) {
        await HapticFeedback.selectionClick();
      }
      if (!context.mounted) return;
      await smartLaunchApp(context, ref, app);
    }

    Future<void> openMenu(LongPressStartDetails details) async {
      if (!context.mounted) return;
      await showAppActionSheet(context, ref, app, isStarred: starred);
    }

    // Build app icon widget with theme support
    Widget buildIcon() {
      switch (iconTheme) {
        case AppIconTheme.fun:
          // Fun theme: FontAwesome icons with colored backgrounds
          final iconData = funIconMap[app.packageName] ?? funFallbackIcon;
          final bgColor = getColorFromPackageName(app.packageName);

          return Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: bgColor,
            ),
            child: FaIcon(iconData, size: 24, color: Colors.white),
          );

        case AppIconTheme.cute:
          // Cute theme: Lucide icons with pastel backgrounds
          final iconData = cuteIconMap[app.packageName] ?? cuteFallbackIcon;
          final bgColor = getPastelColorFromPackageName(app.packageName);

          return Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: bgColor,
            ),
            child: Icon(
              iconData,
              size: 24,
              color: Colors.black.withValues(alpha: 0.7),
            ),
          );

        case AppIconTheme.dark:
        case AppIconTheme.defaultTheme:
          // Default and dark theme: Use original APK icons
          if (app.icon.isEmpty) {
            // Show first letter if icon is missing
            final firstLetter = app.name.isNotEmpty
                ? app.name[0].toUpperCase()
                : '?';
            return Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: AppColors.secondary,
              ),
              child: Center(
                child: Text(
                  firstLetter,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            );
          }

          final Widget iconImage = Image.memory(
            app.icon,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            cacheWidth: 92,
            cacheHeight: 92,
            errorBuilder: (context, error, stackTrace) {
              final firstLetter = app.name.isNotEmpty
                  ? app.name[0].toUpperCase()
                  : '?';
              return Container(
                color: AppColors.secondary,
                child: Center(
                  child: Text(
                    firstLetter,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              );
            },
          );

          // Skip ColorFiltered completely for defaultTheme to avoid a GPU saveLayer per icon.
          final Widget themedIcon = iconTheme == AppIconTheme.defaultTheme
              ? iconImage
              : ColorFiltered(
                  colorFilter: IconThemeService.getColorFilterForTheme(iconTheme),
                  child: iconImage,
                );

          return DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: AppColors.surfaceContainerHigh,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(width: 46, height: 46, child: themedIcon),
            ),
          );
      }
    }

    final onSurface = Theme.of(context).colorScheme.onSurface;
    return RepaintBoundary(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPressStart: (details) => unawaited(openMenu(details)),
        child: InkWell(
          onTap: () => unawaited(launch()),
          splashColor: onSurface.withValues(alpha: 0.08),
          highlightColor: onSurface.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            height: 64,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  SizedBox(width: 46, height: 46, child: buildIcon()),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      app.name,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w400,
                        color: onSurface,
                        letterSpacing: 0.1,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

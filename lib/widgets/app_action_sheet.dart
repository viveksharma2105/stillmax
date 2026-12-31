import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/app_service.dart';
import '../state/app_list_provider.dart';
import '../state/pro_providers.dart';
import '../theme/app_theme.dart';
import 'glass_card.dart';

/// Glass long-press sheet exposing native Android App Shortcuts alongside
/// Star, Hide in Black Box, Impulse Friction toggle, App Info & Uninstall.
Future<void> showAppActionSheet(
  BuildContext context,
  WidgetRef ref,
  AppInfo app, {
  required bool isStarred,
}) async {
  final service = ref.read(appServiceProvider);
  final shortcutsFuture = service.getAppShortcuts(app);

  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) => _AppActionSheetContent(
      app: app,
      isStarred: isStarred,
      shortcutsFuture: shortcutsFuture,
      parentRef: ref,
    ),
  );
}

class _AppActionSheetContent extends StatelessWidget {
  const _AppActionSheetContent({
    required this.app,
    required this.isStarred,
    required this.shortcutsFuture,
    required this.parentRef,
  });

  final AppInfo app;
  final bool isStarred;
  final Future<List<AppShortcutInfo>> shortcutsFuture;
  final WidgetRef parentRef;

  @override
  Widget build(BuildContext context) {
    final pro = parentRef.read(proConfigProvider).valueOrNull;
    final hasFriction = pro?.frictionPackages.contains(app.packageName) ?? false;
    final isDistraction =
        pro?.distractionPackages.contains(app.packageName) ?? false;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        MediaQuery.of(context).padding.bottom + 16,
      ),
      child: GlassCard(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        backgroundColor: AppColors.surfaceContainer.withValues(alpha: 0.92),
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          app.name,
                          style: AppTypography.titleLarge.copyWith(
                            color: Colors.white,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          app.packageName,
                          style: AppTypography.bodySmall.copyWith(
                            color: Colors.white.withValues(alpha: 0.45),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            FutureBuilder<List<AppShortcutInfo>>(
              future: shortcutsFuture,
              builder: (context, snapshot) {
                final shortcuts = snapshot.data ?? const <AppShortcutInfo>[];
                if (shortcuts.isEmpty) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final sc in shortcuts)
                        ActionChip(
                          avatar: const Icon(
                            Icons.shortcut_rounded,
                            size: 16,
                            color: AppColors.secondary,
                          ),
                          label: Text(sc.label),
                          backgroundColor: Colors.white.withValues(alpha: 0.08),
                          labelStyle: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                          ),
                          side: BorderSide(
                            color: AppColors.secondary.withValues(alpha: 0.28),
                          ),
                          onPressed: () {
                            Navigator.of(context).pop();
                            unawaited(
                              parentRef
                                  .read(appServiceProvider)
                                  .launchAppShortcut(sc),
                            );
                          },
                        ),
                    ],
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.open_in_new_rounded, color: Colors.white),
              title: const Text('Open'),
              onTap: () {
                Navigator.of(context).pop();
                unawaited(smartLaunchApp(context, parentRef, app));
              },
            ),
            ListTile(
              leading: Icon(
                isStarred ? Icons.star_rounded : Icons.star_outline_rounded,
                color: AppColors.secondary,
              ),
              title: Text(isStarred ? 'Remove from Favourites' : 'Pin to Favourites'),
              onTap: () async {
                Navigator.of(context).pop();
                await parentRef
                    .read(starredAppsProvider.notifier)
                    .toggleStarred(app);
              },
            ),
            ListTile(
              leading: Icon(
                hasFriction
                    ? Icons.self_improvement_rounded
                    : Icons.timer_outlined,
                color: AppColors.tertiary,
              ),
              title: Text(
                hasFriction
                    ? 'Disable Mindful Pause'
                    : 'Add Mindful Pause (Anti-Doomscroll)',
              ),
              onTap: () async {
                Navigator.of(context).pop();
                await parentRef
                    .read(proConfigProvider.notifier)
                    .toggleFrictionPackage(app.packageName);
              },
            ),
            ListTile(
              leading: Icon(
                isDistraction
                    ? Icons.visibility_rounded
                    : Icons.visibility_off_outlined,
                color: AppColors.primary,
              ),
              title: Text(
                isDistraction
                    ? 'Unmark as Focus Distraction'
                    : 'Hide during Focus / Night Mode',
              ),
              onTap: () async {
                Navigator.of(context).pop();
                await parentRef
                    .read(proConfigProvider.notifier)
                    .toggleDistractionPackage(app.packageName);
              },
            ),
            ListTile(
              leading: const Icon(Icons.lock_outline_rounded, color: Colors.white70),
              title: const Text('Hide in Black Box'),
              onTap: () async {
                Navigator.of(context).pop();
                await parentRef.read(hiddenAppsProvider.notifier).hideApp(app);
              },
            ),
            ListTile(
              leading: const Icon(Icons.info_outline_rounded, color: Colors.white70),
              title: const Text('App info'),
              onTap: () {
                Navigator.of(context).pop();
                unawaited(parentRef.read(appServiceProvider).openAppInfo(app));
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded, color: AppColors.error),
              title: const Text(
                'Uninstall',
                style: TextStyle(color: AppColors.error),
              ),
              onTap: () {
                Navigator.of(context).pop();
                unawaited(parentRef.read(appServiceProvider).uninstallApp(app));
              },
            ),
          ],
        ),
      ),
    );
  }
}

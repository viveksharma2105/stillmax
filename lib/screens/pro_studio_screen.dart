import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../services/app_service.dart';
import '../services/gesture_recognizer.dart';
import '../services/habit_engine.dart';
import '../state/app_list_provider.dart';
import '../state/pro_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_card.dart';
import 'black_box_password_screen.dart';
import 'stillmax_settings_screen.dart';

/// Flagship control center for Stillmax Pro features:
/// Liquid Glass & Adaptive Palette, Action Ghost, Focus Modes & Impulse
/// Friction, Spatial Gesture Studio (with conflict checker), Dual-Persona
/// Black Box Security & Audit Log, and JSON Backup/Restore.
class ProStudioScreen extends ConsumerStatefulWidget {
  const ProStudioScreen({super.key});

  @override
  ConsumerState<ProStudioScreen> createState() => _ProStudioScreenState();
}

class _ProStudioScreenState extends ConsumerState<ProStudioScreen> {
  bool _notifEnabled = false;
  bool _usageEnabled = false;
  bool _bioAvailable = false;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshPermissions());
  }

  Future<void> _refreshPermissions() async {
    final s = ref.read(appServiceProvider);
    final n = await s.isNotificationListenerEnabled();
    final u = await s.hasUsageStatsAccess();
    final b = await s.canUseBiometrics();
    if (!mounted) return;
    setState(() {
      _notifEnabled = n;
      _usageEnabled = u;
      _bioAvailable = b;
    });
  }

  Future<void> _exportBackup() async {
    final pro = ref.read(proConfigProvider).valueOrNull;
    if (pro == null) return;
    final jsonText = const JsonEncoder.withIndent('  ').convert(pro.toBackupJson());
    await Clipboard.setData(ClipboardData(text: jsonText));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Backup JSON copied to clipboard')),
    );
  }

  Future<void> _importBackup() async {
    final controller = TextEditingController();
    final raw = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceContainerHigh,
        title: const Text('Import Backup JSON'),
        content: TextField(
          controller: controller,
          maxLines: 6,
          style: const TextStyle(fontSize: 12, color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'Paste Stillmax Pro backup JSON…',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: const Text('Validate & Restore'),
          ),
        ],
      ),
    );
    if (raw == null || raw.trim().isEmpty || !mounted) return;
    try {
      await ref.read(proConfigProvider.notifier).importBackupJson(raw);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Backup restored successfully')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Invalid backup: $e')),
      );
    }
  }

  Future<void> _openNewGestureRecorder() async {
    final apps = ref.read(displayAppsProvider);
    final existing = ref.read(proConfigProvider).valueOrNull?.gestureBindings ??
        const <GestureBinding>[];
    final created = await showModalBottomSheet<GestureBinding>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _RecordGestureSheet(apps: apps, existing: existing),
    );
    if (created == null || !mounted) return;
    await ref.read(proConfigProvider.notifier).saveGestureBinding(created);
  }

  Future<void> _openDecoyAppPicker() async {
    final apps = ref.read(appListProvider).valueOrNull ?? const <AppInfo>[];
    final pro = ref.read(proConfigProvider).valueOrNull;
    final selected = {...(pro?.decoyPackages ?? const <String>{})};
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => DraggableScrollableSheet(
          initialChildSize: 0.72,
          minChildSize: 0.45,
          maxChildSize: 0.9,
          builder: (_, sc) => GlassCard(
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppRadius.xl),
            ),
            backgroundColor: AppColors.surfaceContainer.withValues(alpha: 0.95),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Decoy Vault Apps',
                  style: AppTypography.headlineSmall.copyWith(color: Colors.white),
                ),
                const SizedBox(height: 4),
                Text(
                  'Shown only when the Decoy PIN is entered.',
                  style: AppTypography.bodySmall.copyWith(
                    color: Colors.white.withValues(alpha: 0.6),
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView.builder(
                    controller: sc,
                    itemCount: apps.length,
                    itemBuilder: (_, i) {
                      final app = apps[i];
                      final checked = selected.contains(app.packageName);
                      return CheckboxListTile(
                        value: checked,
                        title: Text(app.name),
                        subtitle: Text(
                          app.packageName,
                          style: const TextStyle(fontSize: 11),
                        ),
                        onChanged: (_) async {
                          await ref
                              .read(proConfigProvider.notifier)
                              .toggleDecoyPackage(app.packageName);
                          setModalState(() {
                            if (checked) {
                              selected.remove(app.packageName);
                            } else {
                              selected.add(app.packageName);
                            }
                          });
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pro = ref.watch(proConfigProvider).valueOrNull;
    final accent = ref.watch(accentPaletteProvider);
    final capsules = ref.watch(sessionCapsulesProvider);
    final apps = ref.watch(appListProvider).valueOrNull ?? const <AppInfo>[];
    final appByPkg = {for (final a in apps) a.packageName: a.name};

    if (pro == null) {
      return const Scaffold(
        backgroundColor: AppColors.background,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final notifier = ref.read(proConfigProvider.notifier);
    final themeMode = parseStillmaxThemeMode(pro.themeMode);
    final isAmoled = themeMode == StillmaxThemeMode.amoled;
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Stack(
        children: [
          LiquidAuroraBackground(
            primary: accent.primary,
            secondary: accent.secondary,
            opacity: isAmoled ? 0.0 : (pro.ambientAuroraEnabled ? 0.65 : 0.0),
          ),
          SafeArea(
            child: CustomScrollView(
              slivers: [
                SliverAppBar(
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  pinned: true,
                  title: Text(
                    'Pro Studio',
                    style: AppTypography.headlineSmall.copyWith(
                      color: cs.onSurface,
                    ),
                  ),
                  actions: [
                    IconButton(
                      tooltip: 'Classic Settings',
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const StillmaxSettingsScreen(),
                        ),
                      ),
                      icon: const Icon(Icons.tune_rounded),
                    ),
                  ],
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  sliver: SliverList.list(
                    children: [
                      _SectionCard(
                        title: 'Liquid Glass & Adaptive Engine',
                        icon: Icons.auto_awesome_rounded,
                        accent: accent.primary,
                        reducedBlur: pro.reducedBlurMode,
                        children: [
                          SwitchListTile(
                            title: const Text('Wallpaper-Adaptive Accent'),
                            subtitle: const Text(
                              'Extracts dominant hues & clock legibility scrim',
                            ),
                            value: pro.adaptiveAccentEnabled,
                            onChanged: (v) =>
                                notifier.updateVisualSettings(
                                  adaptiveAccentEnabled: v,
                                ),
                          ),
                          SwitchListTile(
                            title: const Text('Liquid Glass Rim Lighting'),
                            subtitle: const Text(
                              'Multi-layer frost with specular edge highlights',
                            ),
                            value: pro.liquidGlassEnabled,
                            onChanged: (v) =>
                                notifier.updateVisualSettings(
                                  liquidGlassEnabled: v,
                                ),
                          ),
                          SwitchListTile(
                            title: const Text('Ambient Aurora Backdrop'),
                            subtitle: const Text(
                              'OLED breathing light field (pauses in background)',
                            ),
                            value: pro.ambientAuroraEnabled,
                            onChanged: (v) =>
                                notifier.updateVisualSettings(
                                  ambientAuroraEnabled: v,
                                ),
                          ),
                          SwitchListTile(
                            title: const Text('Reduced Blur (Battery Saver)'),
                            subtitle: const Text(
                              'Drops heavy backdrop blurs for ultra-low GPU cost',
                            ),
                            value: pro.reducedBlurMode,
                            onChanged: (v) =>
                                notifier.updateVisualSettings(
                                  reducedBlurMode: v,
                                ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _SectionCard(
                        title: 'Action Ghost Strip',
                        icon: Icons.bolt_rounded,
                        accent: accent.secondary,
                        reducedBlur: pro.reducedBlurMode,
                        children: [
                          SwitchListTile(
                            title: const Text('Enable Action Ghosts'),
                            subtitle: const Text(
                              'OTP auto-copy (60s auto-clear) & inline quick replies',
                            ),
                            value: pro.actionGhostEnabled,
                            onChanged: (v) =>
                                notifier.updateVisualSettings(
                                  actionGhostEnabled: v,
                                ),
                          ),
                          ListTile(
                            leading: Icon(
                              _notifEnabled
                                  ? Icons.check_circle_rounded
                                  : Icons.notifications_off_outlined,
                              color: _notifEnabled
                                  ? Colors.greenAccent
                                  : AppColors.tertiary,
                            ),
                            title: Text(
                              _notifEnabled
                                  ? 'Notification Access Active'
                                  : 'Enable Notification Access',
                            ),
                            subtitle: const Text(
                              'Processed strictly in RAM — never logged or uploaded',
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () async {
                              await ref
                                  .read(appServiceProvider)
                                  .openNotificationListenerSettings();
                              await _refreshPermissions();
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _SectionCard(
                        title: 'Focus Modes & Session Capsules',
                        icon: Icons.spa_rounded,
                        accent: accent.primary,
                        reducedBlur: pro.reducedBlurMode,
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            child: SegmentedButton<FocusMode>(
                              segments: [
                                for (final m in FocusMode.values)
                                  ButtonSegment(
                                    value: m,
                                    label: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        m.label,
                                        maxLines: 1,
                                        softWrap: false,
                                      ),
                                    ),
                                  ),
                              ],
                              selected: {pro.focusMode},
                              onSelectionChanged: (s) =>
                                  notifier.setFocusMode(s.first),
                            ),
                          ),
                          ListTile(
                            leading: Icon(
                              _usageEnabled
                                  ? Icons.insights_rounded
                                  : Icons.analytics_outlined,
                              color: _usageEnabled
                                  ? accent.secondary
                                  : AppColors.outline,
                            ),
                            title: Text(
                              _usageEnabled
                                  ? 'Usage Stats Connected'
                                  : 'Connect Usage Access (Optional)',
                            ),
                            subtitle: const Text(
                              'Powers Session Capsules & burst impulse detection',
                            ),
                            trailing: TextButton(
                              onPressed: () async {
                                if (_usageEnabled) {
                                  await notifier.refreshUsageStats();
                                } else {
                                  await ref
                                      .read(appServiceProvider)
                                      .openUsageStatsSettings();
                                }
                                await _refreshPermissions();
                              },
                              child: Text(_usageEnabled ? 'Sync' : 'Grant'),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Impulse Pause Threshold: ${pro.frictionThreshold} opens / 30 min',
                                  style: AppTypography.bodySmall.copyWith(
                                    color: Colors.white70,
                                  ),
                                ),
                                Slider(
                                  min: 2,
                                  max: 8,
                                  divisions: 6,
                                  value: pro.frictionThreshold.toDouble(),
                                  onChanged: (v) =>
                                      notifier.setFrictionThreshold(v.round()),
                                ),
                              ],
                            ),
                          ),
                          if (capsules.isNotEmpty) ...[
                            const Padding(
                              padding: EdgeInsets.fromLTRB(16, 4, 16, 4),
                              child: Text(
                                'Learned Session Capsules',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.white54,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            for (final cap in capsules)
                              ListTile(
                                dense: true,
                                leading: Icon(
                                  Icons.layers_rounded,
                                  color: accent.secondary,
                                  size: 18,
                                ),
                                title: Text(cap.title),
                                subtitle: Text(
                                  cap.packageNames
                                      .map((p) => appByPkg[p] ?? p.split('.').last)
                                      .join('  ·  '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: Text(
                                  '${cap.occurrences}×',
                                  style: TextStyle(
                                    color: accent.secondary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 16),
                      _SectionCard(
                        title: 'Spatial Gesture Studio (\$1 Recognizer)',
                        icon: Icons.gesture_rounded,
                        accent: accent.secondary,
                        reducedBlur: pro.reducedBlurMode,
                        children: [
                          SwitchListTile(
                            title: const Text('Show Gesture Orb on Home'),
                            subtitle: const Text(
                              'Quick thumb trigger for eyes-free stroke launch',
                            ),
                            value: pro.gestureOrbEnabled,
                            onChanged: (v) =>
                                notifier.updateVisualSettings(
                                  gestureOrbEnabled: v,
                                ),
                          ),
                          for (final binding in pro.gestureBindings)
                            ListTile(
                              leading: SizedBox(
                                width: 40,
                                height: 40,
                                child: CustomPaint(
                                  painter: _MiniStrokePainter(
                                    points: binding.points,
                                    color: accent.secondary,
                                  ),
                                ),
                              ),
                              title: Text(binding.name),
                              subtitle: Text(binding.label),
                              trailing: IconButton(
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                ),
                                onPressed: () =>
                                    notifier.deleteGestureBinding(binding.id),
                              ),
                            ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                            child: Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: _openNewGestureRecorder,
                                    icon: const Icon(Icons.add_rounded),
                                    label: const Text('Record Gesture'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                TextButton(
                                  onPressed: notifier.resetGesturesToDefaults,
                                  child: const Text('Reset'),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _SectionCard(
                        title: 'Dual-Persona Black Box Security',
                        icon: Icons.shield_outlined,
                        accent: AppColors.tertiary,
                        reducedBlur: pro.reducedBlurMode,
                        children: [
                          SwitchListTile(
                            title: const Text('Biometric Unlock'),
                            subtitle: Text(
                              _bioAvailable
                                  ? 'Use fingerprint / face for primary vault'
                                  : 'No biometrics enrolled on this device',
                            ),
                            value: pro.biometricUnlockEnabled && _bioAvailable,
                            onChanged: _bioAvailable
                                ? (v) => notifier.updateVisualSettings(
                                      biometricUnlockEnabled: v,
                                    )
                                : null,
                          ),
                          ListTile(
                            leading: const Icon(Icons.key_rounded),
                            title: Text(
                              pro.decoyPinSlot == null
                                  ? 'Set Decoy Persona PIN'
                                  : 'Change Decoy Persona PIN',
                            ),
                            subtitle: const Text(
                              'Constant-time PBKDF2 dual-slot verification',
                            ),
                            trailing: pro.decoyPinSlot != null
                                ? TextButton(
                                    onPressed: notifier.clearDecoyPin,
                                    child: const Text('Clear'),
                                  )
                                : const Icon(Icons.chevron_right_rounded),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const BlackBoxPasswordScreen(
                                  mode: BlackBoxMode.setupDecoy,
                                ),
                              ),
                            ),
                          ),
                          ListTile(
                            leading: const Icon(Icons.apps_outage_rounded),
                            title: const Text('Decoy Vault Apps'),
                            subtitle: Text(
                              '${pro.decoyPackages.length} decoy app(s) configured',
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: _openDecoyAppPicker,
                          ),
                          ListTile(
                            leading: const Icon(Icons.history_rounded),
                            title: const Text('Failed-Attempt Audit Log'),
                            subtitle: Text(
                              pro.auditLog.isEmpty
                                  ? 'No failed unlock attempts recorded'
                                  : '${pro.auditLog.length} event(s) · latest ${DateFormat('MMM d, HH:mm').format(DateTime.fromMillisecondsSinceEpoch(pro.auditLog.first.timestampMs))}',
                            ),
                            trailing: pro.auditLog.isNotEmpty
                                ? TextButton(
                                    onPressed: notifier.clearAuditLog,
                                    child: const Text('Clear'),
                                  )
                                : null,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _SectionCard(
                        title: 'Portable Config Backup',
                        icon: Icons.backup_outlined,
                        accent: accent.primary,
                        reducedBlur: pro.reducedBlurMode,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                            child: Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: _exportBackup,
                                    icon: const Icon(Icons.copy_rounded),
                                    label: const Text('Export JSON'),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: _importBackup,
                                    icon: const Icon(Icons.download_rounded),
                                    label: const Text('Import JSON'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.accent,
    required this.reducedBlur,
    required this.children,
  });

  final String title;
  final IconData icon;
  final Color accent;
  final bool reducedBlur;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      accentTint: accent,
      reducedBlur: reducedBlur,
      blurIntensity: 18,
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                Icon(icon, color: accent, size: 20),
                const SizedBox(width: 10),
                Text(
                  title,
                  style: AppTypography.titleMedium.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}

class _MiniStrokePainter extends CustomPainter {
  _MiniStrokePainter({required this.points, required this.color});

  final List<GesturePoint> points;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    var minX = double.infinity, maxX = -double.infinity;
    var minY = double.infinity, maxY = -double.infinity;
    for (final p in points) {
      if (p.x < minX) minX = p.x;
      if (p.x > maxX) maxX = p.x;
      if (p.y < minY) minY = p.y;
      if (p.y > maxY) maxY = p.y;
    }
    final spanX = (maxX - minX).abs().clamp(1.0, double.infinity);
    final spanY = (maxY - minY).abs().clamp(1.0, double.infinity);
    final scale = (size.width - 10) / (spanX > spanY ? spanX : spanY);
    final ox = (size.width - spanX * scale) / 2;
    final oy = (size.height - spanY * scale) / 2;

    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final px = ox + (points[i].x - minX) * scale;
      final py = oy + (points[i].y - minY) * scale;
      if (i == 0) {
        path.moveTo(px, py);
      } else {
        path.lineTo(px, py);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _MiniStrokePainter oldDelegate) =>
      oldDelegate.points != points || oldDelegate.color != color;
}

class _RecordGestureSheet extends StatefulWidget {
  const _RecordGestureSheet({required this.apps, required this.existing});

  final List<AppInfo> apps;
  final List<GestureBinding> existing;

  @override
  State<_RecordGestureSheet> createState() => _RecordGestureSheetState();
}

class _RecordGestureSheetState extends State<_RecordGestureSheet> {
  final _nameController = TextEditingController();
  List<Offset> _points = <Offset>[];
  List<GestureConflict> _conflicts = const [];
  AppInfo? _selectedApp;

  @override
  void initState() {
    super.initState();
    if (widget.apps.isNotEmpty) {
      _selectedApp = widget.apps.first;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _checkStroke() {
    final pts = [for (final p in _points) GesturePoint(p.dx, p.dy)];
    final conflicts = DollarOneRecognizer.findConflicts(pts, widget.existing);
    setState(() => _conflicts = conflicts);
  }

  @override
  Widget build(BuildContext context) {
    final canSave = _points.length >= 6 && _selectedApp != null;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: GlassCard(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.xl),
        ),
        backgroundColor: AppColors.surfaceContainer.withValues(alpha: 0.96),
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Record Spatial Gesture',
              style: AppTypography.headlineSmall.copyWith(color: Colors.white),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(hintText: 'Stroke name (e.g. M)'),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<AppInfo>(
              initialValue: _selectedApp,
              dropdownColor: AppColors.surfaceContainerHigh,
              decoration: const InputDecoration(labelText: 'Launch app'),
              items: [
                for (final app in widget.apps)
                  DropdownMenuItem(
                    value: app,
                    child: Text(app.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => setState(() => _selectedApp = v),
            ),
            const SizedBox(height: 12),
            Container(
              height: 190,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(
                  color: _conflicts.isNotEmpty
                      ? AppColors.error
                      : AppColors.secondary.withValues(alpha: 0.35),
                ),
              ),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanStart: (d) => setState(() {
                  _points = [d.localPosition];
                  _conflicts = const [];
                }),
                onPanUpdate: (d) =>
                    setState(() => _points = [..._points, d.localPosition]),
                onPanEnd: (_) => _checkStroke(),
                child: CustomPaint(
                  painter: _MiniStrokePainter(
                    points: [for (final p in _points) GesturePoint(p.dx, p.dy)],
                    color: _conflicts.isNotEmpty
                        ? AppColors.error
                        : AppColors.secondary,
                  ),
                  child: _points.isEmpty
                      ? const Center(
                          child: Text(
                            'Draw one continuous stroke here',
                            style: TextStyle(color: Colors.white54),
                          ),
                        )
                      : null,
                ),
              ),
            ),
            if (_conflicts.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Conflict warning: ${( _conflicts.first.similarity * 100).round()}% similar to "${_conflicts.first.existing.name}"',
                style: const TextStyle(color: AppColors.error, fontSize: 12),
              ),
            ],
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: canSave
                  ? () {
                      final app = _selectedApp!;
                      final raw = [
                        for (final p in _points) GesturePoint(p.dx, p.dy),
                      ];
                      final binding = GestureBinding(
                        id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
                        name: _nameController.text.trim().isEmpty
                            ? app.name[0].toUpperCase()
                            : _nameController.text.trim(),
                        targetKind: GestureTargetKind.app,
                        targetId: appIdentityKey(app),
                        label: app.name,
                        points: DollarOneRecognizer.normalize(raw),
                      );
                      Navigator.of(context).pop(binding);
                    }
                  : null,
              child: const Text('Save Gesture'),
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/app_service.dart';
import '../state/app_list_provider.dart';
import '../state/pro_providers.dart';
import '../theme/app_theme.dart';
import 'glass_card.dart';

/// Zero-UI live Action Ghost strip rendered directly under the clock header.
/// Surfaces ephemeral OTP copy chips (auto-clearing sensitive clipboard) and
/// headless RemoteInput reply / PendingIntent action chips without opening
/// the distracting host app.
class ActionGhostBar extends ConsumerWidget {
  const ActionGhostBar({super.key});

  Future<void> _onChipTap(
    BuildContext context,
    WidgetRef ref,
    ActionGhost ghost,
  ) async {
    unawaited(HapticFeedback.selectionClick());
    final service = ref.read(appServiceProvider);

    if (ghost.isOtp) {
      final copied = await service.copySensitiveText(
        ghost.otpCode,
        label: '${ghost.appLabel} OTP',
        autoClearSeconds: 60,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          backgroundColor: AppColors.surfaceContainerHigh,
          content: Text(
            copied
                ? 'Copied ${ghost.otpCode} (clears in 60s)'
                : 'Could not copy code',
            style: const TextStyle(color: Colors.white),
          ),
        ),
      );
      return;
    }

    if (ghost.supportsReply) {
      final reply = await _showQuickReplySheet(context, ghost);
      if (reply == null || reply.trim().isEmpty) return;
      final ok = await service.triggerActionGhost(
        ghost.id,
        replyText: reply.trim(),
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          backgroundColor: AppColors.surfaceContainerHigh,
          content: Text(
            ok ? 'Reply sent to ${ghost.title}' : 'Reply action expired',
            style: const TextStyle(color: Colors.white),
          ),
        ),
      );
      return;
    }

    final ok = await service.triggerActionGhost(ghost.id);
    if (!context.mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          duration: Duration(seconds: 2),
          backgroundColor: AppColors.surfaceContainerHigh,
          content: Text(
            'Action already expired',
            style: TextStyle(color: Colors.white),
          ),
        ),
      );
    }
  }

  Future<String?> _showQuickReplySheet(
    BuildContext context,
    ActionGhost ghost,
  ) {
    final controller = TextEditingController();
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: GlassCard(
          padding: const EdgeInsets.all(16),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          backgroundColor: AppColors.surfaceContainer.withValues(alpha: 0.92),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                ghost.title,
                style: AppTypography.titleMedium.copyWith(color: Colors.white),
              ),
              if (ghost.subtitle.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  ghost.subtitle,
                  style: AppTypography.bodySmall.copyWith(
                    color: Colors.white.withValues(alpha: 0.65),
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: controller,
                      autofocus: true,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (v) => Navigator.of(ctx).pop(v),
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'Quick reply via ${ghost.appLabel}…',
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: () => Navigator.of(ctx).pop(controller.text),
                    icon: const Icon(Icons.send_rounded, size: 18),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ghosts = ref.watch(actionGhostsProvider).valueOrNull ?? const [];
    if (ghosts.isEmpty) {
      return const SizedBox.shrink();
    }

    final accent = ref.watch(accentPaletteProvider);
    final reducedBlur =
        ref.watch(proConfigProvider).valueOrNull?.reducedBlurMode ?? false;
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: SizedBox(
        height: 44,
        child: ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          scrollDirection: Axis.horizontal,
          itemCount: ghosts.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final ghost = ghosts[index];
            final tint = ghost.isOtp
                ? AppColors.tertiary
                : (ghost.supportsReply ? accent.secondary : accent.primary);
            final secondsLeft = ghost.isOtp
                ? ((ghost.expiresAtMs - nowMs) / 1000).ceil().clamp(0, 60)
                : 0;

            return ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 280),
              child: GlassCard(
                borderRadius: BorderRadius.circular(AppRadius.full),
                blurIntensity: 14,
                reducedBlur: reducedBlur,
                accentTint: tint,
                backgroundColor: Colors.black.withValues(alpha: 0.48),
                borderColor: tint.withValues(alpha: 0.42),
                onTap: () => unawaited(_onChipTap(context, ref, ghost)),
                padding: const EdgeInsets.only(left: 12, right: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      ghost.isOtp
                          ? Icons.password_rounded
                          : (ghost.supportsReply
                                ? Icons.reply_rounded
                                : Icons.bolt_rounded),
                      size: 16,
                      color: tint,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ghost.isOtp ? 'Copy ${ghost.otpCode}' : ghost.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              letterSpacing: ghost.isOtp ? 0.6 : 0.0,
                            ),
                          ),
                          Text(
                            ghost.isOtp
                                ? '${ghost.appLabel} · ${secondsLeft}s'
                                : (ghost.supportsReply
                                      ? 'Tap to reply'
                                      : ghost.appLabel),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 9.5,
                              color: Colors.white.withValues(alpha: 0.6),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    GestureDetector(
                      onTap: () => unawaited(
                        ref
                            .read(appServiceProvider)
                            .dismissActionGhost(ghost.id),
                      ),
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          Icons.close_rounded,
                          size: 14,
                          color: Colors.white.withValues(alpha: 0.45),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

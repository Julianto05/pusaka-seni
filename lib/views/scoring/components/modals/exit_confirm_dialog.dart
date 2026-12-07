import 'package:flutter/material.dart';
import '../../../../theme/app_theme.dart';

/// Displays a simple exit confirmation dialog without icons or extra text.
/// Returns `true` if the user confirms leaving the current arena view.
Future<bool> showExitArenaConfirmDialog({
  required BuildContext context,
  required String arenaCode,
  required String viewLabel,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) {
      return AlertDialog(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: AppColors.border),
        ),
        contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        content: Text(
          'Apakah Anda yakin ingin keluar dari $arenaCode - $viewLabel?',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.textSecondary,
            ),
            child: const Text(
              'Batal',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Keluar',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      );
    },
  );
  return confirmed == true;
}

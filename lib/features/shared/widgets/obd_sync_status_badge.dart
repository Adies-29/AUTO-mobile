import 'package:auto/core/obd/telemetry_sync_service.dart';
import 'package:auto/core/providers/obd_connection_provider.dart';
import 'package:auto/core/theme/colors.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Displays the real-time backend synchronization badge (Synced Live, Buffered, Backend Offline).
class ObdSyncStatusBadge extends StatelessWidget {
  const ObdSyncStatusBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ObdConnectionProvider>();

    if (!provider.isConnected && provider.bufferedCount == 0) {
      return const _BadgeChip(
        label: 'OBD Disconnected',
        color: AppColors.statusGrey,
        icon: Icons.cloud_off_outlined,
      );
    }

    switch (provider.syncStatus) {
      case BackendSyncStatus.syncedLive:
        return const _BadgeChip(
          label: 'Synced Live',
          color: AppColors.success,
          icon: Icons.cloud_done_outlined,
        );
      case BackendSyncStatus.offlineBuffered:
        return _BadgeChip(
          label: 'Buffered: ${provider.bufferedCount} logs',
          color: const Color(0xFFF59E0B),
          icon: Icons.cloud_upload_outlined,
        );
      case BackendSyncStatus.backendOffline:
        return const _BadgeChip(
          label: 'Backend Offline',
          color: AppColors.anomali,
          icon: Icons.cloud_off,
        );
      case BackendSyncStatus.idle:
        return const _BadgeChip(
          label: 'Connecting Sync...',
          color: AppColors.blue,
          icon: Icons.sync,
        );
    }
  }
}

class _BadgeChip extends StatelessWidget {
  const _BadgeChip({
    required this.label,
    required this.color,
    required this.icon,
  });

  final String label;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Manrope',
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

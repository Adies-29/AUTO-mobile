import 'package:auto/core/obd/telemetry_sync_service.dart';
import 'package:auto/core/providers/obd_connection_provider.dart';
import 'package:auto/core/theme/colors.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Displays the current backend synchronization state as plain text.
class ObdSyncStatusBadge extends StatelessWidget {
  const ObdSyncStatusBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ObdConnectionProvider>();

    if (!provider.isConnected && provider.bufferedCount == 0) {
      return const _StatusText(
        label: 'OBD Disconnected',
        dotColor: AppColors.statusGrey,
      );
    }

    final label = provider.syncStatus == BackendSyncStatus.syncedLive
        ? 'Connected Live'
        : 'Connected Buffered';
    return _StatusText(label: label, dotColor: AppColors.success);
  }
}

class _StatusText extends StatelessWidget {
  const _StatusText({required this.label, required this.dotColor});

  final String label;
  final Color dotColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            color: dotColor,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            fontFamily: 'Manrope',
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: AppColors.black,
          ),
        ),
      ],
    );
  }
}

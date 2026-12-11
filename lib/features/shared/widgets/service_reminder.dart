import 'dart:async';

import 'package:auto/core/models/maintenance_model.dart';
import 'package:auto/core/providers/auth_provider.dart';
import 'package:auto/core/providers/reminder_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/core/theme/colors.dart';
import 'package:auto/features/settings/widgets/reminder_settings_sheet.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

// ─────────────────────────────────────────────────────────────────────────────
// 1. WIDGET LONCENG BERANIMASI + BADGE TIKET AKTIF
// ─────────────────────────────────────────────────────────────────────────────
class ServiceReminderBell extends StatefulWidget {
  const ServiceReminderBell({super.key});

  @override
  State<ServiceReminderBell> createState() => _ServiceReminderBellState();
}

class _ServiceReminderBellState extends State<ServiceReminderBell>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _rotation;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1000),
      vsync: this,
    );

    _rotation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 0.15), weight: 1),
      TweenSequenceItem(tween: Tween(begin: 0.15, end: -0.15), weight: 2),
      TweenSequenceItem(tween: Tween(begin: -0.15, end: 0.15), weight: 2),
      TweenSequenceItem(tween: Tween(begin: 0.15, end: -0.15), weight: 2),
      TweenSequenceItem(tween: Tween(begin: -0.15, end: 0.0), weight: 1),
    ]).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));

    _timer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted) return;
      final reminder = context.read<ReminderProvider>();
      if (reminder.hasUrgentMaintenance || reminder.activeCount > 0) {
        _controller.forward(from: 0);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _showModal(BuildContext context) {
    final activeVehicle = context.read<VehiclesProvider>().activeVehicle;
    final auth = context.read<AuthProvider>();
    if (activeVehicle != null && auth.isLoggedIn && !auth.isOfflineSession) {
      unawaited(
        context.read<ReminderProvider>().fetchMaintenanceForVehicle(
          activeVehicle.id,
        ),
      );
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const ServiceReminderSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reminder = context.watch<ReminderProvider>();
    final activeCount = reminder.activeCount;
    final badgeColor = reminder.hasUrgentMaintenance
        ? AppColors.anomali
        : AppColors.blue;

    return GestureDetector(
      onTap: () => _showModal(context),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            child: RotationTransition(
              turns: _rotation,
              child: const Icon(
                Icons.notifications_active_rounded,
                color: AppColors.black,
                size: 22,
              ),
            ),
          ),
          if (activeCount > 0)
            Positioned(
              right: 2,
              top: 2,
              child: Container(
                constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.white,
                  shape: activeCount > 9 ? BoxShape.rectangle : BoxShape.circle,
                  borderRadius: activeCount > 9
                      ? BorderRadius.circular(8)
                      : null,
                  border: Border.all(color: badgeColor.withValues(alpha: 0.25)),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x14000000),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  activeCount > 9 ? '9+' : '$activeCount',
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: badgeColor,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 2. WIDGET ISI MODAL PENGINGAT SERVIS (TERINTEGRASI API MAINTENANCE)
// ─────────────────────────────────────────────────────────────────────────────
class ServiceReminderSheet extends StatelessWidget {
  const ServiceReminderSheet({super.key});

  void _openSettingsSheet(BuildContext context) {
    Navigator.pop(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const ReminderSettingsSheet(),
    );
  }

  Future<void> _confirmAndComplete(
    BuildContext context,
    MaintenanceRecordModel record,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Tandai Servis Selesai?',
          style: TextStyle(
            fontFamily: 'Manrope',
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.primary,
          ),
        ),
        content: Text(
          'Tiket "${record.title}" akan diperbarui ke status COMPLETED di server.',
          style: const TextStyle(
            fontFamily: 'Manrope',
            fontSize: 13,
            color: AppColors.secondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text(
              'Batal',
              style: TextStyle(
                fontFamily: 'Manrope',
                color: AppColors.secondary,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.white,
              elevation: 0,
            ),
            child: const Text(
              'Selesaikan',
              style: TextStyle(
                fontFamily: 'Manrope',
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    try {
      await context.read<ReminderProvider>().markMaintenanceCompleted(
        record.id,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Jadwal servis ditandai selesai')),
        );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Gagal menyelesaikan tiket servis: $e')),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final reminder = context.watch<ReminderProvider>();
    final activeVehicle = context.watch<VehiclesProvider>().activeVehicle;
    final auth = context.watch<AuthProvider>();

    final activeList = reminder.activeRecords;
    final completedList = reminder.completedRecords;
    final canMutateServer =
        activeVehicle != null && auth.isLoggedIn && !auth.isOfflineSession;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.78,
      ),
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      decoration: const BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              const Icon(
                Icons.calendar_month_rounded,
                color: AppColors.primary,
                size: 26,
              ),

              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Pengingat Servis',
                      style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    ),
                    Text(
                      activeVehicle != null
                          ? '${activeVehicle.displayName} • ${activeVehicle.licensePlate}'
                          : 'Belum ada mobil aktif',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 12,
                        color: AppColors.secondary,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => _openSettingsSheet(context),
                child: const Text(
                  'Atur',
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          if (reminder.isOfflineFallback || auth.isOfflineSession) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.28),
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 8,
                    offset: Offset(0, 3),
                  ),
                ],
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.cloud_off_rounded,
                    size: 14,
                    color: AppColors.black,
                  ),
                  SizedBox(width: 6),
                  Text(
                    'Data Lokal (Mode Offline)',
                    style: TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFB45309),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          Flexible(
            child: _buildBody(
              context,
              reminder: reminder,
              activeVehicleId: activeVehicle?.id,
              activeList: activeList,
              completedList: completedList,
              canMutateServer: canMutateServer,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _openSettingsSheet(context),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    side: const BorderSide(color: AppColors.primary),
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  child: const Text(
                    'Atur Jadwal',
                    style: TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: AppColors.white,
                    elevation: 0,
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  child: const Text(
                    'Tutup',
                    style: TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    BuildContext context, {
    required ReminderProvider reminder,
    required String? activeVehicleId,
    required List<MaintenanceRecordModel> activeList,
    required List<MaintenanceRecordModel> completedList,
    required bool canMutateServer,
  }) {
    if (reminder.isLoading && activeList.isEmpty && completedList.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 32),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (reminder.errorMessage != null &&
        activeList.isEmpty &&
        completedList.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.anomali.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.anomali.withValues(alpha: 0.3)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              reminder.errorMessage!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontSize: 12,
                color: AppColors.secondary,
              ),
            ),
            if (activeVehicleId != null) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () =>
                    reminder.fetchMaintenanceForVehicle(activeVehicleId),
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Coba Lagi'),
              ),
            ],
          ],
        ),
      );
    }

    if (activeList.isEmpty && completedList.isEmpty) {
      final estimatedNext = reminder.estimatedNextOilChangeDate;
      final daysLeft = estimatedNext.difference(DateTime.now()).inDays;
      final badgeText = daysLeft <= 0 ? 'Jatuh Tempo' : '$daysLeft Hari Lagi';

      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFF9F9F9),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Estimasi Ganti Oli (Lokal)',
                      style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 11,
                        color: AppColors.secondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      reminder.formatDate(estimatedNext),
                      style: const TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AppColors.blue.withValues(alpha: 0.24),
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x14000000),
                        blurRadius: 8,
                        offset: Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Text(
                    badgeText,
                    style: const TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.black,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Belum ada tiket perawatan aktif di server. Ketuk "Atur Jadwal" untuk menjadwalkan servis.',
              style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 12,
                color: AppColors.secondary,
              ),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final record in activeList) ...[
            _MaintenanceTicketCard(
              record: record,
              formattedDueDate: record.dueDate != null
                  ? reminder.formatDate(record.dueDate!)
                  : 'Belum dijadwalkan',
              isSubmitting: reminder.isSubmitting,
              canComplete: canMutateServer && !reminder.isSubmitting,
              onComplete: () => _confirmAndComplete(context, record),
            ),
            const SizedBox(height: 10),
          ],
          if (completedList.isNotEmpty) ...[
            const SizedBox(height: 6),
            const Text(
              'Selesai Terbaru',
              style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.secondary,
              ),
            ),
            const SizedBox(height: 8),
            for (final record in completedList.take(2)) ...[
              _MaintenanceTicketCard(
                record: record,
                formattedDueDate: record.completedAt != null
                    ? 'Selesai ${reminder.formatDate(record.completedAt!)}'
                    : 'Selesai',
                isSubmitting: false,
                canComplete: false,
                onComplete: null,
              ),
              const SizedBox(height: 8),
            ],
          ],
        ],
      ),
    );
  }
}

class _MaintenanceTicketCard extends StatelessWidget {
  const _MaintenanceTicketCard({
    required this.record,
    required this.formattedDueDate,
    required this.isSubmitting,
    required this.canComplete,
    required this.onComplete,
  });

  final MaintenanceRecordModel record;
  final String formattedDueDate;
  final bool isSubmitting;
  final bool canComplete;
  final VoidCallback? onComplete;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final isOverdue = record.isOverdueAt(now);
    final Color statusColor;
    if (record.isCompleted) {
      statusColor = AppColors.success;
    } else if (isOverdue) {
      statusColor = AppColors.anomali;
    } else if (record.status == MaintenanceStatus.pending ||
        record.status == MaintenanceStatus.inProgress) {
      statusColor = const Color(0xFFB45309);
    } else {
      statusColor = AppColors.blue;
    }

    final useWhiteBadgeText =
        record.status == MaintenanceStatus.pending || record.isCompleted;
    final badgeBg = useWhiteBadgeText
        ? statusColor
        : (statusColor == const Color(0xFFB45309)
                ? const Color(0xFFF59E0B)
                : statusColor)
            .withValues(alpha: 0.14);
    final shadowColor = statusColor == const Color(0xFFB45309)
        ? const Color(0xFFF59E0B)
        : statusColor;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF9F9F9),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isOverdue
              ? AppColors.anomali.withValues(alpha: 0.35)
              : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  record.title,
                  style: const TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: shadowColor.withValues(alpha: 0.22),
                      blurRadius: 8,
                      offset: Offset(0, 3),
                    ),
                  ],
                ),
                child: Text(
                  record.status.wireValue,
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: useWhiteBadgeText
                        ? AppColors.white
                        : statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            record.type.label,
            style: const TextStyle(
              fontFamily: 'Manrope',
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.secondary,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                formattedDueDate,
                style: const TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: statusColor.withValues(alpha: 0.24),
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x14000000),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  record.dueSummaryLabel(now),
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.black,
                  ),
                ),
              ),
            ],
          ),
          if (record.notes != null && record.notes!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              record.notes!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontSize: 11,
                color: AppColors.secondary,
              ),
            ),
          ],
          if (!record.isCompleted) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: ElevatedButton.icon(
                onPressed: canComplete ? onComplete : null,
                icon: isSubmitting
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.white,
                        ),
                      )
                    : null,
                label: const Text(
                  'Selesaikan Servis',
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.white,
                  disabledBackgroundColor: AppColors.border,
                  disabledForegroundColor: AppColors.secondary,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

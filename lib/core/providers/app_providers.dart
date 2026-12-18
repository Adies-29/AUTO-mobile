import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import '../network/api_client.dart';
import 'auth_provider.dart';
import 'car_status_provider.dart';
import 'diagnostics_provider.dart';
import 'obd_connection_provider.dart';
import 'reminder_provider.dart';
import 'vehicles_provider.dart';
import '../../services/auth_service.dart';

/// Builds the shared Provider dependency graph cleanly without circular lifetimes.
List<SingleChildWidget> buildAppProviders({
  GlobalKey<NavigatorState>? navigatorKey,
}) {
  return [
    ChangeNotifierProvider<AuthService>(create: (_) => AuthService()),
    Provider<ApiClient>(
      create: (_) => ApiClient(),
      dispose: (_, client) => client.dispose(),
    ),
    ChangeNotifierProvider<ObdConnectionProvider>(
      lazy: false,
      create: (context) {
        final apiClient = context.read<ApiClient>();
        final obdProvider = ObdConnectionProvider(
          tokenProvider: () => apiClient.accessToken,
        );
        apiClient.attachBaseUrlProvider(
          () => obdProvider.settings.normalizedBackendUrl,
        );
        obdProvider.ensureSettingsLoaded();
        return obdProvider;
      },
    ),
    ChangeNotifierProvider<CarStatusProvider>(
      create: (_) => CarStatusProvider(),
    ),
    ChangeNotifierProvider<DiagnosticsProvider>(
      create: (context) =>
          DiagnosticsProvider(apiClient: context.read<ApiClient>()),
    ),
    ChangeNotifierProvider<ReminderProvider>(
      create: (context) =>
          ReminderProvider(apiClient: context.read<ApiClient>()),
    ),
    ChangeNotifierProvider<VehiclesProvider>(
      create: (context) {
        final obdProvider = context.read<ObdConnectionProvider>();
        final diagnosticsProvider = context.read<DiagnosticsProvider>();
        final reminderProvider = context.read<ReminderProvider>();

        late final VehiclesProvider vehiclesProvider;
        vehiclesProvider = VehiclesProvider(
          apiClient: context.read<ApiClient>(),
          onActiveVehicleChanged: (vehicleId) async {
            await obdProvider.setActiveVehicleId(vehicleId);
            diagnosticsProvider.setActiveVehicleId(vehicleId);
            await reminderProvider.onActiveVehicleChanged(vehicleId);
          },
        );

        reminderProvider.attachMaintenanceCompletedCallback((vehicleId) async {
          await vehiclesProvider.refreshVehicle(vehicleId);
          await diagnosticsProvider.fetchVehicleHistory(vehicleId);
        });

        return vehiclesProvider;
      },
    ),
    ChangeNotifierProvider<AuthProvider>(
      create: (context) {
        final apiClient = context.read<ApiClient>();
        final obdProvider = context.read<ObdConnectionProvider>();
        final vehiclesProvider = context.read<VehiclesProvider>();
        final diagnosticsProvider = context.read<DiagnosticsProvider>();
        final carStatusProvider = context.read<CarStatusProvider>();
        final reminderProvider = context.read<ReminderProvider>();

        late final AuthProvider authProvider;
        authProvider = AuthProvider(
          apiClient: apiClient,
          onLogoutCleanup: () async {
            await obdProvider.disconnect();
            await vehiclesProvider.clear();
            diagnosticsProvider.clear();
            carStatusProvider.reset();
            reminderProvider.clear();
          },
          onSessionExpiredNavigation: () {
            final navState = navigatorKey?.currentState;
            navState?.popUntil((route) => route.isFirst);
          },
        );

        apiClient.attachUnauthorizedHandler(authProvider.handleUnauthorized);
        obdProvider.attachTokenRefreshHandler(apiClient.refreshSessionTokens);
        obdProvider.attachAuthExpiredHandler(authProvider.handleUnauthorized);
        obdProvider.attachUserRoleProvider(() => authProvider.user?.role);
        obdProvider.attachAnomalyAlertHandler((alertJson) {
          final added = diagnosticsProvider.prependRealtimeAlert(alertJson);
          final vehicleId =
              alertJson['vehicleId']?.toString() ??
              vehiclesProvider.activeVehicle?.id ??
              '';
          if (added && vehicleId.isNotEmpty) {
            unawaited(vehiclesProvider.refreshVehicle(vehicleId));
          }
        });

        return authProvider;
      },
    ),
  ];
}

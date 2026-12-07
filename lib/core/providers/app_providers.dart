import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import '../network/api_client.dart';
import 'auth_provider.dart';
import 'car_status_provider.dart';
import 'diagnostics_provider.dart';
import 'obd_connection_provider.dart';
import 'reminder_provider.dart';
import 'vehicles_provider.dart';

/// Builds the shared Provider dependency graph cleanly without circular lifetimes.
List<SingleChildWidget> buildAppProviders() {
  return [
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
        apiClient.attachBaseUrlProvider(() => obdProvider.settings.normalizedBackendUrl);
        obdProvider.ensureSettingsLoaded();
        return obdProvider;
      },
    ),
    ChangeNotifierProvider<CarStatusProvider>(
      create: (_) => CarStatusProvider(),
    ),
    ChangeNotifierProvider<DiagnosticsProvider>(
      create: (context) => DiagnosticsProvider(apiClient: context.read<ApiClient>()),
    ),
    ChangeNotifierProvider<VehiclesProvider>(
      create: (context) {
        final obdProvider = context.read<ObdConnectionProvider>();
        return VehiclesProvider(
          apiClient: context.read<ApiClient>(),
          onActiveVehicleChanged: (vehicleId) => obdProvider.setActiveVehicleId(vehicleId),
        );
      },
    ),
    ChangeNotifierProvider<AuthProvider>(
      create: (context) {
        final obdProvider = context.read<ObdConnectionProvider>();
        final vehiclesProvider = context.read<VehiclesProvider>();
        final diagnosticsProvider = context.read<DiagnosticsProvider>();
        final carStatusProvider = context.read<CarStatusProvider>();
        return AuthProvider(
          apiClient: context.read<ApiClient>(),
          onLogoutCleanup: () async {
            await obdProvider.disconnect();
            await vehiclesProvider.clear();
            diagnosticsProvider.clear();
            carStatusProvider.reset();
          },
        );
      },
    ),
    ChangeNotifierProvider<ReminderProvider>(
      create: (_) => ReminderProvider(),
    ),
  ];
}

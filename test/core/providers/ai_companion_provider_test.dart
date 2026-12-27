import 'package:auto/core/providers/ai_companion_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test(
    'companion visibility follows preference, app readiness, and route',
    () async {
      final provider = AiCompanionProvider();
      final observer = AiCompanionNavigatorObserver(provider);
      await provider.loadSettings();

      expect(provider.canShow, isFalse);

      provider.setAppReady(true);
      final rootRoute = MaterialPageRoute<void>(
        builder: (_) => const SizedBox.shrink(),
      );
      observer.didPush(rootRoute, null);
      expect(provider.canShow, isTrue);

      final pushedRoute = MaterialPageRoute<void>(
        builder: (_) => const SizedBox.shrink(),
      );
      observer.didPush(pushedRoute, rootRoute);
      expect(provider.canShow, isFalse);

      observer.didPop(pushedRoute, rootRoute);
      expect(provider.canShow, isTrue);

      await provider.setEnabled(false);
      expect(provider.canShow, isFalse);
      provider.dispose();
    },
  );

  test('disabled preference is restored from storage', () async {
    SharedPreferences.setMockInitialValues({'ai_companion_enabled': false});
    final provider = AiCompanionProvider();

    await provider.loadSettings();

    expect(provider.isEnabled, isFalse);
    provider.dispose();
  });
}

import 'package:flutter/widgets.dart';
import 'package:flutter/scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AiCompanionProvider extends ChangeNotifier {
  static const _enabledKey = 'ai_companion_enabled';

  bool _isEnabled = true;
  bool _isLoaded = false;
  bool _isAppReady = false;
  bool _isRootRouteVisible = false;

  bool get isEnabled => _isEnabled;
  bool get isLoaded => _isLoaded;
  bool get canShow => _isEnabled && _isAppReady && _isRootRouteVisible;

  Future<void> loadSettings() async {
    final preferences = await SharedPreferences.getInstance();
    _isEnabled = preferences.getBool(_enabledKey) ?? true;
    _isLoaded = true;
    notifyListeners();
  }

  Future<void> setEnabled(bool enabled) async {
    if (!_isLoaded) {
      throw StateError('AI Companion settings have not been loaded.');
    }

    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setBool(_enabledKey, enabled);
    if (!saved) {
      throw StateError('Failed to save AI Companion setting.');
    }

    _isEnabled = enabled;
    notifyListeners();
  }

  void setAppReady(bool ready) {
    if (_isAppReady == ready) return;
    _isAppReady = ready;
    notifyListeners();
  }

  void setRootRouteVisible(bool visible) {
    if (_isRootRouteVisible == visible) return;
    _isRootRouteVisible = visible;
    notifyListeners();
  }
}

class AiCompanionNavigatorObserver extends NavigatorObserver {
  AiCompanionNavigatorObserver(this._provider);

  final AiCompanionProvider _provider;
  final List<Route<dynamic>> _routes = [];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    _routes.add(route);
    _updateVisibility();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    _routes.remove(route);
    _updateVisibility();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didRemove(route, previousRoute);
    _routes.remove(route);
    _updateVisibility();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    if (oldRoute != null) _routes.remove(oldRoute);
    if (newRoute != null) _routes.add(newRoute);
    _updateVisibility();
  }

  void _updateVisibility() {
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.idle) {
      _provider.setRootRouteVisible(_routes.length == 1);
    } else {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _provider.setRootRouteVisible(_routes.length == 1);
      });
    }
  }
}

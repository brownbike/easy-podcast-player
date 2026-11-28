import 'package:connectivity_plus/connectivity_plus.dart';

abstract class ConnectivityChecker {
  Future<bool> hasWifi();
}

class ConnectivityPlusChecker implements ConnectivityChecker {
  @override
  Future<bool> hasWifi() async {
    try {
      final results = await Connectivity().checkConnectivity();
      return results.contains(ConnectivityResult.wifi);
    } catch (_) {
      return false;
    }
  }
}

class FakeConnectivityChecker implements ConnectivityChecker {
  FakeConnectivityChecker({this.wifi = true});
  bool wifi;

  @override
  Future<bool> hasWifi() async => wifi;
}

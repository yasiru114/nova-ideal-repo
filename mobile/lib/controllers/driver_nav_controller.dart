import 'package:flutter/foundation.dart';

/// The four tabs of the driver side, in bottom-bar order.
enum DriverTab { today, requests, payments, account }

/// Which driver tab is showing. A controller, so that any screen can
/// switch tab (the counters on Today, a tapped alert).
class DriverNavController extends ChangeNotifier {
  DriverTab tab = DriverTab.today;

  void goTo(DriverTab value) {
    if (tab == value) return;
    tab = value;
    notifyListeners();
  }
}

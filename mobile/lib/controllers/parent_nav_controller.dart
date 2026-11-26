import 'package:flutter/foundation.dart';

/// The five tabs of the parent side, in bottom-bar order.
enum ParentTab { home, track, payments, alerts, account }

/// Which parent tab is showing. A controller, so that any screen can
/// switch tab (the Home card's "Track van" button, a tapped alert).
class ParentNavController extends ChangeNotifier {
  ParentTab tab = ParentTab.home;

  void goTo(ParentTab value) {
    if (tab == value) return;
    tab = value;
    notifyListeners();
  }
}

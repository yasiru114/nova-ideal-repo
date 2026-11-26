import 'package:flutter/widgets.dart';

/// For screens that fetch data when they open.
///
/// A controller's `load()` notifies its listeners straight away, and
/// Flutter does not allow that while the screen is still being built.
/// This mixin calls [onStart] just after the first frame instead, which is
/// the earliest safe moment. Views never load data inside `build`.
mixin LoadOnStart<T extends StatefulWidget> on State<T> {
  /// Called once, just after the screen first appears.
  void onStart();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) onStart();
    });
  }
}

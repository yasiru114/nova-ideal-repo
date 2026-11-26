import 'package:flutter/foundation.dart';

import '../core/errors/api_exception.dart';

/// The outcome of a user action (save, delete, pay ...), handed back to the
/// view so it can close the screen or show the error under the form.
class ActionResult<T> {
  const ActionResult.success([this.value]) : error = null, ignored = false;

  const ActionResult.failure(ApiException this.error)
    : value = null,
      ignored = false;

  /// The action was not started because another one is still running
  /// (a double tap).
  const ActionResult.ignored() : value = null, error = null, ignored = true;

  final T? value;
  final ApiException? error;
  final bool ignored;

  bool get ok => error == null && !ignored;
}

/// What every controller shares: the state of the screen's data
/// ([loading], [loaded], [error]) and of its current action ([busy]).
///
/// A controller never touches widgets. It calls services, keeps the result
/// and calls `notifyListeners()`; views that watch it then rebuild.
abstract class BaseController extends ChangeNotifier {
  /// True while the screen's data is being fetched.
  bool loading = false;

  /// True once data has arrived at least once. Views show the skeleton only
  /// while `loading && !loaded`, so a refresh keeps the old data on screen.
  bool loaded = false;

  /// Why the last load failed, or null.
  ApiException? error;

  /// True while a user action is running; submit buttons are disabled.
  bool busy = false;

  bool _disposed = false;

  bool get isDisposed => _disposed;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// `notifyListeners` that is safe after the controller was disposed
  /// (a reply can arrive after the user has signed out).
  @protected
  void notify() {
    if (!_disposed) notifyListeners();
  }

  /// Runs a load: flags [loading], records an [error], notifies the views.
  @protected
  Future<void> runLoad(Future<void> Function() body) async {
    loading = true;
    error = null;
    notify();
    try {
      await body();
      loaded = true;
    } on ApiException catch (e) {
      error = e;
    } catch (e) {
      error = ApiException.unexpected('$e');
    } finally {
      loading = false;
      notify();
    }
  }

  /// Runs a user action once: a second call while [busy] is ignored, so a
  /// double tap cannot repeat a payment or a request.
  @protected
  Future<ActionResult<T>> runAction<T>(Future<T> Function() body) async {
    if (busy) return ActionResult<T>.ignored();
    busy = true;
    notify();
    try {
      return ActionResult<T>.success(await body());
    } on ApiException catch (e) {
      return ActionResult<T>.failure(e);
    } catch (e) {
      return ActionResult<T>.failure(ApiException.unexpected('$e'));
    } finally {
      busy = false;
      notify();
    }
  }
}

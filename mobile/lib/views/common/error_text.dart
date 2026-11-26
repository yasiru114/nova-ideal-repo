import 'package:flutter/widgets.dart';

import '../../core/errors/api_exception.dart';
import '../../core/errors/error_messages.dart';

/// The words a screen shows for a failed request (see [ErrorMessages]).
extension ErrorTextContext on BuildContext {
  String errorTitle(ApiException error) => ErrorMessages.title(error);

  /// The server's own message when it sent one, otherwise the app's
  /// sentence for that kind of failure.
  String errorMessage(ApiException error) => ErrorMessages.message(error);
}

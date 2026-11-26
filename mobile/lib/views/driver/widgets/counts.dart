import 'package:flutter/widgets.dart';

import '../../../core/text/app_text.dart';

// English needs two forms, "1 student" and "4 students". Every count on
// the driver side that can be one goes through these, so that a driver
// with a single student never reads "1 students".

/// "1 student" or "4 students".
String studentCount(BuildContext context, int n) =>
    n == 1 ? context.tr('1 student') : context.tr('{n} students', {'n': n});

/// "1 stop" or "5 stops".
String stopCount(BuildContext context, int n) =>
    n == 1 ? context.tr('1 stop') : context.tr('{n} stops', {'n': n});

/// "1 school" or "2 schools".
String schoolCount(BuildContext context, int n) =>
    n == 1 ? context.tr('1 school') : context.tr('{n} schools', {'n': n});

/// "1 student on board" or "3 students on board".
String onBoardCount(BuildContext context, int n) => n == 1
    ? context.tr('1 student on board')
    : context.tr('{n} students on board', {'n': n});

/// "1 rating" or "12 ratings".
String ratingCount(BuildContext context, int n) =>
    n == 1 ? context.tr('1 rating') : context.tr('{n} ratings', {'n': n});

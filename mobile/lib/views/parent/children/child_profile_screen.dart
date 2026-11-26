import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/children_controller.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../models/student.dart';
import '../../common/app_top_bar.dart';
import '../../common/fallback_screens.dart';
import 'child_details_tab.dart';
import 'child_health_tab.dart';
import 'child_people_tab.dart';

/// A child's profile with three tabs: Details, Health, Pickup people.
class ChildProfileScreen extends StatefulWidget {
  const ChildProfileScreen({super.key, required this.studentId});

  final int studentId;

  @override
  State<ChildProfileScreen> createState() => _ChildProfileScreenState();
}

class _ChildProfileScreenState extends State<ChildProfileScreen> {
  // Kept so the screen can still draw the child while it slides away
  // after "Remove this child" (the child is already gone from the list).
  Student? _lastSeen;

  @override
  Widget build(BuildContext context) {
    final found = context.watch<ChildrenController>().byId(widget.studentId);
    final closing = !(ModalRoute.of(context)?.isCurrent ?? true);
    final child = found ?? (closing ? _lastSeen : null);
    if (child == null) {
      return NotFoundScreen(
        message: context.tr('This child is no longer on your account.'),
      );
    }
    _lastSeen = child;
    final subtitle = [
      child.school?.name,
      child.grade,
    ].where((part) => (part ?? '').isNotEmpty).join(' · ');
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppTopBar(
          title: child.fullName,
          subtitle: subtitle.isEmpty ? null : subtitle,
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.of(context)
                      .pushNamed(Routes.childEdit, arguments: child.id),
              child: Text(context.tr('Edit')),
            ),
          ],
          bottom: TabBar(
            tabs: [
              Tab(text: context.tr('Details')),
              Tab(text: context.tr('Health')),
              Tab(text: context.tr('Pickup people')),
            ],
          ),
        ),
        body: SafeArea(
          top: false,
          child: TabBarView(
            children: [
              ChildDetailsTab(child: child),
              ChildHealthTab(child: child),
              ChildPeopleTab(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

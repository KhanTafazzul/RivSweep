import 'package:flutter/material.dart';
import '../screens/rth_route_test_page.dart';

/// Delegates to the dedicated full-screen Liquid Glass RthRouteTestPage.
class RthRouteTestDialog extends StatelessWidget {
  const RthRouteTestDialog({super.key});

  static Future<void> show(BuildContext context) {
    return RthRouteTestPage.open(context);
  }

  @override
  Widget build(BuildContext context) {
    return const RthRouteTestPage();
  }
}

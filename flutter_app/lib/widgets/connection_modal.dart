import 'package:flutter/material.dart';
import '../screens/connection_page.dart';

/// Delegates to the dedicated full-screen Liquid Glass ConnectionPage.
class ConnectionModal extends StatelessWidget {
  const ConnectionModal({super.key});

  static Future<void> show(BuildContext context) {
    return ConnectionPage.open(context);
  }

  @override
  Widget build(BuildContext context) {
    return const ConnectionPage();
  }
}

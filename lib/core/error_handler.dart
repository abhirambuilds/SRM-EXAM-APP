import 'package:flutter/material.dart';

class AppErrorHandler {
  static void showNetworkError(BuildContext context) {
    if (!context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Network issue. Please try again.',
        ),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 3),
      ),
    );
  }

  /// Optional: log error silently (for debugging only)
  static void log(Object error) {
    // ignore: avoid_print
    print('Supabase/Error: $error');
  }
}

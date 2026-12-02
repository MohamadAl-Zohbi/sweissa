import 'package:flutter/material.dart';

/// A red error message under a form. Marked as a "live region", so screen
/// readers announce it as soon as it appears.
class ErrorText extends StatelessWidget {
  final String message;
  const ErrorText(this.message, {super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      container: true,
      label: message,
      child: ExcludeSemantics(
        child: Text(message, style: const TextStyle(color: Colors.red)),
      ),
    );
  }
}

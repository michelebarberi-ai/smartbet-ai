import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'web_preview/goalvdline_web_preview.dart';

/// Isolated, synthetic-data-only browser preview. No mobile startup,
/// network clients, user storage, administrator routes or credentials.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Keep the preview accessible without requiring an initial activation click.
  SemanticsBinding.instance.ensureSemantics();
  runApp(const GoalVdLineWebPreview());
}

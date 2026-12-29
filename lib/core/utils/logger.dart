import 'dart:developer' as developer;

/// Thin wrapper over [developer.log] so all app logging goes through one
/// place; `print` is not used in this project.
void log(Object? message) {
  developer.log(message?.toString() ?? '');
}

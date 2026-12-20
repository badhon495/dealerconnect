import 'dart:developer' as developer;

/// Thin wrapper over [developer.log] so all app logging goes through one
/// place; `print` is forbidden by CLAUDE.md rule 7.
void log(Object? message) {
  developer.log(message?.toString() ?? '');
}

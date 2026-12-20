import 'weekly_report.dart';

/// Read model for the reports screen, built from the local database only.
abstract class ReportsRepository {
  /// Streams the current week's report and keeps it live as orders change.
  ///
  /// The week is Monday–Sunday in local time, based on the injected clock.
  Stream<WeeklyReport> watchWeeklyReport();
}

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_drawer.dart';
import '../../../app/sync_status_action.dart';
import '../../../core/utils/date.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/state_views.dart';
import '../data/reports_repository_impl.dart';
import '../domain/weekly_report.dart';

/// The current week's report, kept live from the local database.
final weeklyReportProvider = StreamProvider<WeeklyReport>((ref) {
  return ref.watch(reportsRepositoryProvider).watchWeeklyReport();
});

/// Weekly sales report: value per day, top dealers and sync-state counts.
class ReportsScreen extends ConsumerWidget {
  /// Creates the reports screen.
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final report = ref.watch(weeklyReportProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reports'),
        actions: const [SyncStatusAction()],
      ),
      drawer: const AppDrawer(),
      body: report.when(
        loading: () => const LoadingView(),
        error: (error, stackTrace) => Center(
          child: ErrorRetryView(
            message: 'Could not load reports from this device.',
            onRetry: () => ref.invalidate(weeklyReportProvider),
          ),
        ),
        data: (report) => report.hasOrders
            ? _ReportBody(report: report)
            : const Center(
                child: EmptyView(
                  message: 'No orders this week',
                  icon: Icons.bar_chart_outlined,
                ),
              ),
      ),
    );
  }
}

/// Scrollable report content once a week with orders exists.
class _ReportBody extends StatelessWidget {
  const _ReportBody({required this.report});

  final WeeklyReport report;

  @override
  Widget build(BuildContext context) {
    final counts = report.counts;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _WeekValueCard(report: report),
        const SizedBox(height: 16),
        _TopDealersCard(dealers: report.topDealers),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _CountTile(
                label: 'Pending',
                count: counts.pending,
                color: Theme.of(context).colorScheme.tertiary,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _CountTile(
                label: 'Synced',
                count: counts.synced,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _CountTile(
                label: 'Rejected',
                count: counts.rejected,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Card with the week's total and the seven-day bar chart.
class _WeekValueCard extends StatelessWidget {
  const _WeekValueCard({required this.report});

  final WeeklyReport report;

  static const List<String> _weekdayLabels = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final weekEnd = DateTime(
      report.weekStart.year,
      report.weekStart.month,
      report.weekStart.day + 6,
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('This week', style: theme.textTheme.titleMedium),
                Text(
                  '${formatShortDate(report.weekStart)} – '
                  '${formatShortDate(weekEnd)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              formatPaisa(report.weekTotalPaisa),
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 16),
            SizedBox(height: 200, child: _WeekBarChart(report: report)),
          ],
        ),
      ),
    );
  }
}

/// Bar chart of the seven days; the tooltip shows the exact Taka amount.
class _WeekBarChart extends StatelessWidget {
  const _WeekBarChart({required this.report});

  final WeeklyReport report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxDay = report.days.fold(
      0,
      (max, day) => day.totalPaisa > max ? day.totalPaisa : max,
    );
    // A little headroom keeps the tallest bar from touching the top edge.
    final maxY = maxDay == 0 ? 1.0 : maxDay * 1.2;
    return BarChart(
      BarChartData(
        minY: 0,
        maxY: maxY,
        alignment: BarChartAlignment.spaceAround,
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          leftTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              getTitlesWidget: (value, meta) {
                final index = value.toInt();
                if (index < 0 ||
                    index >= _WeekValueCard._weekdayLabels.length) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    _WeekValueCard._weekdayLabels[index],
                    style: theme.textTheme.labelSmall,
                  ),
                );
              },
            ),
          ),
        ),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (group) => theme.colorScheme.inverseSurface,
            getTooltipItem: (group, groupIndex, rod, rodIndex) =>
                BarTooltipItem(
                  formatPaisa(rod.toY.round()),
                  TextStyle(color: theme.colorScheme.onInverseSurface),
                ),
          ),
        ),
        barGroups: [
          for (var index = 0; index < report.days.length; index++)
            BarChartGroupData(
              x: index,
              barRods: [
                BarChartRodData(
                  toY: report.days[index].totalPaisa.toDouble(),
                  width: 18,
                  color: theme.colorScheme.primary,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(4),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Card listing this week's five best dealers by order value.
class _TopDealersCard extends StatelessWidget {
  const _TopDealersCard({required this.dealers});

  final List<TopDealer> dealers;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text('Top dealers', style: theme.textTheme.titleMedium),
            ),
            if (dealers.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Text(
                  'No dealer orders this week',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              for (var index = 0; index < dealers.length; index++)
                ListTile(
                  dense: true,
                  leading: CircleAvatar(
                    radius: 14,
                    child: Text('${index + 1}'),
                  ),
                  title: Text(dealers[index].name),
                  trailing: Text(formatPaisa(dealers[index].totalPaisa)),
                ),
          ],
        ),
      ),
    );
  }
}

/// One of the three order-count tiles under the chart.
class _CountTile extends StatelessWidget {
  const _CountTile({
    required this.label,
    required this.count,
    required this.color,
  });

  final String label;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
        child: Column(
          children: [
            Text(
              '$count',
              style: theme.textTheme.headlineSmall?.copyWith(color: color),
            ),
            const SizedBox(height: 4),
            Text(label, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

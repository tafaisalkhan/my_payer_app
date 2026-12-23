import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mynamaz_scheduler/features/prayer/domain/models/prayer_record.dart';
import 'package:mynamaz_scheduler/features/prayer/domain/prayer_progress_report.dart';

class PrayerProgressReport extends StatelessWidget {
  final List<PrayerRecord> records;
  final PrayerReportPeriod period;
  final DateTime selectedDate;
  final DateTime installed;

  const PrayerProgressReport({
    super.key,
    required this.records,
    required this.period,
    required this.selectedDate,
    required this.installed,
  });

  @override
  Widget build(BuildContext context) {
    final comparison = PrayerProgressReportCalculator.compare(
      records: records,
      period: period,
      selectedDate: selectedDate,
      installed: installed,
    );
    final current = comparison.current;
    final previous = comparison.previous;
    final change = comparison.completionChange;
    final colors = Theme.of(context).colorScheme;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Card(
        color: colors.primaryContainer.withValues(alpha: .45),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            CircleAvatar(
              backgroundColor: colors.primary,
              foregroundColor: colors.onPrimary,
              child: Icon(
                  current.completed == current.expected && current.expected > 0
                      ? Icons.auto_awesome
                      : change >= 0
                          ? Icons.trending_up
                          : Icons.favorite_outline),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Progress report',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 3),
                    Text(comparison.encouragement),
                  ]),
            ),
          ]),
        ),
      ),
      const SizedBox(height: 8),
      _MetricGrid(summary: current),
      const SizedBox(height: 8),
      _SectionCard(
        title: 'Current vs previous',
        subtitle: _comparisonLabel(period, current, previous),
        child: Column(children: [
          _ComparisonBar(
            label: 'Prayer completion',
            current: current.completionRate,
            previous: previous.completionRate,
          ),
          const SizedBox(height: 14),
          _ComparisonBar(
            label: 'On time',
            current: current.onTimeRate,
            previous: previous.onTimeRate,
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              previous.expected == 0
                  ? 'No earlier tracked period is available yet.'
                  : change == 0
                      ? 'No change from the previous period.'
                      : '${change > 0 ? 'Improved' : 'Changed'} by ${(change.abs() * 100).round()} percentage points.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ]),
      ),
      const SizedBox(height: 8),
      _SectionCard(
        title: 'Prayer status',
        subtitle: '${current.checkedIn} check-ins',
        child: _StatusGraph(summary: current),
      ),
      const SizedBox(height: 8),
      _SectionCard(
        title: 'Progress by prayer',
        subtitle: 'See which prayer needs the most attention',
        child: _PrayerBars(summary: current),
      ),
      if (period != PrayerReportPeriod.day) ...[
        const SizedBox(height: 8),
        _SectionCard(
          title: switch (period) {
            PrayerReportPeriod.week => 'Daily progress',
            PrayerReportPeriod.month => 'Weekly progress',
            PrayerReportPeriod.year => 'Monthly progress',
            PrayerReportPeriod.day => 'Daily progress',
          },
          subtitle: 'Prayer completion percentage over time',
          child: _TrendGraph(summary: current, period: period),
        ),
      ],
      const SizedBox(height: 8),
      _SectionCard(
        title: 'Congregation progress',
        subtitle: 'For prayers marked on time',
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          _SmallStat(
              label: 'Mosque',
              value:
                  '${(current.mosqueRate * 100).round()}% (${current.mosque})',
              icon: Icons.mosque_outlined),
          _SmallStat(
              label: 'Home',
              value:
                  '${current.onTime == 0 ? 0 : (current.home / current.onTime * 100).round()}% (${current.home})',
              icon: Icons.home_outlined),
          _SmallStat(
              label: 'Takbir-e-Ula',
              value:
                  '${(current.takbirRate * 100).round()}% (${current.takbir})',
              icon: Icons.star_outline),
          _SmallStat(
              label: 'Rakats missed',
              value: '${current.missedRakats}',
              icon: Icons.warning_amber_rounded),
        ]),
      ),
      const SizedBox(height: 8),
      _SectionCard(
        title: 'Day-by-day attention log',
        subtitle: 'Exact days you missed Takbir-e-Ula, Rakats, or prayed at Home',
        child: _AttentionDayBreakdown(
          records: records,
          start: current.start,
          end: current.end,
        ),
      ),
      const SizedBox(height: 72),
    ]);
  }

  static String _comparisonLabel(PrayerReportPeriod period,
      PrayerReportSummary current, PrayerReportSummary previous) {
    String range(PrayerReportSummary value) {
      if (value.start == value.end) {
        return DateFormat('d MMM').format(value.start);
      }
      return '${DateFormat('d MMM').format(value.start)}-${DateFormat('d MMM').format(value.end)}';
    }

    return '${range(current)} compared with ${range(previous)}';
  }
}

class _AttentionDayBreakdown extends StatelessWidget {
  final List<PrayerRecord> records;
  final DateTime start;
  final DateTime end;

  const _AttentionDayBreakdown({
    required this.records,
    required this.start,
    required this.end,
  });

  @override
  Widget build(BuildContext context) {
    final startIso = DateFormat('yyyy-MM-dd').format(start);
    final endIso = DateFormat('yyyy-MM-dd').format(end);
    final scoped = records
        .where((r) =>
            r.date.compareTo(startIso) >= 0 && r.date.compareTo(endIso) <= 0)
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    final missedTakbir = <String>[];
    final missedRakats = <String>[];
    final homeNamaz = <String>[];
    final missedOrQada = <String>[];

    String fmtDate(String iso) {
      try {
        return DateFormat('d MMM').format(DateTime.parse(iso));
      } catch (_) {
        return iso;
      }
    }

    for (final r in scoped) {
      final dayLabel = fmtDate(r.date);
      if (r.status == PrayerStatus.onTime && r.place == PrayerPlace.mosque) {
        if (!r.takbirEUla) {
          missedTakbir.add('$dayLabel · ${r.prayerName}');
        }
        final fard = PrayerRecord.fardRakatCount(r.prayerName);
        if (r.joinedRakats != null && r.joinedRakats! < fard) {
          final missedCount = fard - r.joinedRakats!;
          missedRakats.add('$dayLabel · ${r.prayerName} (-$missedCount)');
        }
      } else if (r.status == PrayerStatus.onTime &&
          r.place == PrayerPlace.home) {
        homeNamaz.add('$dayLabel · ${r.prayerName}');
      } else if (r.status == PrayerStatus.notPrayed ||
          r.status == PrayerStatus.qada) {
        final tag = r.status == PrayerStatus.qada ? 'Qada' : 'Missed';
        missedOrQada.add('$dayLabel · ${r.prayerName} ($tag)');
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _AttentionCategoryRow(
          title: 'Missed Takbir-e-Ula',
          icon: Icons.star_border_rounded,
          color: Colors.amber.shade800,
          items: missedTakbir,
        ),
        const SizedBox(height: 10),
        _AttentionCategoryRow(
          title: 'Missed Rakats',
          icon: Icons.warning_amber_rounded,
          color: Colors.deepOrange,
          items: missedRakats,
        ),
        const SizedBox(height: 10),
        _AttentionCategoryRow(
          title: 'Home Namaz',
          icon: Icons.home_outlined,
          color: Colors.indigo,
          items: homeNamaz,
        ),
        const SizedBox(height: 10),
        _AttentionCategoryRow(
          title: 'Missed / Qada',
          icon: Icons.event_busy_outlined,
          color: Colors.redAccent,
          items: missedOrQada,
        ),
      ],
    );
  }
}

class _AttentionCategoryRow extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color color;
  final List<String> items;

  const _AttentionCategoryRow({
    required this.title,
    required this.icon,
    required this.color,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 6),
              Text(
                '$title (${items.length})',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (items.isEmpty)
            Text(
              'MashaAllah! None in this period.',
              style: theme.textTheme.bodySmall,
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final item in items.take(12))
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: color.withValues(alpha: 0.35)),
                    ),
                    child: Text(
                      item,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                if (items.length > 12)
                  Text(
                    '+${items.length - 12} more',
                    style: theme.textTheme.bodySmall?.copyWith(color: color),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _MetricGrid extends StatelessWidget {
  final PrayerReportSummary summary;
  const _MetricGrid({required this.summary});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final width = (box.maxWidth - 8) / 2;
        return Wrap(spacing: 8, runSpacing: 8, children: [
          _MetricCard(
              width: width,
              label: 'Completed ${summary.completed}/${summary.expected}',
              value: '${(summary.completionRate * 100).round()}%',
              icon: Icons.check_circle_outline),
          _MetricCard(
              width: width,
              label: 'On time',
              value: '${(summary.onTimeRate * 100).round()}%',
              icon: Icons.schedule),
          _MetricCard(
              width: width,
              label: 'Missed',
              value: '${summary.missed}',
              icon: Icons.event_busy_outlined),
          _MetricCard(
              width: width,
              label: 'Pending',
              value: '${summary.pending}',
              icon: Icons.hourglass_empty),
        ]);
      });
}

class _MetricCard extends StatelessWidget {
  final double width;
  final String label;
  final String value;
  final IconData icon;
  const _MetricCard(
      {required this.width,
      required this.label,
      required this.value,
      required this.icon});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Icon(icon, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontWeight: FontWeight.bold)),
                      Text(label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall),
                    ]),
              ),
            ]),
          ),
        ),
      );
}

class _SectionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget child;
  const _SectionCard(
      {required this.title, required this.subtitle, required this.child});

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold)),
            Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 16),
            child,
          ]),
        ),
      );
}

class _ComparisonBar extends StatelessWidget {
  final String label;
  final double current;
  final double previous;
  const _ComparisonBar(
      {required this.label, required this.current, required this.previous});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      _LabeledBar(label: 'Current', value: current, color: colors.primary),
      const SizedBox(height: 5),
      _LabeledBar(label: 'Previous', value: previous, color: colors.secondary),
    ]);
  }
}

class _LabeledBar extends StatelessWidget {
  final String label;
  final double value;
  final Color color;
  const _LabeledBar(
      {required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) => Row(children: [
        SizedBox(
            width: 62,
            child: Text(label, style: Theme.of(context).textTheme.bodySmall)),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
                value: value.clamp(0, 1), minHeight: 12, color: color),
          ),
        ),
        SizedBox(
            width: 44,
            child: Text('${(value * 100).round()}%', textAlign: TextAlign.end)),
      ]);
}

class _StatusGraph extends StatelessWidget {
  final PrayerReportSummary summary;
  const _StatusGraph({required this.summary});

  @override
  Widget build(BuildContext context) {
    final total = math.max(1, summary.expected);
    final values = [
      ('On time', summary.onTime, Colors.green),
      ('Qada', summary.qada, Colors.orange),
      ('Missed', summary.missed, Colors.red),
      ('Pending', summary.pending, Colors.blueGrey),
    ];
    return Column(children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          height: 22,
          child: Row(children: [
            for (final item in values)
              if (item.$2 > 0)
                Expanded(flex: item.$2, child: ColoredBox(color: item.$3)),
            if (summary.expected == 0)
              const Expanded(child: ColoredBox(color: Colors.blueGrey)),
          ]),
        ),
      ),
      const SizedBox(height: 10),
      Wrap(spacing: 12, runSpacing: 6, children: [
        for (final item in values)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.circle, size: 9, color: item.$3),
            const SizedBox(width: 4),
            Text('${item.$1} ${item.$2} (${(item.$2 / total * 100).round()}%)'),
          ]),
      ]),
    ]);
  }
}

class _PrayerBars extends StatelessWidget {
  final PrayerReportSummary summary;
  const _PrayerBars({required this.summary});

  @override
  Widget build(BuildContext context) => Column(children: [
        for (final name in PrayerProgressReportCalculator.prayerNames) ...[
          _LabeledBar(
            label: name,
            value: (summary.expectedByPrayer[name] ?? 0) == 0
                ? 0
                : (summary.completedByPrayer[name] ?? 0) /
                    summary.expectedByPrayer[name]!,
            color: Theme.of(context).colorScheme.primary,
          ),
          if (name != PrayerProgressReportCalculator.prayerNames.last)
            const SizedBox(height: 8),
        ],
      ]);
}

class _TrendGraph extends StatelessWidget {
  final PrayerReportSummary summary;
  final PrayerReportPeriod period;
  const _TrendGraph({required this.summary, required this.period});

  @override
  Widget build(BuildContext context) {
    final points = <(String, int, int)>[];
    if (summary.expected == 0) {
      return const Text('No tracked days in this period.');
    }
    if (period == PrayerReportPeriod.week) {
      for (var day = summary.start;
          !day.isAfter(summary.end);
          day = day.add(const Duration(days: 1))) {
        final iso = DateFormat('yyyy-MM-dd').format(day);
        points.add((
          DateFormat('E').format(day).substring(0, 1),
          summary.completedByDay[iso] ?? 0,
          5
        ));
      }
    } else if (period == PrayerReportPeriod.month) {
      var cursor = summary.start;
      var week = 1;
      while (!cursor.isAfter(summary.end)) {
        final weekEnd = cursor.add(const Duration(days: 6)).isAfter(summary.end)
            ? summary.end
            : cursor.add(const Duration(days: 6));
        var completed = 0;
        for (var day = cursor;
            !day.isAfter(weekEnd);
            day = day.add(const Duration(days: 1))) {
          completed +=
              summary.completedByDay[DateFormat('yyyy-MM-dd').format(day)] ?? 0;
        }
        points.add(
            ('W$week', completed, (weekEnd.difference(cursor).inDays + 1) * 5));
        cursor = weekEnd.add(const Duration(days: 1));
        week++;
      }
    } else {
      for (var month = 1; month <= 12; month++) {
        final monthStart = DateTime(summary.start.year, month, 1);
        final monthEnd = DateTime(summary.start.year, month + 1, 0);
        final start =
            monthStart.isBefore(summary.start) ? summary.start : monthStart;
        final end = monthEnd.isAfter(summary.end) ? summary.end : monthEnd;
        if (start.isAfter(end)) continue;
        var completed = 0;
        for (var day = start;
            !day.isAfter(end);
            day = day.add(const Duration(days: 1))) {
          completed +=
              summary.completedByDay[DateFormat('yyyy-MM-dd').format(day)] ?? 0;
        }
        points.add((
          DateFormat('MMM').format(monthStart).substring(0, 1),
          completed,
          (end.difference(start).inDays + 1) * 5,
        ));
      }
    }
    return SizedBox(
      height: 150,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final point in points)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child:
                  Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                Text(
                    '${point.$3 == 0 ? 0 : (point.$2 / point.$3 * 100).round()}%',
                    style: Theme.of(context).textTheme.labelSmall),
                const SizedBox(height: 3),
                Flexible(
                  child: FractionallySizedBox(
                    heightFactor:
                        point.$3 == 0 ? 0 : math.max(.04, point.$2 / point.$3),
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary,
                        borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(6)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                Text(point.$1, style: Theme.of(context).textTheme.labelSmall),
              ]),
            ),
          ),
      ]),
    );
  }
}

class _SmallStat extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  const _SmallStat(
      {required this.label, required this.value, required this.icon});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 18),
          const SizedBox(width: 6),
          Text('$label: ', style: Theme.of(context).textTheme.bodySmall),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
        ]),
      );
}

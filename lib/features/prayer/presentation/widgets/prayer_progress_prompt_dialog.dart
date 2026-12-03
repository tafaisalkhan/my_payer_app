import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mynamaz_scheduler/features/prayer/domain/models/prayer_record.dart';
import 'package:mynamaz_scheduler/features/prayer/domain/prayer_check_in_service.dart';
import 'package:mynamaz_scheduler/features/prayer/domain/prayer_progress_report.dart';
import 'package:mynamaz_scheduler/features/prayer/presentation/providers/prayer_providers.dart';
import 'package:mynamaz_scheduler/features/prayer/presentation/widgets/prayer_progress_report.dart';

class PrayerProgressPromptDialog extends ConsumerStatefulWidget {
  const PrayerProgressPromptDialog({super.key});

  @override
  ConsumerState<PrayerProgressPromptDialog> createState() =>
      _PrayerProgressPromptDialogState();
}

class _PrayerProgressPromptDialogState
    extends ConsumerState<PrayerProgressPromptDialog> {
  PrayerReportPeriod _period = PrayerReportPeriod.week;
  late final Future<(List<PrayerRecord>, DateTime)> _data = _load();

  Future<(List<PrayerRecord>, DateTime)> _load() async {
    final records =
        await ref.read(prayerRepositoryProvider).getAllPrayerRecords();
    final installed = await PrayerCheckInService.installDate();
    return (records, installed);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      titlePadding: const EdgeInsets.fromLTRB(20, 18, 8, 8),
      title: Row(children: [
        const Icon(Icons.insights_rounded),
        const SizedBox(width: 10),
        const Expanded(child: Text('Namaz progress')),
        IconButton(
          tooltip: 'Close',
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.close),
        ),
      ]),
      content: SizedBox(
        width: 560,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SegmentedButton<PrayerReportPeriod>(
            segments: const [
              ButtonSegment(value: PrayerReportPeriod.day, label: Text('Day')),
              ButtonSegment(value: PrayerReportPeriod.week, label: Text('Week')),
              ButtonSegment(value: PrayerReportPeriod.month, label: Text('Month')),
              ButtonSegment(value: PrayerReportPeriod.year, label: Text('Year')),
            ],
            selected: {_period},
            showSelectedIcon: false,
            onSelectionChanged: (value) =>
                setState(() => _period = value.first),
          ),
          const SizedBox(height: 10),
          Flexible(
            child: FutureBuilder<(List<PrayerRecord>, DateTime)>(
              future: _data,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Text('Could not load progress: ${snapshot.error}'),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                return SingleChildScrollView(
                  child: PrayerProgressReport(
                    records: snapshot.data!.$1,
                    period: _period,
                    selectedDate: DateTime.now(),
                    installed: snapshot.data!.$2,
                  ),
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}

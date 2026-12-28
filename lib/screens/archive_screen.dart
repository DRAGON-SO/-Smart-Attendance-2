import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_strings.dart';
import '../core/hijri.dart';
import '../models/models.dart';
import '../state/app_provider.dart';

/// Daily archive: every recorded day kept with its Gregorian/Hijri
/// date, class and lesson. Tapping a day reopens it in the register
/// to view, export or send again. Nothing is auto-deleted.
class ArchiveScreen extends StatelessWidget {
  const ArchiveScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final provider = context.read<AppProvider>();
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(s.archiveTitle)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(
              s.archiveHint,
              style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<ArchiveDay>>(
              future: provider.archiveDays(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final days = snapshot.data ?? const <ArchiveDay>[];
                if (days.isEmpty) {
                  return Center(child: Text(s.archiveEmpty));
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: days.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, idx) {
                    final day = days[idx];
                    final date =
                        DateTime.tryParse(day.dateKey) ?? DateTime.now();
                    final hijri =
                        HijriDate.fromGregorian(date).format(s.isAr);
                    final parts = <String>[
                      if (day.groupName.trim().isNotEmpty)
                        day.groupName.trim(),
                      if (day.lessonPeriod != null)
                        s.periodLabel(day.lessonPeriod!),
                    ];
                    return Card(
                      child: ListTile(
                        leading: Icon(Icons.folder_copy_rounded,
                            color: cs.primary),
                        title: Text(
                          '${day.dateKey}  •  $hijri',
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 14),
                        ),
                        subtitle: Text(
                          [
                            if (parts.isNotEmpty) parts.join(' • '),
                            '${s.present}: ${day.present} • '
                                '${s.late}: ${day.late} • '
                                '${s.absent}: ${day.absent} • '
                                '${s.all}: ${day.total}',
                          ].join('\n'),
                          style: TextStyle(
                              fontSize: 12, color: cs.onSurfaceVariant),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () async {
                          await provider.openArchiveDay(day);
                          if (context.mounted) Navigator.pop(context);
                        },
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

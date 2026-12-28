import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_strings.dart';
import '../state/app_provider.dart';

/// Multi-select class chips: all classes, one class, or several together.
/// The selection drives scanning pool, records and exports.
class ClassSelector extends StatelessWidget {
  const ClassSelector({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final provider = context.watch<AppProvider>();
    final classes = provider.classNames;
    if (classes.isEmpty && !provider.hasUnclassifiedStudents) {
      return const SizedBox.shrink();
    }
    final selected = provider.selectedClasses;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.class_outlined,
                size: 17, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 6),
            Text(s.classes,
                style:
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
          ],
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              ChoiceChip(
                label: Text(s.allClasses),
                selected: selected.isEmpty,
                onSelected: (_) => provider.setSelectedClasses({}),
              ),
              for (final c in classes) ...[
                const SizedBox(width: 7),
                FilterChip(
                  label: Text(c),
                  selected: selected.contains(c),
                  onSelected: (_) => provider.toggleSelectedClass(c),
                ),
              ],
              if (provider.hasUnclassifiedStudents) ...[
                const SizedBox(width: 7),
                FilterChip(
                  label: Text(s.noClass),
                  selected: selected.contains(''),
                  onSelected: (_) => provider.toggleSelectedClass(''),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

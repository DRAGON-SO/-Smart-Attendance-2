import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/app_strings.dart';
import '../core/app_theme.dart';
import '../models/models.dart';
import '../state/app_provider.dart';

/// Manual edit of one student's record after camera/video scanning:
/// change present/absent/late and times; reflected in register/reports.
Future<void> showManualEditSheet(
  BuildContext context,
  StudentAttendanceEntry entry,
  String dateKey,
) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (_) => ManualEditSheet(entry: entry, dateKey: dateKey),
  );
}

class ManualEditSheet extends StatefulWidget {
  final StudentAttendanceEntry entry;
  final String dateKey;

  const ManualEditSheet({required this.entry, required this.dateKey});

  @override
  State<ManualEditSheet> createState() => ManualEditSheetState();
}

class ManualEditSheetState extends State<ManualEditSheet> {
  late AttendanceStatus _status;
  DateTime? _checkIn;
  DateTime? _checkOut;
  bool _saving = false;
  late TextEditingController _notesCtrl;

  @override
  void initState() {
    super.initState();
    _status = widget.entry.status;
    _checkIn = widget.entry.checkInTime;
    _checkOut = widget.entry.checkOutTime;
    _notesCtrl = TextEditingController(text: widget.entry.notes);
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickTime({required bool isCheckIn}) async {
    final base = (isCheckIn ? _checkIn : _checkOut) ?? DateTime.now();
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(base),
    );
    if (picked == null || !mounted) return;
    final date = DateTime.tryParse(widget.dateKey) ?? DateTime.now();
    final dt = DateTime(date.year, date.month, date.day, picked.hour, picked.minute);
    setState(() {
      if (isCheckIn) {
        _checkIn = dt;
        if (_status == AttendanceStatus.absent) _status = AttendanceStatus.present;
      } else {
        _checkOut = dt;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final timeFmt = DateFormat('hh:mm a');
    final provider = context.read<AppProvider>();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          4,
          16,
          MediaQuery.of(context).viewInsets.bottom + 18,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.entry.student.name,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              Text(
                s.manualEdit,
                style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 14),
              SegmentedButton<AttendanceStatus>(
                segments: [
                  ButtonSegment(value: AttendanceStatus.present, label: Text(s.present)),
                  ButtonSegment(value: AttendanceStatus.late, label: Text(s.late)),
                  ButtonSegment(value: AttendanceStatus.absent, label: Text(s.absent)),
                ],
                selected: {_status},
                onSelectionChanged: (sel) {
                  setState(() {
                    _status = sel.first;
                    if (_status == AttendanceStatus.absent) {
                      _checkIn = null;
                      _checkOut = null;
                    } else {
                      _checkIn ??= DateTime.now();
                    }
                  });
                },
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickTime(isCheckIn: true),
                      icon: const Icon(Icons.login_rounded, size: 17),
                      label: Text(_checkIn != null ? timeFmt.format(_checkIn!) : s.checkInTime),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (_checkIn != null)
                    IconButton(
                      tooltip: s.clearTime,
                      onPressed: () => setState(() => _checkIn = null),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickTime(isCheckIn: false),
                      icon: const Icon(Icons.logout_rounded, size: 17),
                      label: Text(_checkOut != null ? timeFmt.format(_checkOut!) : s.checkOutTime),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (_checkOut != null)
                    IconButton(
                      tooltip: s.clearTime,
                      onPressed: () => setState(() => _checkOut = null),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _notesCtrl,
                decoration: InputDecoration(labelText: s.notes),
                maxLines: 2,
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _saving
                    ? null
                    : () async {
                        setState(() => _saving = true);
                        try {
                          final rec = AttendanceRecord(
                            id: widget.entry.record?.id,
                            studentId: widget.entry.student.id!,
                            dateKey: widget.dateKey,
                            status: _status,
                            checkInTime: _status == AttendanceStatus.absent ? null : _checkIn,
                            checkOutTime: _status == AttendanceStatus.absent ? null : _checkOut,
                            source: AttendanceSource.manual,
                            confidence: widget.entry.confidence,
                            notes: _notesCtrl.text.trim(),
                            lessonPeriod: widget.entry.lessonPeriod,
                            lessonLabel: widget.entry.lessonLabel,
                          );
                          await provider.saveManualAttendance(rec);
                          if (context.mounted) {
                            Navigator.pop(context);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(s.savedSuccess), backgroundColor: AppColors.present),
                            );
                          }
                        } finally {
                          if (mounted) setState(() => _saving = false);
                        }
                      },
                icon: const Icon(Icons.save_rounded),
                label: Text(s.save),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

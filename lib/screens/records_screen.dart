import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/app_strings.dart';
import '../core/hijri.dart';
import '../models/models.dart';
import '../services/export_service.dart';
import '../services/pdf_export_service.dart';
import '../state/app_provider.dart';
import '../widgets/class_selector.dart';
import '../widgets/manual_edit_sheet.dart';
import '../widgets/muse_email_dialog.dart';
import '../widgets/status_badge.dart';
import 'archive_screen.dart';
import 'pdf_preview_screen.dart';

class RecordsScreen extends StatefulWidget {
  final VoidCallback onOpenSettings;

  const RecordsScreen({super.key, required this.onOpenSettings});

  @override
  State<RecordsScreen> createState() => _RecordsScreenState();
}

class _RecordsScreenState extends State<RecordsScreen> {
  final _searchCtrl = TextEditingController();
  int _statusFilter = 0; // 0=all, 1=present, 2=late, 3=absent, 4=checkedOut

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate(AppProvider provider) async {
    final current = DateTime.tryParse(provider.selectedDateKey) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) {
      await provider.selectDate(DateFormat('yyyy-MM-dd').format(picked));
    }
  }

  Future<void> _exportExcel(AppProvider provider) async {
    final s = AppStrings.of(context);
    await ExportService.shareExcel(
      entries: provider.selectedEntries,
      dateKey: provider.selectedDateKey,
      isArabic: s.isAr,
      institutionName: provider.institutionName,
      teacherName: provider.teacherName,
      professionLabel: s.professionName(provider.profession),
      subject: provider.subject,
      classLabel: provider.selectedClassesLabel.isNotEmpty
          ? provider.selectedClassesLabel
          : provider.className,
    );
  }

  Future<void> _exportImage(AppProvider provider) async {
    final s = AppStrings.of(context);
    final bytes = await PdfExportService.generateAttendanceReport(
      entries: provider.selectedEntries,
      dateKey: provider.selectedDateKey,
      isArabic: s.isAr,
      institutionName: provider.institutionName,
      teacherName: provider.teacherName,
      className: provider.selectedClassesLabel.isNotEmpty
          ? provider.selectedClassesLabel
          : provider.className,
      professionLabel: s.professionName(provider.profession),
      subject: provider.subject,
      customLogoBytes: await provider.schoolLogoBytes(),
    );
    await ExportService.shareReportImages(
      pdfBytes: bytes,
      dateKey: provider.selectedDateKey,
    );
  }


  Future<void> _sendToMuse(AppProvider provider) async {
    final museEmail = await ensureMuseEmail(context);
    if (museEmail == null || !mounted) return;
    final s = AppStrings.of(context);
    final classLabel = provider.selectedClassesLabel.isNotEmpty
        ? provider.selectedClassesLabel
        : provider.className;
    final bytes = await PdfExportService.generateAttendanceReport(
      entries: provider.selectedEntries,
      dateKey: provider.selectedDateKey,
      isArabic: s.isAr,
      institutionName: provider.institutionName,
      teacherName: provider.teacherName,
      className: classLabel,
      professionLabel: s.professionName(provider.profession),
      subject: provider.subject,
      customLogoBytes: await provider.schoolLogoBytes(),
    );
    // Most common lesson stamp among today's entries, if any.
    final labels = provider.selectedEntries
        .map((e) => e.lessonLabel.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final lessonLabel = labels.isEmpty
        ? ''
        : (labels..sort()).elementAt(labels.length ~/ 2);
    final sent = await ExportService.sendPdfToMuse(
      museEmail: museEmail,
      pdfBytes: bytes,
      dateKey: provider.selectedDateKey,
      isArabic: s.isAr,
      classLabel: classLabel,
      lessonLabel: lessonLabel,
      teacherName: provider.teacherName,
    );
    if (!sent && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.sendToMuseFailed)),
      );
    }
  }

  Future<void> _openManualEdit(StudentAttendanceEntry entry, String dateKey) =>
      showManualEditSheet(context, entry, dateKey);

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final provider = context.watch<AppProvider>();
    final cs = Theme.of(context).colorScheme;
    final timeFmt = DateFormat('hh:mm a');

    final allEntries = provider.selectedEntries;
    final query = _searchCtrl.text.trim().toLowerCase();

    final presentCount = allEntries.where((e) => e.status == AttendanceStatus.present).length;
    final lateCount = allEntries.where((e) => e.status == AttendanceStatus.late).length;
    final absentCount = allEntries.where((e) => e.status == AttendanceStatus.absent).length;
    final outCount = allEntries.where((e) => e.checkOutTime != null).length;

    final filtered = allEntries.where((e) {
      final matchesFilter = switch (_statusFilter) {
        1 => e.status == AttendanceStatus.present,
        2 => e.status == AttendanceStatus.late,
        3 => e.status == AttendanceStatus.absent,
        4 => e.checkOutTime != null,
        _ => true,
      };
      if (!matchesFilter) return false;
      if (query.isEmpty) return true;
      return e.student.name.toLowerCase().contains(query) ||
          e.student.studentCode.toLowerCase().contains(query);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(s.recordsTitle),
        actions: [
          IconButton(
            tooltip: s.archiveTitle,
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ArchiveScreen()),
            ),
            icon: const Icon(Icons.folder_copy_rounded),
          ),
          IconButton(
            tooltip: s.settings,
            onPressed: widget.onOpenSettings,
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      floatingActionButton: PopupMenuButton<String>(
        tooltip: s.exportReport,
        onSelected: (value) {
          if (value == 'pdf') {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) =>
                    PdfPreviewScreen(dateKey: provider.selectedDateKey),
              ),
            );
          } else if (value == 'excel') {
            _exportExcel(provider);
          } else if (value == 'image') {
            _exportImage(provider);
          } else if (value == 'muse') {
            _sendToMuse(provider);
          }
        },
        itemBuilder: (_) => [
          PopupMenuItem(
            value: 'muse',
            child: ListTile(
              leading: const Icon(Icons.mark_email_read_rounded),
              title: Text(s.sendToMuse,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(s.sendToMuseHint,
                  style: const TextStyle(fontSize: 11.5)),
            ),
          ),
          PopupMenuItem(
            value: 'pdf',
            child: ListTile(
              leading: const Icon(Icons.picture_as_pdf_rounded),
              title: Text(s.exportPdfReport),
            ),
          ),
          PopupMenuItem(
            value: 'excel',
            child: ListTile(
              leading: const Icon(Icons.table_chart_rounded),
              title: Text(s.exportExcel),
            ),
          ),
          PopupMenuItem(
            value: 'image',
            child: ListTile(
              leading: const Icon(Icons.image_rounded),
              title: Text(s.exportImage),
            ),
          ),
        ],
        child: IgnorePointer(
          child: FloatingActionButton.extended(
            onPressed: () {},
          icon: const Icon(Icons.ios_share_rounded),
            label: Text(s.exportReport,
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ),
      ),
      body: Column(
        children: [
          // Date picker bar
          Container(
            color: cs.surface,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Column(
              children: [
                InkWell(
                  onTap: () => _pickDate(provider),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: cs.primaryContainer.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.calendar_today_rounded, size: 18, color: cs.primary),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '${provider.selectedDateKey}  •  ${HijriDate.fromGregorian(DateTime.tryParse(provider.selectedDateKey) ?? DateTime.now()).format(s.isAr)}',
                            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: cs.primary),
                          ),
                        ),
                        Icon(Icons.arrow_drop_down_rounded, color: cs.primary),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                const ClassSelector(),
                const SizedBox(height: 10),
                TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: s.searchStudents,
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  ),
                ),
              ],
            ),
          ),

          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                ChoiceChip(
                  label: Text('${s.all} (${allEntries.length})'),
                  selected: _statusFilter == 0,
                  onSelected: (_) => setState(() => _statusFilter = 0),
                ),
                const SizedBox(width: 7),
                ChoiceChip(
                  label: Text('${s.present} ($presentCount)'),
                  selected: _statusFilter == 1,
                  onSelected: (_) => setState(() => _statusFilter = 1),
                ),
                const SizedBox(width: 7),
                ChoiceChip(
                  label: Text('${s.late} ($lateCount)'),
                  selected: _statusFilter == 2,
                  onSelected: (_) => setState(() => _statusFilter = 2),
                ),
                const SizedBox(width: 7),
                ChoiceChip(
                  label: Text('${s.absent} ($absentCount)'),
                  selected: _statusFilter == 3,
                  onSelected: (_) => setState(() => _statusFilter = 3),
                ),
                const SizedBox(width: 7),
                ChoiceChip(
                  label: Text('${s.checkedOut} ($outCount)'),
                  selected: _statusFilter == 4,
                  onSelected: (_) => setState(() => _statusFilter = 4),
                ),
              ],
            ),
          ),

          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      allEntries.isEmpty ? s.noStudentsYet : s.noActivityYet,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 92),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, idx) {
                      final entry = filtered[idx];
                      final photoPath = entry.student.primaryPhotoPath;
                      final hasFile = photoPath != null && photoPath.isNotEmpty;
                      final inStr = entry.checkInTime != null ? timeFmt.format(entry.checkInTime!) : s.notRecorded;
                      final outStr = entry.checkOutTime != null ? timeFmt.format(entry.checkOutTime!) : s.notRecorded;
                      final srcIcon = entry.source == AttendanceSource.camera
                          ? Icons.videocam_outlined
                          : (entry.source == AttendanceSource.video
                              ? Icons.video_file_outlined
                              : Icons.edit_outlined);

                      return Card(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => _openManualEdit(entry, provider.selectedDateKey),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 22,
                                  backgroundColor: cs.primaryContainer,
                                  backgroundImage: hasFile ? ResizeImage(FileImage(File(photoPath)), width: 132) : null,
                                  child: !hasFile
                                      ? Text(
                                          entry.student.name.isNotEmpty ? entry.student.name[0] : '?',
                                          style: TextStyle(color: cs.primary, fontWeight: FontWeight.w700),
                                        )
                                      : null,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        entry.student.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                                      ),
                                      const SizedBox(height: 3),
                                      Wrap(
                                        spacing: 12,
                                        runSpacing: 2,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            '${s.checkInTime}: $inStr',
                                            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                                          ),
                                          Text(
                                            '${s.checkOutTime}: $outStr',
                                            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                                          ),
                                          if (entry.student.groupName.trim().isNotEmpty)
                                            Text(
                                              entry.student.groupName.trim(),
                                              style: TextStyle(fontSize: 12, color: cs.primary, fontWeight: FontWeight.w600),
                                            ),
                                          if (entry.lessonLabel.isNotEmpty)
                                            Text(
                                              entry.lessonLabel,
                                              style: TextStyle(fontSize: 12, color: cs.primary, fontWeight: FontWeight.w700),
                                            ),
                                          if (entry.status != AttendanceStatus.absent)
                                            Icon(srcIcon, size: 14, color: cs.onSurfaceVariant),
                                        ],
                                      ),
                                      if (entry.notes.isNotEmpty)
                                        Padding(
                                          padding: const EdgeInsets.only(top: 2),
                                          child: Text(
                                            entry.notes,
                                            style: TextStyle(fontSize: 11.5, color: cs.primary),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                StatusBadge(
                                  status: entry.status,
                                  checkedOut: entry.checkOutTime != null,
                                  compact: true,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

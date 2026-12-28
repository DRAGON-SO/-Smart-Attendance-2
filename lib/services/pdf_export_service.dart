import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/hijri.dart';
import '../models/models.dart';

class PdfExportService {
  static pw.Font? _cairoRegular;
  static pw.Font? _cairoBold;
  static pw.MemoryImage? _logo;

  static Future<void> _ensureFonts() async {
    if (_cairoRegular == null) {
      final data = await rootBundle.load('assets/fonts/IBMPlexSansArabic-Regular.ttf');
      _cairoRegular = pw.Font.ttf(data);
    }
    if (_cairoBold == null) {
      final data = await rootBundle.load('assets/fonts/IBMPlexSansArabic-Bold.ttf');
      _cairoBold = pw.Font.ttf(data);
    }
    if (_logo == null) {
      try {
        final data = await rootBundle.load('assets/logo.png');
        _logo = pw.MemoryImage(data.buffer.asUint8List());
      } catch (_) {
        _logo = null;
      }
    }
  }

  static Future<Uint8List> generateAttendanceReport({
    required List<StudentAttendanceEntry> entries,
    required String dateKey,
    required bool isArabic,
    required String institutionName,
    required String teacherName,
    required String className,
    String professionLabel = '',
    String subject = '',
    Uint8List? customLogoBytes,
  }) async {
    await _ensureFonts();
    final logoImage = customLogoBytes != null
        ? pw.MemoryImage(customLogoBytes)
        : _logo;

    final regular = _cairoRegular!;
    final bold = _cairoBold!;

    final total = entries.length;
    final presentCount = entries.where((e) => e.status == AttendanceStatus.present).length;
    final lateCount = entries.where((e) => e.status == AttendanceStatus.late).length;
    final absentCount = entries.where((e) => e.status == AttendanceStatus.absent).length;
    final checkedOutCount = entries.where((e) => e.checkOutTime != null).length;
    final rate = total > 0 ? (((presentCount + lateCount) / total) * 100).round() : 0;

    final dir = isArabic ? pw.TextDirection.rtl : pw.TextDirection.ltr;
    final timeFmt = DateFormat('hh:mm a');
    final generatedAt = DateFormat('yyyy-MM-dd  hh:mm a').format(DateTime.now());
    final reportDate = DateTime.tryParse(dateKey) ?? DateTime.now();
    final hijriText = HijriDate.fromGregorian(reportDate).format(isArabic);

    const primaryColor = PdfColor.fromInt(0xFF0F766E);
    const primarySoft = PdfColor.fromInt(0xFFE6F4F2);
    const borderColor = PdfColor.fromInt(0xFFD1DBE3);
    const textDark = PdfColor.fromInt(0xFF0F172A);
    const textMuted = PdfColor.fromInt(0xFF52606D);
    const rowStripe = PdfColor.fromInt(0xFFF8FAFC);

    const presentBg = PdfColor.fromInt(0xFFECFDF5);
    const presentFg = PdfColor.fromInt(0xFF047857);
    const lateBg = PdfColor.fromInt(0xFFFFFBEB);
    const lateFg = PdfColor.fromInt(0xFFB45309);
    const absentBg = PdfColor.fromInt(0xFFFEF2F2);
    const absentFg = PdfColor.fromInt(0xFFB91C1C);

    final pdf = pw.Document(
      title: isArabic ? 'سجل الحضور والغياب - $dateKey' : 'Attendance Report - $dateKey',
      author: teacherName.isNotEmpty ? teacherName : 'Smart Attendance',
    );

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        textDirection: dir,
        theme: pw.ThemeData.withFont(base: regular, bold: bold),
        header: (context) => pw.Directionality(
          textDirection: dir,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Container(
                padding: const pw.EdgeInsets.all(14),
                decoration: pw.BoxDecoration(
                  color: primaryColor,
                  borderRadius: pw.BorderRadius.circular(10),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    // Logo directly on the header: transparent PNG,
                    // no background box and no edges.
                    if (logoImage != null)
                      pw.Image(logoImage, height: 48),
                    pw.SizedBox(width: 10),
                    pw.Expanded(
                      child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          isArabic ? 'كشف الحضور والانصراف الرسمي' : 'Official Attendance Report',
                          softWrap: true,
                          style: pw.TextStyle(font: bold, fontSize: 16, color: PdfColors.white, lineSpacing: 2),
                        ),
                        if (institutionName.trim().isNotEmpty)
                          pw.Padding(
                            padding: const pw.EdgeInsets.only(top: 2),
                            child: pw.Text(
                              institutionName,
                              softWrap: true,
                              style: pw.TextStyle(font: regular, fontSize: 10.5, color: PdfColors.white, lineSpacing: 2),
                            ),
                          ),
                      ],
                      ),
                    ),
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: pw.BoxDecoration(
                        color: PdfColors.white,
                        borderRadius: pw.BorderRadius.circular(6),
                      ),
                      child: pw.Column(
                        children: [
                          pw.Text(
                            dateKey,
                            style: pw.TextStyle(font: bold, fontSize: 11, color: primaryColor),
                          ),
                          pw.Text(
                            hijriText,
                            style: pw.TextStyle(font: regular, fontSize: 9.5, color: primaryColor),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 10),
              if (context.pageNumber == 1) ...[
                // Metadata row
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: pw.BoxDecoration(
                    color: primarySoft,
                    borderRadius: pw.BorderRadius.circular(8),
                    border: pw.Border.all(color: borderColor, width: 0.7),
                  ),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      _metaItem(
                        isArabic ? 'المعلم / المشرف' : 'Teacher / Supervisor',
                        teacherName.trim().isNotEmpty ? teacherName : '—',
                        bold,
                        regular,
                        textDark,
                        textMuted,
                      ),
                      _metaItem(
                        isArabic ? 'الصف / الشعبة' : 'Class / Section',
                        className.trim().isNotEmpty ? className : '—',
                        bold,
                        regular,
                        textDark,
                        textMuted,
                      ),
                      if (professionLabel.trim().isNotEmpty)
                        _metaItem(
                          isArabic ? 'المهنة' : 'Profession',
                          professionLabel,
                          bold,
                          regular,
                          textDark,
                          textMuted,
                        ),
                      if (subject.trim().isNotEmpty)
                        _metaItem(
                          isArabic ? 'المادة' : 'Subject',
                          subject,
                          bold,
                          regular,
                          textDark,
                          textMuted,
                        ),
                      _metaItem(
                        isArabic ? 'نسبة الحضور' : 'Attendance Rate',
                        '$rate%',
                        bold,
                        regular,
                        primaryColor,
                        textMuted,
                      ),
                    ],
                  ),
                ),
                pw.SizedBox(height: 10),
                // KPI summary strip
                pw.Row(
                  children: [
                    _kpiBox(isArabic ? 'الإجمالي' : 'Total', '$total', textDark, PdfColors.white, borderColor, bold, regular),
                    pw.SizedBox(width: 6),
                    _kpiBox(isArabic ? 'حاضر' : 'Present', '$presentCount', presentFg, presentBg, borderColor, bold, regular),
                    pw.SizedBox(width: 6),
                    _kpiBox(isArabic ? 'متأخر' : 'Late', '$lateCount', lateFg, lateBg, borderColor, bold, regular),
                    pw.SizedBox(width: 6),
                    _kpiBox(isArabic ? 'غائب' : 'Absent', '$absentCount', absentFg, absentBg, borderColor, bold, regular),
                    pw.SizedBox(width: 6),
                    _kpiBox(isArabic ? 'منصرف' : 'Checked Out', '$checkedOutCount', primaryColor, primarySoft, borderColor, bold, regular),
                  ],
                ),
                pw.SizedBox(height: 12),
              ],
            ],
          ),
        ),
        footer: (context) => pw.Directionality(
          textDirection: dir,
          child: pw.Container(
            padding: const pw.EdgeInsets.only(top: 8),
            decoration: const pw.BoxDecoration(
              border: pw.Border(top: pw.BorderSide(color: borderColor, width: 0.7)),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Expanded(
                  child: pw.Text(
                    isArabic
                        ? 'تم الإنشاء بواسطة تطبيق حضور ذكي • $generatedAt'
                        : 'Generated by Smart Attendance • $generatedAt',
                    softWrap: true,
                    style: pw.TextStyle(font: regular, fontSize: 8.5, color: textMuted, lineSpacing: 2),
                  ),
                ),
                pw.SizedBox(width: 10),
                pw.Text(
                  isArabic
                      ? 'صفحة ${context.pageNumber} من ${context.pagesCount}'
                      : 'Page ${context.pageNumber} of ${context.pagesCount}',
                  style: pw.TextStyle(font: bold, fontSize: 8.5, color: textMuted),
                ),
              ],
            ),
          ),
        ),
        build: (context) {
          final headers = isArabic
              ? ['ملاحظات', 'الطريقة', 'الانصراف', 'الحضور', 'الحالة', 'الفصل', 'الرقم', 'اسم الطالب', '#']
              : ['#', 'Student Name', 'ID', 'Class', 'Status', 'Check-in', 'Check-out', 'Method', 'Notes'];

          return [
            pw.Table(
              border: pw.TableBorder.all(color: borderColor, width: 0.6),
              columnWidths: isArabic
                  ? const {
                      0: pw.FlexColumnWidth(1.7),
                      1: pw.FlexColumnWidth(0.85),
                      2: pw.FlexColumnWidth(1.0),
                      3: pw.FlexColumnWidth(1.0),
                      4: pw.FlexColumnWidth(0.95),
                      5: pw.FlexColumnWidth(1.0),
                      6: pw.FlexColumnWidth(0.95),
                      7: pw.FlexColumnWidth(2.8),
                      8: pw.FlexColumnWidth(0.45),
                    }
                  : const {
                      0: pw.FlexColumnWidth(0.45),
                      1: pw.FlexColumnWidth(2.8),
                      2: pw.FlexColumnWidth(0.95),
                      3: pw.FlexColumnWidth(1.0),
                      4: pw.FlexColumnWidth(0.95),
                      5: pw.FlexColumnWidth(1.0),
                      6: pw.FlexColumnWidth(1.0),
                      7: pw.FlexColumnWidth(0.85),
                      8: pw.FlexColumnWidth(1.7),
                    },
              children: [
                // Header row
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: primarySoft),
                  children: headers
                      .map(
                        (h) => pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 7),
                          child: pw.Text(
                            h,
                            textAlign: pw.TextAlign.center,
                            softWrap: true,
                            style: pw.TextStyle(
                                font: bold,
                                fontSize: 9.5,
                                color: primaryColor,
                                lineSpacing: 2),
                          ),
                        ),
                      )
                      .toList(),
                ),
                // Data rows
                ...List.generate(entries.length, (index) {
                  final entry = entries[index];
                  final statusText = _statusText(entry.status, isArabic);
                  final statusColor = entry.status == AttendanceStatus.present
                      ? presentFg
                      : (entry.status == AttendanceStatus.late ? lateFg : absentFg);
                  final methodText = _sourceText(entry.source, isArabic);
                  final inTime = entry.checkInTime != null
                      ? (entry.lessonLabel.isNotEmpty
                          ? '${timeFmt.format(entry.checkInTime!)}\n${entry.lessonLabel}'
                          : timeFmt.format(entry.checkInTime!))
                      : '—';
                  final outTime = entry.checkOutTime != null ? timeFmt.format(entry.checkOutTime!) : '—';
                  final code = entry.student.studentCode.isNotEmpty ? entry.student.studentCode : '—';
                  final group = entry.student.groupName.trim().isNotEmpty
                      ? entry.student.groupName.trim()
                      : '—';
                  final notes = entry.notes.isNotEmpty ? entry.notes : '—';

                  final cells = isArabic
                      ? [
                          _cell(notes, regular, 8.5, textMuted),
                          _cell(entry.status == AttendanceStatus.absent ? '—' : methodText, regular, 8.5, textMuted),
                          _cell(outTime, regular, 8.5, textDark),
                          _cell(inTime, regular, 8.5, textDark),
                          _cell(statusText, bold, 9.0, statusColor),
                          _cell(group, regular, 8.5, textMuted),
                          _cell(code, regular, 8.5, textMuted),
                          _cell(entry.student.name, bold, 9.2, textDark, align: pw.TextAlign.right),
                          _cell('${index + 1}', regular, 8.5, textMuted),
                        ]
                      : [
                          _cell('${index + 1}', regular, 8.5, textMuted),
                          _cell(entry.student.name, bold, 9.2, textDark, align: pw.TextAlign.left),
                          _cell(code, regular, 8.5, textMuted),
                          _cell(group, regular, 8.5, textMuted),
                          _cell(statusText, bold, 9.0, statusColor),
                          _cell(inTime, regular, 8.5, textDark),
                          _cell(outTime, regular, 8.5, textDark),
                          _cell(entry.status == AttendanceStatus.absent ? '—' : methodText, regular, 8.5, textMuted),
                          _cell(notes, regular, 8.5, textMuted),
                        ];

                  return pw.TableRow(
                    decoration: pw.BoxDecoration(
                      color: index.isOdd ? rowStripe : PdfColors.white,
                    ),
                    children: cells,
                  );
                }),
              ],
            ),
            if (entries.isEmpty)
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(24),
                alignment: pw.Alignment.center,
                child: pw.Text(
                  isArabic ? 'لا يوجد طلاب مسجلون في السجل.' : 'No students enrolled in this report.',
                  style: pw.TextStyle(font: regular, fontSize: 11, color: textMuted),
                ),
              ),
            pw.SizedBox(height: 28),
            // Signatures block
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                _signatureBox(
                  isArabic ? 'توقيع المعلم / المشرف' : 'Teacher / Supervisor Signature',
                  regular,
                  bold,
                  borderColor,
                  textMuted,
                ),
                _signatureBox(
                  isArabic ? 'اعتماد الإدارة / الختم' : 'Administration Approval',
                  regular,
                  bold,
                  borderColor,
                  textMuted,
                ),
              ],
            ),
          ];
        },
      ),
    );

    return pdf.save();
  }

  static pw.Widget _metaItem(
    String label,
    String value,
    pw.Font bold,
    pw.Font regular,
    PdfColor valueColor,
    PdfColor labelColor,
  ) {
    return pw.Expanded(
      child: pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 4),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(label,
                softWrap: true,
                style: pw.TextStyle(
                    font: regular, fontSize: 8.5, color: labelColor, lineSpacing: 2)),
            pw.Text(value,
                softWrap: true,
                style: pw.TextStyle(
                    font: bold, fontSize: 10.5, color: valueColor, lineSpacing: 2)),
          ],
        ),
      ),
    );
  }

  static pw.Widget _kpiBox(
    String label,
    String count,
    PdfColor fg,
    PdfColor bg,
    PdfColor border,
    pw.Font bold,
    pw.Font regular,
  ) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: pw.BoxDecoration(
          color: bg,
          borderRadius: pw.BorderRadius.circular(8),
          border: pw.Border.all(color: border, width: 0.6),
        ),
        child: pw.Column(
          children: [
            pw.Text(count, style: pw.TextStyle(font: bold, fontSize: 15, color: fg)),
            pw.Text(label,
                textAlign: pw.TextAlign.center,
                softWrap: true,
                style: pw.TextStyle(font: regular, fontSize: 8.5, color: fg, lineSpacing: 2)),
          ],
        ),
      ),
    );
  }

  static pw.Widget _cell(
    String text,
    pw.Font font,
    double size,
    PdfColor color, {
    pw.TextAlign align = pw.TextAlign.center,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 6),
      child: pw.Text(
        text,
        textAlign: align,
        softWrap: true,
        style: pw.TextStyle(font: font, fontSize: size, color: color, lineSpacing: 2.5),
      ),
    );
  }

  static pw.Widget _signatureBox(
    String title,
    pw.Font regular,
    pw.Font bold,
    PdfColor borderColor,
    PdfColor textMuted,
  ) {
    return pw.Container(
      width: 210,
      padding: const pw.EdgeInsets.only(top: 6),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Text(title,
              textAlign: pw.TextAlign.center,
              softWrap: true,
              style: pw.TextStyle(font: bold, fontSize: 9.5, color: textMuted, lineSpacing: 2)),
          pw.SizedBox(height: 28),
          pw.Container(height: 0.8, color: borderColor),
        ],
      ),
    );
  }

  static String _statusText(AttendanceStatus status, bool isArabic) {
    switch (status) {
      case AttendanceStatus.present:
        return isArabic ? 'حاضر' : 'Present';
      case AttendanceStatus.late:
        return isArabic ? 'متأخر' : 'Late';
      case AttendanceStatus.absent:
        return isArabic ? 'غائب' : 'Absent';
    }
  }

  static String _sourceText(AttendanceSource source, bool isArabic) {
    switch (source) {
      case AttendanceSource.camera:
        return isArabic ? 'كاميرا' : 'Camera';
      case AttendanceSource.video:
        return isArabic ? 'فيديو' : 'Video';
      case AttendanceSource.manual:
        return isArabic ? 'يدوي' : 'Manual';
    }
  }
}

import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:flutter/services.dart' show MethodChannel, MissingPluginException, PlatformException;
import 'package:share_plus/share_plus.dart';

import '../core/hijri.dart';
import '../models/models.dart';

/// Excel (.xlsx) and image exports for the attendance register.
/// Sharing uses the Android share sheet, so the file can go to any app
/// the user chooses (Drive, WhatsApp, Muse, ...).
class ExportService {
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

  static Uint8List buildExcel({
    required List<StudentAttendanceEntry> entries,
    required String dateKey,
    required bool isArabic,
    required String institutionName,
    required String teacherName,
    required String professionLabel,
    required String subject,
    required String classLabel,
  }) {
    final date = DateTime.tryParse(dateKey) ?? DateTime.now();
    final hijri = HijriDate.fromGregorian(date).format(isArabic);
    final timeFmt = DateFormat('hh:mm a');

    final rows = <({List<String> cells, bool bold})>[];
    void row(List<String> cells, {bool bold = false}) =>
        rows.add((cells: cells, bold: bold));

    row([isArabic ? 'سجل الحضور والغياب' : 'Attendance Register'], bold: true);
    if (institutionName.trim().isNotEmpty) row([institutionName]);
    row([
      isArabic ? 'التاريخ الميلادي' : 'Gregorian date',
      dateKey,
      isArabic ? 'التاريخ الهجري' : 'Hijri date',
      hijri,
    ]);
    row([
      isArabic ? 'الاسم' : 'Name',
      teacherName,
      isArabic ? 'المهنة' : 'Profession',
      professionLabel,
      isArabic ? 'المادة' : 'Subject',
      subject,
      isArabic ? 'الفصل' : 'Class',
      classLabel,
    ]);
    row(const []);

    final headers = isArabic
        ? ['#', 'اسم الطالب', 'الرقم', 'الفصل', 'الحالة', 'الحضور', 'الحصة', 'الانصراف', 'الطريقة', 'ملاحظات']
        : ['#', 'Student Name', 'ID', 'Class', 'Status', 'Check-in', 'Lesson', 'Check-out', 'Method', 'Notes'];
    row(headers, bold: true);

    for (var i = 0; i < entries.length; i++) {
      final e = entries[i];
      row([
        '${i + 1}',
        e.student.name,
        e.student.studentCode,
        e.student.groupName,
        _statusText(e.status, isArabic),
        e.checkInTime != null ? timeFmt.format(e.checkInTime!) : '',
        e.lessonLabel,
        e.checkOutTime != null ? timeFmt.format(e.checkOutTime!) : '',
        e.status == AttendanceStatus.absent
            ? ''
            : _sourceText(e.source, isArabic),
        e.notes,
      ]);
    }

    final present =
        entries.where((e) => e.status == AttendanceStatus.present).length;
    final late =
        entries.where((e) => e.status == AttendanceStatus.late).length;
    final absent =
        entries.where((e) => e.status == AttendanceStatus.absent).length;
    row(const []);
    row([
      isArabic ? 'الإجمالي' : 'Total',
      '${entries.length}',
      isArabic ? 'حاضر' : 'Present',
      '$present',
      isArabic ? 'متأخر' : 'Late',
      '$late',
      isArabic ? 'غائب' : 'Absent',
      '$absent',
    ], bold: true);

    return _buildXlsx(
      sheetName: isArabic ? 'سجل الحضور' : 'Attendance',
      rows: rows,
      columnWidths: const [6, 40, 17, 19, 15, 16, 18, 16, 15, 40],
      rtl: isArabic,
    );
  }

  /// Minimal XLSX writer (inline strings, one bold style) so the export
  /// needs no extra spreadsheet dependency.
  static Uint8List _buildXlsx({
    required String sheetName,
    required List<({List<String> cells, bool bold})> rows,
    required List<double> columnWidths,
    required bool rtl,
  }) {
    String esc(String v) => v
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;');
    String colName(int i) {
      var n = i + 1;
      var s = '';
      while (n > 0) {
        final r = (n - 1) % 26;
        s = String.fromCharCode(65 + r) + s;
        n = (n - 1) ~/ 26;
      }
      return s;
    }

    final sheet = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write(
          '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">')
      ..write(
          '<sheetViews><sheetView workbookViewId="0" rightToLeft="${rtl ? 1 : 0}"/></sheetViews>')
      ..write('<cols>');
    for (var i = 0; i < columnWidths.length; i++) {
      sheet.write(
          '<col min="${i + 1}" max="${i + 1}" width="${columnWidths[i]}" customWidth="1"/>');
    }
    sheet.write('</cols><sheetData>');
    for (var r = 0; r < rows.length; r++) {
      // Row height grows with wrapped content so no letters are eaten.
      var lines = 1;
      for (var c = 0; c < rows[r].cells.length; c++) {
        final w = c < columnWidths.length ? columnWidths[c] : 15.0;
        final len = rows[r].cells[c].length;
        final need = (len / (w * 0.92)).ceil();
        if (need > lines) lines = need;
      }
      final ht = lines > 1 ? ' ht="${(lines * 15).clamp(15, 105)}" customHeight="1"' : '';
      sheet.write('<row r="${r + 1}"$ht>');
      final cells = rows[r].cells;
      for (var c = 0; c < cells.length; c++) {
        final style = rows[r].bold ? ' s="1"' : '';
        sheet.write(
            '<c r="${colName(c)}${r + 1}" t="inlineStr"$style><is><t xml:space="preserve">${esc(cells[c])}</t></is></c>');
      }
      sheet.write('</row>');
    }
    sheet.write('</sheetData></worksheet>');

    const contentTypes = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '</Types>';
    const rels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>';
    final workbook = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets><sheet name="${esc(sheetName)}" sheetId="1" r:id="rId1"/></sheets></workbook>';
    const workbookRels =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
        '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
        '</Relationships>';
    const styles = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font>'
        '<font><b/><sz val="11"/><name val="Calibri"/></font></fonts>'
        '<fills count="2"><fill><patternFill patternType="none"/></fill>'
        '<fill><patternFill patternType="gray125"/></fill></fills>'
        '<borders count="1"><border/></borders>'
        '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
        '<cellXfs count="2">'
        '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0" applyAlignment="1">'
        '<alignment wrapText="1" vertical="center"/></xf>'
        '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1" applyAlignment="1">'
        '<alignment wrapText="1" vertical="center"/></xf></cellXfs>'
        '</styleSheet>';

    final archive = Archive()
      ..addFile(ArchiveFile.string('[Content_Types].xml', contentTypes))
      ..addFile(ArchiveFile.string('_rels/.rels', rels))
      ..addFile(ArchiveFile.string('xl/workbook.xml', workbook))
      ..addFile(ArchiveFile.string('xl/_rels/workbook.xml.rels', workbookRels))
      ..addFile(ArchiveFile.string('xl/worksheets/sheet1.xml', sheet.toString()))
      ..addFile(ArchiveFile.string('xl/styles.xml', styles));
    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  static Future<void> shareExcel({
    required List<StudentAttendanceEntry> entries,
    required String dateKey,
    required bool isArabic,
    required String institutionName,
    required String teacherName,
    required String professionLabel,
    required String subject,
    required String classLabel,
  }) async {
    final bytes = buildExcel(
      entries: entries,
      dateKey: dateKey,
      isArabic: isArabic,
      institutionName: institutionName,
      teacherName: teacherName,
      professionLabel: professionLabel,
      subject: subject,
      classLabel: classLabel,
    );
    final tempDir = await getTemporaryDirectory();
    final fileName = 'attendance_$dateKey.xlsx';
    final file = File(p.join(tempDir.path, fileName));
    await file.writeAsBytes(bytes, flush: true);
    await Share.shareXFiles(
      [
        XFile(file.path,
            mimeType:
                'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')
      ],
      subject: fileName,
    );
  }

  /// Renders the PDF report pages to PNG images and shares them.
  static Future<void> shareReportImages({
    required Uint8List pdfBytes,
    required String dateKey,
  }) async {
    final tempDir = await getTemporaryDirectory();
    final files = <XFile>[];
    var page = 0;
    await for (final raster in Printing.raster(pdfBytes, dpi: 200)) {
      page++;
      final png = await raster.toPng();
      final fileName = 'attendance_${dateKey}_p$page.png';
      final file = File(p.join(tempDir.path, fileName));
      await file.writeAsBytes(png, flush: true);
      files.add(XFile(file.path, mimeType: 'image/png'));
    }
    if (files.isEmpty) return;
    await Share.shareXFiles(files, subject: 'attendance_$dateKey');
  }

  /// The register is sent from the user's own mail app by his own tap to
  /// his own Muse email (entered by him, saved in Settings) — nothing is
  /// sent silently in the background, and no address is hardcoded.
  static const MethodChannel _mediaChannel =
      MethodChannel('com.smartattendance/media');

  /// Opens the user's mail app DIRECTLY (no share sheet, no app
  /// chooser) with a ready message to Muse, the PDF register attached,
  /// and a blank line for his instruction. Returns false when no mail
  /// app could be opened, so the caller can tell the user clearly
  /// instead of showing a generic share list.
  static Future<bool> sendPdfToMuse({
    required String museEmail,
    required Uint8List pdfBytes,
    required String dateKey,
    required bool isArabic,
    required String classLabel,
    String lessonLabel = '',
    String teacherName = '',
  }) async {
    final date = DateTime.tryParse(dateKey) ?? DateTime.now();
    final hijri = HijriDate.fromGregorian(date).format(isArabic);
    final fileName = 'attendance_$dateKey.pdf';
    final tempDir = await getTemporaryDirectory();
    final file = File(p.join(tempDir.path, fileName));
    await file.writeAsBytes(pdfBytes, flush: true);

    final lessonPart = lessonLabel.trim().isEmpty ? '' : ' • ${lessonLabel.trim()}';
    final subject = isArabic
        ? 'سجل الحضور والغياب — $classLabel$lessonPart — $dateKey'
        : 'Attendance register — $classLabel$lessonPart — $dateKey';
    final body = isArabic
        ? 'السلام عليكم Muse،\n\n'
            'أرفق لك سجل الحضور والغياب:\n'
            '• الفصل: $classLabel\n'
            '${lessonLabel.trim().isEmpty ? '' : '• الحصة: ${lessonLabel.trim()}\n'}'
            '• التاريخ الميلادي: $dateKey\n'
            '• التاريخ الهجري: $hijri\n'
            '${teacherName.trim().isEmpty ? '' : '• المعلم: ${teacherName.trim()}\n'}'
            '\nأمري لك:\n'
            '(اكتب هنا ما تريد أن يقوم به Muse بهذا السجل)\n'
        : 'Hello Muse,\n\n'
            'Attached is the attendance register:\n'
            '• Class: $classLabel\n'
            '${lessonLabel.trim().isEmpty ? '' : '• Lesson: ${lessonLabel.trim()}\n'}'
            '• Gregorian date: $dateKey\n'
            '• Hijri date: $hijri\n'
            '${teacherName.trim().isEmpty ? '' : '• Teacher: ${teacherName.trim()}\n'}'
            '\nMy instruction:\n'
            '(Write here what you want Muse to do with this register)\n';

    try {
      final ok = await _mediaChannel.invokeMethod<bool>(
        'sendEmailWithAttachment',
        {
          'to': museEmail,
          'subject': subject,
          'body': body,
          'filePath': file.path,
          'mimeType': 'application/pdf',
        },
      );
      return ok == true;
    } on PlatformException {
      // No mail app on the device, or it refused to open.
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

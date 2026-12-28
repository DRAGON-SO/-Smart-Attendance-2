import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import '../services/database_service.dart';
import '../services/face_recognition_service.dart';
import '../services/student_transfer_service.dart';

class AppProvider extends ChangeNotifier {
  final DatabaseService _db = DatabaseService.instance;
  final FaceRecognitionService faceService = FaceRecognitionService.instance;

  bool _isLoading = true;
  bool get isLoading => _isLoading;

  // Settings
  String _languageCode = 'ar';
  ThemeMode _themeMode = ThemeMode.light;
  String _institutionName = '';
  String _teacherName = '';
  String _className = '';
  String _profession = 'teacher'; // teacher | manager | deputy
  String _subject = '';
  String? _schoolLogoPath; // custom school logo (PNG/JPG) chosen in Settings
  String _museEmail = ''; // user's own Muse email, entered by him
  List<TimetableEntry> _timetable = [];
  Set<String> _selectedClasses = {}; // empty = all classes
  int _lateCutoffHour = 8;
  int _lateCutoffMinute = 15;
  double _matchThreshold = 0.62;
  double _videoIntervalSeconds = 1.0;

  // Data
  List<Student> _students = [];
  String _selectedDateKey = DateFormat('yyyy-MM-dd').format(DateTime.now());
  Map<int, AttendanceRecord> _recordsByStudentId = {};
  Map<int, AttendanceRecord> _todayRecordsByStudentId = {};

  // Getters
  String get languageCode => _languageCode;
  bool get isArabic => _languageCode == 'ar';
  ThemeMode get themeMode => _themeMode;
  String get institutionName => _institutionName;
  String get teacherName => _teacherName;
  String get className => _className;
  String get profession => _profession;
  String get subject => _subject;
  String? get schoolLogoPath => _schoolLogoPath;
  String get museEmail => _museEmail;
  List<TimetableEntry> get timetable => List.unmodifiable(_timetable);
  Set<String> get selectedClasses => Set.unmodifiable(_selectedClasses);

  /// Distinct class/section names taken from students' group names.
  List<String> get classNames {
    final names = _students
        .map((s) => s.groupName.trim())
        .where((g) => g.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    return names;
  }

  bool get hasUnclassifiedStudents =>
      _students.any((s) => s.groupName.trim().isEmpty);

  /// Students in the currently selected classes (all when none selected).
  /// The special value '' selects students without a class.
  List<Student> get visibleStudents {
    if (_selectedClasses.isEmpty) return _students;
    return _students
        .where((s) => _selectedClasses.contains(s.groupName.trim()))
        .toList();
  }

  String get selectedClassesLabel {
    if (_selectedClasses.isEmpty) return '';
    final names = _selectedClasses.map((c) => c.isEmpty ? '—' : c).toList()
      ..sort();
    return names.join('، ');
  }

  List<TimetableEntry> get todayLessons {
    final wd = DateTime.now().weekday;
    final list = _timetable.where((e) => e.weekday == wd).toList()
      ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
    return list;
  }
  TimeOfDay get lateCutoffTime => TimeOfDay(hour: _lateCutoffHour, minute: _lateCutoffMinute);
  double get matchThreshold => _matchThreshold;
  double get videoIntervalSeconds => _videoIntervalSeconds;

  List<Student> get students => _students;
  String get selectedDateKey => _selectedDateKey;
  String get todayKey => DateFormat('yyyy-MM-dd').format(DateTime.now());

  int get totalEmbeddingsCount =>
      visibleStudents.fold<int>(0, (sum, s) => sum + s.photos.length);

  List<StudentAttendanceEntry> get selectedEntries => visibleStudents
      .map((s) => StudentAttendanceEntry(
            student: s,
            record: s.id != null ? _recordsByStudentId[s.id!] : null,
          ))
      .toList();

  List<StudentAttendanceEntry> get todayEntries => visibleStudents
      .map((s) => StudentAttendanceEntry(
            student: s,
            record: s.id != null ? _todayRecordsByStudentId[s.id!] : null,
          ))
      .toList();

  List<StudentAttendanceEntry> get recentTodayActivity {
    final active = todayEntries
        .where((e) => e.checkInTime != null || e.checkOutTime != null)
        .toList();
    active.sort((a, b) {
      final tA = a.checkOutTime ?? a.checkInTime ?? DateTime(2000);
      final tB = b.checkOutTime ?? b.checkInTime ?? DateTime(2000);
      return tB.compareTo(tA);
    });
    return active.take(8).toList();
  }

  Future<void> init() async {
    _isLoading = true;
    notifyListeners();

    await _loadSettings();
    await _reloadStudents();
    await _reloadTodayRecords();
    await _reloadSelectedDateRecords();

    // Initialize ML model asynchronously so UI starts immediately
    faceService.initialize().then((_) => notifyListeners());

    _isLoading = false;
    notifyListeners();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _languageCode = prefs.getString('language_code') ?? 'ar';
    final themeStr = prefs.getString('theme_mode') ?? 'light';
    _themeMode = switch (themeStr) {
      'dark' => ThemeMode.dark,
      'system' => ThemeMode.system,
      _ => ThemeMode.light,
    };
    _institutionName = prefs.getString('institution_name') ?? '';
    _teacherName = prefs.getString('teacher_name') ?? '';
    _className = prefs.getString('class_name') ?? '';
    _profession = prefs.getString('profession') ?? 'teacher';
    _subject = prefs.getString('subject') ?? '';
    _museEmail = prefs.getString('muse_email') ?? '';
    final logoPath = prefs.getString('school_logo_path');
    _schoolLogoPath =
        (logoPath != null && File(logoPath).existsSync()) ? logoPath : null;
    _selectedClasses =
        (prefs.getStringList('selected_classes') ?? const []).toSet();
    final ttRaw = prefs.getString('timetable_json');
    if (ttRaw != null && ttRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(ttRaw) as List<dynamic>;
        _timetable = decoded
            .map((e) => TimetableEntry.fromMap(
                Map<String, dynamic>.from(e as Map)))
            .toList();
      } catch (_) {
        _timetable = [];
      }
    }
    _lateCutoffHour = prefs.getInt('late_cutoff_hour') ?? 8;
    _lateCutoffMinute = prefs.getInt('late_cutoff_minute') ?? 15;
    _matchThreshold = prefs.getDouble('match_threshold') ?? 0.62;
    _videoIntervalSeconds = prefs.getDouble('video_interval_seconds') ?? 1.0;
  }

  Future<void> setLanguage(String code) async {
    _languageCode = code;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('language_code', code);
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    final prefs = await SharedPreferences.getInstance();
    final str = switch (mode) {
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
      ThemeMode.light => 'light',
    };
    await prefs.setString('theme_mode', str);
    notifyListeners();
  }

  Future<void> updateProfile({
    required String institutionName,
    required String teacherName,
    required String className,
    String? profession,
    String? subject,
  }) async {
    _institutionName = institutionName.trim();
    _teacherName = teacherName.trim();
    _className = className.trim();
    if (profession != null) _profession = profession.trim();
    if (subject != null) _subject = subject.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('institution_name', _institutionName);
    await prefs.setString('teacher_name', _teacherName);
    await prefs.setString('class_name', _className);
    await prefs.setString('profession', _profession);
    await prefs.setString('subject', _subject);
    notifyListeners();
  }


  static bool isValidEmail(String value) {
    final v = value.trim();
    return RegExp(r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$')
        .hasMatch(v);
  }

  /// Saves the user's own Muse email. Returns false if the format is
  /// invalid (nothing is saved then). Empty clears it.
  Future<bool> setMuseEmail(String value) async {
    final v = value.trim();
    if (v.isNotEmpty && !isValidEmail(v)) return false;
    _museEmail = v;
    final prefs = await SharedPreferences.getInstance();
    if (v.isEmpty) {
      await prefs.remove('muse_email');
    } else {
      await prefs.setString('muse_email', v);
    }
    notifyListeners();
    return true;
  }

  Future<void> setSelectedClasses(Set<String> classes) async {
    _selectedClasses = {...classes};
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
        'selected_classes', _selectedClasses.toList());
    notifyListeners();
  }

  Future<void> toggleSelectedClass(String className) async {
    final next = {..._selectedClasses};
    if (!next.remove(className)) next.add(className);
    await setSelectedClasses(next);
  }

  Future<void> _saveTimetable() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'timetable_json',
      jsonEncode(_timetable.map((e) => e.toMap()).toList()),
    );
    notifyListeners();
  }

  Future<void> addTimetableEntry(TimetableEntry entry) async {
    _timetable = [..._timetable, entry];
    await _saveTimetable();
  }

  Future<void> deleteTimetableEntry(String id) async {
    _timetable = _timetable.where((e) => e.id != id).toList();
    await _saveTimetable();
  }

  Future<void> updateTimetableEntry(TimetableEntry entry) async {
    _timetable = [
      for (final e in _timetable) e.id == entry.id ? entry : e,
    ];
    await _saveTimetable();
  }

  /// Lessons of a weekday in start-time order.
  List<TimetableEntry> lessonsForWeekday(int weekday) =>
      _timetable.where((e) => e.weekday == weekday).toList()
        ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));

  /// Effective lesson number: explicit period, else order that day.
  int periodOf(TimetableEntry entry) {
    if (entry.period > 0) return entry.period;
    final day = lessonsForWeekday(entry.weekday);
    final idx = day.indexWhere((e) => e.id == entry.id);
    return idx >= 0 ? idx + 1 : 1;
  }

  /// The timetable lesson running at [time] (with a small grace window
  /// before it starts / after it ends, since recording often happens at
  /// the lesson edges), plus its lesson number. Null outside lessons.
  ({TimetableEntry entry, int period})? lessonAt(DateTime time) {
    final minutes = time.hour * 60 + time.minute;
    for (final e in lessonsForWeekday(time.weekday)) {
      if (minutes >= e.startMinutes - 10 && minutes <= e.endMinutes + 10) {
        return (entry: e, period: periodOf(e));
      }
    }
    return null;
  }

  /// Stamp text stored on a record, e.g. «الحصة 3 • 09:15» / 'Lesson 3 • 09:15'.
  String lessonStamp(DateTime time) {
    final lesson = lessonAt(time);
    final clock = DateFormat('hh:mm a').format(time);
    if (lesson == null) return clock;
    final name = isArabic ? 'الحصة ${lesson.period}' : 'Lesson ${lesson.period}';
    return '$name • $clock';
  }

  int? lessonPeriodAt(DateTime time) => lessonAt(time)?.period;

  /// Copies a user-picked PNG/JPG logo into app storage so it survives
  /// gallery changes, and remembers it for reports.
  Future<void> setSchoolLogo(String pickedPath) async {
    final appDir = await getApplicationDocumentsDirectory();
    var ext = p.extension(pickedPath).toLowerCase();
    if (ext != '.png' && ext != '.jpg' && ext != '.jpeg') ext = '.png';
    final dest = p.join(appDir.path, 'school_logo$ext');
    // Remove a previous logo with a different extension.
    for (final e in ['.png', '.jpg', '.jpeg']) {
      final old = File(p.join(appDir.path, 'school_logo$e'));
      if (old.path != dest && await old.exists()) {
        try {
          await old.delete();
        } catch (_) {}
      }
    }
    await File(pickedPath).copy(dest);
    _schoolLogoPath = dest;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('school_logo_path', dest);
    notifyListeners();
  }

  Future<void> clearSchoolLogo() async {
    final path = _schoolLogoPath;
    _schoolLogoPath = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('school_logo_path');
    if (path != null) {
      try {
        await File(path).delete();
      } catch (_) {}
    }
    notifyListeners();
  }

  /// Custom logo bytes for reports, or null to use the bundled logo.
  Future<Uint8List?> schoolLogoBytes() async {
    final path = _schoolLogoPath;
    if (path == null) return null;
    try {
      return await File(path).readAsBytes();
    } catch (_) {
      return null;
    }
  }

  Future<void> setLateCutoffTime(TimeOfDay time) async {
    _lateCutoffHour = time.hour;
    _lateCutoffMinute = time.minute;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('late_cutoff_hour', time.hour);
    await prefs.setInt('late_cutoff_minute', time.minute);
    notifyListeners();
  }

  Future<void> setMatchThreshold(double value) async {
    _matchThreshold = value.clamp(0.45, 0.85);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('match_threshold', _matchThreshold);
    notifyListeners();
  }

  Future<void> setVideoIntervalSeconds(double value) async {
    _videoIntervalSeconds = value.clamp(0.5, 4.0);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('video_interval_seconds', _videoIntervalSeconds);
    notifyListeners();
  }

  Future<List<ArchiveDay>> archiveDays() => _db.getArchiveDays();

  /// Opens an archived day in the register (view / export / send again).
  Future<void> openArchiveDay(ArchiveDay day) async {
    if (day.groupName.trim().isNotEmpty) {
      await setSelectedClasses({day.groupName.trim()});
    } else {
      await setSelectedClasses({});
    }
    await selectDate(day.dateKey);
  }

  Future<void> selectDate(String dateKey) async {
    _selectedDateKey = dateKey;
    await _reloadSelectedDateRecords();
    notifyListeners();
  }

  Future<void> _reloadStudents() async {
    _students = await _db.getAllStudents();
  }

  Future<void> _reloadTodayRecords() async {
    final rows = await _db.getRecordsForDate(todayKey);
    _todayRecordsByStudentId = {for (final r in rows) r.studentId: r};
  }

  Future<void> _reloadSelectedDateRecords() async {
    final rows = await _db.getRecordsForDate(_selectedDateKey);
    _recordsByStudentId = {for (final r in rows) r.studentId: r};
  }

  Future<String> _persistStudentPhotoFile(String tempPath) async {
    final appDir = await getApplicationDocumentsDirectory();
    final photosDir = Directory(p.join(appDir.path, 'student_photos'));
    if (!await photosDir.exists()) {
      await photosDir.create(recursive: true);
    }
    final ext = p.extension(tempPath).isNotEmpty ? p.extension(tempPath) : '.jpg';
    final destPath = p.join(
      photosDir.path,
      'stu_${DateTime.now().microsecondsSinceEpoch}$ext',
    );
    await File(tempPath).copy(destPath);
    return destPath;
  }

  Future<Student> addStudent({
    required String name,
    String studentCode = '',
    String groupName = '',
    String? tempPhotoPath,
    List<double>? embedding,
  }) async {
    String? savedPath;
    if (tempPhotoPath != null && tempPhotoPath.isNotEmpty) {
      savedPath = await _persistStudentPhotoFile(tempPhotoPath);
    }

    final student = Student(
      name: name.trim(),
      studentCode: studentCode.trim(),
      groupName: groupName.trim(),
      primaryPhotoPath: savedPath,
    );
    final studentId = await _db.insertStudent(student);

    if (savedPath != null && embedding != null && embedding.isNotEmpty) {
      await _db.insertStudentPhoto(
        StudentPhoto(
          studentId: studentId,
          imagePath: savedPath,
          embedding: embedding,
          createdAt: DateTime.now(),
        ),
      );
    }

    await _reloadStudents();
    notifyListeners();
    return _students.firstWhere((s) => s.id == studentId);
  }


  /// Exports the currently visible students (names, photos, face
  /// embeddings, class) as a transfer package another teacher can import.
  Future<Uint8List> exportStudentsPackage() =>
      StudentTransferService.buildPackage(visibleStudents);

  /// Imports a transfer package: loads names, photos and embeddings so
  /// students are recognised immediately. Duplicates (same code, or same
  /// name+class) are skipped. Returns (added, skipped).
  Future<({int added, int skipped})> importStudentsPackage(
      Uint8List bytes) async {
    final package = StudentTransferService.parsePackage(bytes);
    final incoming = package.students;
    final compatible = package.embeddingsCompatible;
    var added = 0;
    var skipped = 0;
    final existingCodes = _students
        .map((s) => s.studentCode.trim())
        .where((c) => c.isNotEmpty)
        .toSet();
    final existingKeys = _students
        .map((s) => '${s.name.trim()}|${s.groupName.trim()}')
        .toSet();

    for (final student in incoming) {
      final duplicate = (student.studentCode.isNotEmpty &&
              existingCodes.contains(student.studentCode)) ||
          existingKeys.contains('${student.name}|${student.groupName}');
      if (duplicate) {
        skipped++;
        continue;
      }
      String? primaryPath;
      final savedPhotos =
          <({String path, List<double> embedding})>[];
      for (final photo in student.photos) {
        final appDir = await getApplicationDocumentsDirectory();
        final photosDir = Directory(p.join(appDir.path, 'student_photos'));
        if (!await photosDir.exists()) {
          await photosDir.create(recursive: true);
        }
        final dest = p.join(
          photosDir.path,
          'stu_${DateTime.now().microsecondsSinceEpoch}_${savedPhotos.length}${photo.extension}',
        );
        await File(dest).writeAsBytes(photo.photoBytes, flush: true);
        primaryPath ??= dest;
        var embedding = photo.embedding;
        if (!compatible && embedding.isNotEmpty) {
          // Foreign/old embedding: re-extract from the photo with this
          // app's model+alignment instead of trusting it blindly.
          final faces = await faceService.extractFacesFromFile(
            dest,
            largestOnly: true,
          );
          embedding = faces.isNotEmpty ? faces.first.embedding : const [];
        }
        savedPhotos.add((path: dest, embedding: embedding));
      }
      final studentId = await _db.insertStudent(Student(
        name: student.name,
        studentCode: student.studentCode,
        groupName: student.groupName,
        primaryPhotoPath: primaryPath,
      ));
      for (final photo in savedPhotos) {
        if (photo.embedding.isEmpty) continue;
        await _db.insertStudentPhoto(StudentPhoto(
          studentId: studentId,
          imagePath: photo.path,
          embedding: photo.embedding,
          createdAt: DateTime.now(),
        ));
      }
      existingKeys.add('${student.name}|${student.groupName}');
      if (student.studentCode.isNotEmpty) {
        existingCodes.add(student.studentCode);
      }
      added++;
    }
    await _reloadStudents();
    notifyListeners();
    return (added: added, skipped: skipped);
  }

  Future<void> updateStudentInfo(Student student) async {
    await _db.updateStudent(student);
    await _reloadStudents();
    notifyListeners();
  }

  Future<bool> addPhotoToStudent({
    required int studentId,
    required String tempPhotoPath,
    required List<double> embedding,
  }) async {
    final savedPath = await _persistStudentPhotoFile(tempPhotoPath);
    await _db.insertStudentPhoto(
      StudentPhoto(
        studentId: studentId,
        imagePath: savedPath,
        embedding: embedding,
        createdAt: DateTime.now(),
      ),
    );
    await _reloadStudents();
    notifyListeners();
    return true;
  }

  Future<void> deletePhotoFromStudent(StudentPhoto photo) async {
    await _db.deleteStudentPhoto(photo);
    await _reloadStudents();
    notifyListeners();
  }

  Future<void> deleteStudent(int studentId) async {
    await _db.deleteStudent(studentId);
    await _reloadStudents();
    await _reloadTodayRecords();
    await _reloadSelectedDateRecords();
    notifyListeners();
  }

  Future<void> bulkSaveImportedStudents(
    List<DraftImportedStudent> drafts, {
    String? groupName,
  }) async {
    for (final draft in drafts) {
      final cleanName = draft.name.trim();
      if (cleanName.isEmpty) continue;
      await addStudent(
        name: cleanName,
        studentCode: draft.studentCode.trim(),
        groupName: (groupName != null && groupName.trim().isNotEmpty)
            ? groupName.trim()
            : _className,
        tempPhotoPath: draft.photoPath,
        embedding: draft.embedding,
      );
    }
  }

  /// Automatically logs Check-in or Check-out for today when a face is recognized.
  /// Returns the resulting [AttendanceRecord] and whether it was a new change.
  Future<({AttendanceRecord record, bool isNewEvent})> logRecognizedStudent({
    required Student student,
    required ScanActionMode mode,
    required AttendanceSource source,
    required double confidence,
    DateTime? eventTime,
  }) async {
    final now = eventTime ?? DateTime.now();
    final dateKey = todayKey;
    final existing = await _db.getRecordForStudentDate(student.id!, dateKey);

    AttendanceRecord updated;
    bool isNewEvent = false;

    if (mode == ScanActionMode.checkIn) {
      if (existing != null && existing.checkInTime != null) {
        updated = existing;
      } else {
        final isLate = _isAfterCutoff(now);
        updated = (existing ?? AttendanceRecord(studentId: student.id!, dateKey: dateKey)).copyWith(
          status: isLate ? AttendanceStatus.late : AttendanceStatus.present,
          checkInTime: now,
          source: source,
          confidence: confidence,
          lessonPeriod: lessonPeriodAt(now),
          lessonLabel: lessonStamp(now),
        );
        await _db.upsertAttendanceRecord(updated);
        isNewEvent = true;
      }
    } else {
      // Check-out mode
      if (existing != null && existing.checkOutTime != null) {
        updated = existing;
      } else {
        final status = existing?.isPresentOrLate == true
            ? existing!.status
            : (_isAfterCutoff(now) ? AttendanceStatus.late : AttendanceStatus.present);
        updated = (existing ?? AttendanceRecord(studentId: student.id!, dateKey: dateKey)).copyWith(
          status: status,
          checkInTime: existing?.checkInTime ?? now,
          checkOutTime: now,
          source: existing?.source ?? source,
          confidence: confidence,
          lessonPeriod: existing?.lessonPeriod ?? lessonPeriodAt(now),
          lessonLabel: (existing?.lessonLabel.isNotEmpty ?? false)
              ? existing!.lessonLabel
              : lessonStamp(now),
        );
        await _db.upsertAttendanceRecord(updated);
        isNewEvent = true;
      }
    }

    if (isNewEvent) {
      await _reloadTodayRecords();
      if (_selectedDateKey == dateKey) {
        await _reloadSelectedDateRecords();
      }
      notifyListeners();
    }

    return (record: updated, isNewEvent: isNewEvent);
  }

  Future<void> saveManualAttendance(AttendanceRecord record) async {
    var toSave = record;
    final stampTime = record.checkInTime;
    if (toSave.lessonLabel.isEmpty &&
        stampTime != null &&
        record.dateKey == todayKey) {
      toSave = toSave.copyWith(
        lessonPeriod: lessonPeriodAt(stampTime),
        lessonLabel: lessonStamp(stampTime),
      );
    }
    await _db.upsertAttendanceRecord(toSave);
    if (record.dateKey == todayKey) {
      await _reloadTodayRecords();
    }
    if (record.dateKey == _selectedDateKey) {
      await _reloadSelectedDateRecords();
    }
    notifyListeners();
  }

  Future<void> clearTodayRecords() async {
    await _db.clearRecordsForDate(todayKey);
    await _reloadTodayRecords();
    if (_selectedDateKey == todayKey) {
      await _reloadSelectedDateRecords();
    }
    notifyListeners();
  }

  Future<void> clearAllData() async {
    await _db.clearAllData();
    await _reloadStudents();
    await _reloadTodayRecords();
    await _reloadSelectedDateRecords();
    notifyListeners();
  }

  bool _isAfterCutoff(DateTime time) {
    final minutesNow = time.hour * 60 + time.minute;
    final cutoffMinutes = _lateCutoffHour * 60 + _lateCutoffMinute;
    return minutesNow > cutoffMinutes;
  }
}

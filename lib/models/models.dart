import 'dart:convert';
import 'dart:ui';

enum AttendanceStatus {
  present,
  late,
  absent;

  String get dbValue => name;

  static AttendanceStatus fromDb(String? v) {
    return AttendanceStatus.values.firstWhere(
      (e) => e.name == v,
      orElse: () => AttendanceStatus.absent,
    );
  }
}

enum AttendanceSource {
  camera,
  video,
  manual;

  String get dbValue => name;

  static AttendanceSource fromDb(String? v) {
    return AttendanceSource.values.firstWhere(
      (e) => e.name == v,
      orElse: () => AttendanceSource.manual,
    );
  }
}

enum ScanActionMode { checkIn, checkOut }

class StudentPhoto {
  final int? id;
  final int studentId;
  final String imagePath;
  final List<double> embedding;
  final DateTime createdAt;

  StudentPhoto({
    this.id,
    required this.studentId,
    required this.imagePath,
    required this.embedding,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'student_id': studentId,
        'image_path': imagePath,
        'embedding_json': jsonEncode(embedding),
        'created_at': createdAt.toIso8601String(),
      };

  factory StudentPhoto.fromMap(Map<String, dynamic> map) {
    final raw = map['embedding_json'] as String? ?? '[]';
    final List<dynamic> decoded = jsonDecode(raw);
    return StudentPhoto(
      id: map['id'] as int?,
      studentId: map['student_id'] as int,
      imagePath: map['image_path'] as String,
      embedding: decoded.map((e) => (e as num).toDouble()).toList(),
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ?? DateTime.now(),
    );
  }
}

class Student {
  final int? id;
  final String name;
  final String studentCode;
  final String groupName;
  final String? primaryPhotoPath;
  final DateTime createdAt;
  final List<StudentPhoto> photos;

  Student({
    this.id,
    required this.name,
    this.studentCode = '',
    this.groupName = '',
    this.primaryPhotoPath,
    DateTime? createdAt,
    this.photos = const [],
  }) : createdAt = createdAt ?? DateTime.now();

  bool get hasFaceData => photos.isNotEmpty;

  Student copyWith({
    int? id,
    String? name,
    String? studentCode,
    String? groupName,
    String? primaryPhotoPath,
    DateTime? createdAt,
    List<StudentPhoto>? photos,
  }) {
    return Student(
      id: id ?? this.id,
      name: name ?? this.name,
      studentCode: studentCode ?? this.studentCode,
      groupName: groupName ?? this.groupName,
      primaryPhotoPath: primaryPhotoPath ?? this.primaryPhotoPath,
      createdAt: createdAt ?? this.createdAt,
      photos: photos ?? this.photos,
    );
  }

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'student_code': studentCode,
        'group_name': groupName,
        'primary_photo_path': primaryPhotoPath,
        'created_at': createdAt.toIso8601String(),
      };

  factory Student.fromMap(Map<String, dynamic> map, {List<StudentPhoto> photos = const []}) {
    return Student(
      id: map['id'] as int?,
      name: map['name'] as String,
      studentCode: (map['student_code'] as String?) ?? '',
      groupName: (map['group_name'] as String?) ?? '',
      primaryPhotoPath: map['primary_photo_path'] as String?,
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ?? DateTime.now(),
      photos: photos,
    );
  }
}

class AttendanceRecord {
  final int? id;
  final int studentId;
  final String dateKey; // yyyy-MM-dd
  final AttendanceStatus status;
  final DateTime? checkInTime;
  final DateTime? checkOutTime;
  final AttendanceSource source;
  final double? confidence;
  final String notes;

  /// Timetable lesson this record was taken in (رقم الحصة), if known.
  final int? lessonPeriod;

  /// Human label stamped at recording time, e.g. «الحصة 3 • 09:15».
  final String lessonLabel;

  AttendanceRecord({
    this.id,
    required this.studentId,
    required this.dateKey,
    this.status = AttendanceStatus.absent,
    this.checkInTime,
    this.checkOutTime,
    this.source = AttendanceSource.manual,
    this.confidence,
    this.notes = '',
    this.lessonPeriod,
    this.lessonLabel = '',
  });

  bool get isCheckedOut => checkOutTime != null;
  bool get isPresentOrLate => status == AttendanceStatus.present || status == AttendanceStatus.late;

  AttendanceRecord copyWith({
    int? id,
    int? studentId,
    String? dateKey,
    AttendanceStatus? status,
    DateTime? checkInTime,
    bool clearCheckIn = false,
    DateTime? checkOutTime,
    bool clearCheckOut = false,
    AttendanceSource? source,
    double? confidence,
    String? notes,
    int? lessonPeriod,
    String? lessonLabel,
  }) {
    return AttendanceRecord(
      id: id ?? this.id,
      studentId: studentId ?? this.studentId,
      dateKey: dateKey ?? this.dateKey,
      status: status ?? this.status,
      checkInTime: clearCheckIn ? null : (checkInTime ?? this.checkInTime),
      checkOutTime: clearCheckOut ? null : (checkOutTime ?? this.checkOutTime),
      source: source ?? this.source,
      confidence: confidence ?? this.confidence,
      notes: notes ?? this.notes,
      lessonPeriod: lessonPeriod ?? this.lessonPeriod,
      lessonLabel: lessonLabel ?? this.lessonLabel,
    );
  }

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'student_id': studentId,
        'date_key': dateKey,
        'status': status.dbValue,
        'check_in_time': checkInTime?.toIso8601String(),
        'check_out_time': checkOutTime?.toIso8601String(),
        'source': source.dbValue,
        'confidence': confidence,
        'notes': notes,
        'lesson_period': lessonPeriod,
        'lesson_label': lessonLabel,
      };

  factory AttendanceRecord.fromMap(Map<String, dynamic> map) {
    return AttendanceRecord(
      id: map['id'] as int?,
      studentId: map['student_id'] as int,
      dateKey: map['date_key'] as String,
      status: AttendanceStatus.fromDb(map['status'] as String?),
      checkInTime: map['check_in_time'] != null
          ? DateTime.tryParse(map['check_in_time'] as String)
          : null,
      checkOutTime: map['check_out_time'] != null
          ? DateTime.tryParse(map['check_out_time'] as String)
          : null,
      source: AttendanceSource.fromDb(map['source'] as String?),
      confidence: (map['confidence'] as num?)?.toDouble(),
      notes: (map['notes'] as String?) ?? '',
      lessonPeriod: (map['lesson_period'] as num?)?.toInt(),
      lessonLabel: (map['lesson_label'] as String?) ?? '',
    );
  }
}

class StudentAttendanceEntry {
  final Student student;
  final AttendanceRecord? record;

  StudentAttendanceEntry({required this.student, this.record});

  AttendanceStatus get status => record?.status ?? AttendanceStatus.absent;
  DateTime? get checkInTime => record?.checkInTime;
  DateTime? get checkOutTime => record?.checkOutTime;
  AttendanceSource get source => record?.source ?? AttendanceSource.manual;
  double? get confidence => record?.confidence;
  String get notes => record?.notes ?? '';
  int? get lessonPeriod => record?.lessonPeriod;
  String get lessonLabel => record?.lessonLabel ?? '';
}

class DetectedFaceResult {
  final Rect boundingBox;
  final int? studentId;
  final String label;
  final double similarity;
  final bool isRecognized;

  DetectedFaceResult({
    required this.boundingBox,
    this.studentId,
    required this.label,
    required this.similarity,
    required this.isRecognized,
  });
}

class VideoMatchItem {
  final Student student;
  final double confidence;
  final int videoOffsetMs;
  final DateTime loggedAt;

  VideoMatchItem({
    required this.student,
    required this.confidence,
    required this.videoOffsetMs,
    required this.loggedAt,
  });
}

class DraftImportedStudent {
  String name;
  String studentCode;
  String? photoPath;
  List<double>? embedding;

  DraftImportedStudent({
    required this.name,
    this.studentCode = '',
    this.photoPath,
    this.embedding,
  });
}

/// One weekly timetable lesson (جدول الحصص).
class TimetableEntry {
  final String id;
  final int weekday; // DateTime.weekday: Mon=1 .. Sun=7
  final String className;
  final String subject;
  final int startMinutes; // minutes from midnight
  final int endMinutes;

  /// Lesson number in the school day (رقم الحصة). 0 = automatic:
  /// derived from this lesson's order among that weekday's lessons.
  final int period;

  const TimetableEntry({
    required this.id,
    required this.weekday,
    required this.className,
    this.subject = '',
    required this.startMinutes,
    required this.endMinutes,
    this.period = 0,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'weekday': weekday,
        'class_name': className,
        'subject': subject,
        'start': startMinutes,
        'end': endMinutes,
        'period': period,
      };

  factory TimetableEntry.fromMap(Map<String, dynamic> map) => TimetableEntry(
        id: map['id'] as String? ?? '',
        weekday: (map['weekday'] as num?)?.toInt() ?? 7,
        className: map['class_name'] as String? ?? '',
        subject: map['subject'] as String? ?? '',
        startMinutes: (map['start'] as num?)?.toInt() ?? 420,
        endMinutes: (map['end'] as num?)?.toInt() ?? 465,
        period: (map['period'] as num?)?.toInt() ?? 0,
      );
}

/// One archived recording day (per class/lesson), kept indefinitely —
/// records are never auto-deleted, so any past day can be reopened,
/// exported or sent again.
class ArchiveDay {
  final String dateKey;
  final String groupName;
  final String lessonLabel;
  final int? lessonPeriod;
  final int total;
  final int present;
  final int late;
  final int absent;

  const ArchiveDay({
    required this.dateKey,
    required this.groupName,
    required this.lessonLabel,
    this.lessonPeriod,
    required this.total,
    required this.present,
    required this.late,
    required this.absent,
  });
}

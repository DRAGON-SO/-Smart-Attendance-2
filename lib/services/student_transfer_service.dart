import 'dart:convert';
import 'dart:math' as math;
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

import '../models/models.dart';

/// One student inside a transfer package: identity, class, and every
/// enrolled photo with its face embedding, so the receiving teacher's
/// app recognises the student immediately with no re-enrollment.
/// Package-level metadata, including face-embedding compatibility.
class TransferPackage {
  final List<TransferStudent> students;
  final String modelId;
  final int embeddingDim;
  final int preprocessingVersion;
  final String appVersion;

  const TransferPackage({
    required this.students,
    required this.modelId,
    required this.embeddingDim,
    required this.preprocessingVersion,
    required this.appVersion,
  });

  bool get embeddingsCompatible =>
      modelId == StudentTransferService.modelId &&
      embeddingDim == StudentTransferService.embeddingDim &&
      preprocessingVersion ==
          StudentTransferService.preprocessingVersion;
}

class TransferStudent {
  final String name;
  final String studentCode;
  final String groupName;
  final List<({Uint8List photoBytes, String extension, List<double> embedding})>
      photos;

  const TransferStudent({
    required this.name,
    required this.studentCode,
    required this.groupName,
    required this.photos,
  });
}

/// Export/import of student data between teachers.
///
/// File format: a ZIP with a `.sastudents` extension containing
/// `manifest.json` (format marker, version, students with embeddings)
/// and `photos/` image files. The app recognises it directly.
///
/// WARNING: the file contains student photos and face embeddings —
/// share it carefully, only with a teacher who should have them.
class StudentTransferService {
  static const String fileExtension = 'sastudents';
  static const String _formatMarker = 'smart-attendance-students';
  static const int _formatVersion = 1;

  // Face-embedding compatibility identity of this app build.
  static const String modelId = 'mobilefacenet';
  static const int embeddingDim = 192;
  static const int preprocessingVersion = 2; // 5-point alignment
  static const String appVersion = '2.2.0+4';

  // Import safety limits (zip-bomb / corrupt-file protection).
  static const int maxPackageBytes = 50 * 1024 * 1024;
  static const int maxEntries = 5000;
  static const int maxUncompressedBytes = 100 * 1024 * 1024;
  static const int maxStudents = 2000;
  static const int maxPhotosPerStudent = 10;
  static const int maxPhotoBytes = 5 * 1024 * 1024;
  static const Set<String> allowedPhotoExtensions = {
    '.jpg', '.jpeg', '.png', '.webp',
  };

  static Future<Uint8List> buildPackage(List<Student> students) async {
    final archive = Archive();
    final manifestStudents = <Map<String, dynamic>>[];

    for (var i = 0; i < students.length; i++) {
      final student = students[i];
      final photos = <Map<String, dynamic>>[];
      for (var j = 0; j < student.photos.length; j++) {
        final photo = student.photos[j];
        final file = File(photo.imagePath);
        if (!await file.exists()) continue;
        final ext = p.extension(photo.imagePath).isNotEmpty
            ? p.extension(photo.imagePath)
            : '.jpg';
        final entryName = 'photos/s${i}_p$j$ext';
        archive.addFile(
          ArchiveFile.bytes(entryName, await file.readAsBytes()),
        );
        photos.add({
          'file': entryName,
          'embedding': photo.embedding,
        });
      }
      // Primary photo with no embedding row (display only).
      String? primaryFile;
      final primaryPath = student.primaryPhotoPath;
      if (photos.isEmpty &&
          primaryPath != null &&
          primaryPath.isNotEmpty &&
          await File(primaryPath).exists()) {
        final ext = p.extension(primaryPath).isNotEmpty
            ? p.extension(primaryPath)
            : '.jpg';
        primaryFile = 'photos/s${i}_primary$ext';
        archive.addFile(
          ArchiveFile.bytes(
              primaryFile, await File(primaryPath).readAsBytes()),
        );
      }
      manifestStudents.add({
        'name': student.name,
        'studentCode': student.studentCode,
        'groupName': student.groupName,
        'photos': photos,
        if (primaryFile != null) 'primaryPhoto': primaryFile,
      });
    }

    final manifest = {
      'format': _formatMarker,
      'version': _formatVersion,
      'modelId': modelId,
      'embeddingDim': embeddingDim,
      'preprocessingVersion': preprocessingVersion,
      'appVersion': appVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'students': manifestStudents,
    };
    archive.addFile(
      ArchiveFile.string('manifest.json', jsonEncode(manifest)),
    );
    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  /// Parses a package with strict validation and size/count limits;
  /// every corruption surfaces as one [FormatException], never a crash.
  static TransferPackage parsePackage(Uint8List bytes) {
    try {
      return _parsePackage(bytes);
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('corrupt student transfer file');
    }
  }

  static TransferPackage _parsePackage(Uint8List bytes) {
    if (bytes.length > maxPackageBytes) {
      throw const FormatException('package too large');
    }
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw const FormatException('not a student transfer file');
    }
    if (archive.files.length > maxEntries) {
      throw const FormatException('too many entries');
    }
    var uncompressed = 0;
    for (final entry in archive.files) {
      uncompressed += entry.size;
      if (uncompressed > maxUncompressedBytes) {
        throw const FormatException('uncompressed size too large');
      }
    }
    final manifestFile = archive.findFile('manifest.json');
    if (manifestFile == null) {
      throw const FormatException('missing manifest');
    }
    final decoded = jsonDecode(utf8.decode(manifestFile.content as List<int>));
    if (decoded is! Map) throw const FormatException('bad manifest');
    final manifest = Map<String, dynamic>.from(decoded);
    if (manifest['format'] != _formatMarker) {
      throw const FormatException('unknown format');
    }
    final version = manifest['version'];
    if (version is! num || version > _formatVersion) {
      throw const FormatException('unsupported format version');
    }
    final rawStudents = manifest['students'];
    if (rawStudents is! List) throw const FormatException('bad students');
    if (rawStudents.length > maxStudents) {
      throw const FormatException('too many students');
    }

    String strField(Map<String, dynamic> map, String key) {
      final value = map[key];
      if (value == null) return '';
      if (value is! String) throw FormatException('bad field $key');
      return value.trim();
    }

    ({Uint8List photoBytes, String extension, List<double> embedding})
        readPhoto(String entryName, List<double> embedding) {
      final ext = p.extension(entryName).toLowerCase();
      if (!allowedPhotoExtensions.contains(ext)) {
        throw const FormatException('photo extension not allowed');
      }
      final entry = archive.findFile(entryName);
      if (entry == null) throw const FormatException('missing photo');
      final content = entry.content as List<int>;
      if (content.isEmpty || content.length > maxPhotoBytes) {
        throw const FormatException('photo size out of range');
      }
      return (
        photoBytes: Uint8List.fromList(content),
        extension: ext,
        embedding: embedding,
      );
    }

    List<double> readEmbedding(Object? raw) {
      if (raw == null) return const [];
      if (raw is! List) throw const FormatException('bad embedding');
      if (raw.isEmpty) return const [];
      if (raw.length != embeddingDim) {
        throw const FormatException('embedding dimension mismatch');
      }
      final values = <double>[];
      var sumSq = 0.0;
      for (final e in raw) {
        if (e is! num) throw const FormatException('bad embedding value');
        final v = e.toDouble();
        if (!v.isFinite) throw const FormatException('non-finite embedding');
        values.add(v);
        sumSq += v * v;
      }
      final norm = math.sqrt(sumSq);
      if (norm < 0.5 || norm > 1.5) {
        throw const FormatException('embedding norm out of range');
      }
      return values;
    }

    final result = <TransferStudent>[];
    for (final raw in rawStudents) {
      if (raw is! Map) throw const FormatException('bad student entry');
      final map = Map<String, dynamic>.from(raw);
      final name = strField(map, 'name');
      if (name.isEmpty) continue;
      final rawPhotos = map['photos'] ?? const [];
      if (rawPhotos is! List) throw const FormatException('bad photos');
      if (rawPhotos.length > maxPhotosPerStudent) {
        throw const FormatException('too many photos per student');
      }
      final photos =
          <({Uint8List photoBytes, String extension, List<double> embedding})>[];
      for (final rawPhoto in rawPhotos) {
        if (rawPhoto is! Map) throw const FormatException('bad photo entry');
        final photoMap = Map<String, dynamic>.from(rawPhoto);
        final entryName = strField(photoMap, 'file');
        if (entryName.isEmpty) throw const FormatException('missing photo file');
        photos.add(readPhoto(entryName, readEmbedding(photoMap['embedding'])));
      }
      final primaryName = strField(map, 'primaryPhoto');
      if (photos.isEmpty && primaryName.isNotEmpty) {
        photos.add(readPhoto(primaryName, const []));
      }
      result.add(TransferStudent(
        name: name,
        studentCode: strField(map, 'studentCode'),
        groupName: strField(map, 'groupName'),
        photos: photos,
      ));
    }
    return TransferPackage(
      students: result,
      // Packages from before compatibility fields existed are treated
      // as incompatible: embeddings are re-extracted from photos.
      modelId: manifest['modelId'] as String? ?? '',
      embeddingDim: (manifest['embeddingDim'] as num?)?.toInt() ?? 0,
      preprocessingVersion:
          (manifest['preprocessingVersion'] as num?)?.toInt() ?? 0,
      appVersion: manifest['appVersion'] as String? ?? '',
    );
  }
}

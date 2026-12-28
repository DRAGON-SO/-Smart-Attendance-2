import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

import '../models/models.dart';

/// One student inside a transfer package: identity, class, and every
/// enrolled photo with its face embedding, so the receiving teacher's
/// app recognises the student immediately with no re-enrollment.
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
      'exportedAt': DateTime.now().toIso8601String(),
      'students': manifestStudents,
    };
    archive.addFile(
      ArchiveFile.string('manifest.json', jsonEncode(manifest)),
    );
    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  /// Parses a package; throws [FormatException] if it is not a student
  /// transfer file this app recognises.
  static List<TransferStudent> parsePackage(Uint8List bytes) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw const FormatException('not a student transfer file');
    }
    final manifestFile = archive.findFile('manifest.json');
    if (manifestFile == null) {
      throw const FormatException('missing manifest');
    }
    final manifest = jsonDecode(
      utf8.decode(manifestFile.content as List<int>),
    ) as Map<String, dynamic>;
    if (manifest['format'] != _formatMarker) {
      throw const FormatException('unknown format');
    }
    if ((manifest['version'] as num? ?? 0) > _formatVersion) {
      throw const FormatException('newer format version');
    }

    final result = <TransferStudent>[];
    for (final raw in (manifest['students'] as List? ?? const [])) {
      final map = Map<String, dynamic>.from(raw as Map);
      final name = (map['name'] as String? ?? '').trim();
      if (name.isEmpty) continue;
      final photos =
          <({Uint8List photoBytes, String extension, List<double> embedding})>[];
      for (final rawPhoto in (map['photos'] as List? ?? const [])) {
        final photoMap = Map<String, dynamic>.from(rawPhoto as Map);
        final entryName = photoMap['file'] as String? ?? '';
        final entry = archive.findFile(entryName);
        if (entry == null) continue;
        final embedding = (photoMap['embedding'] as List? ?? const [])
            .map((e) => (e as num).toDouble())
            .toList();
        photos.add((
          photoBytes: Uint8List.fromList(entry.content as List<int>),
          extension: p.extension(entryName).isNotEmpty
              ? p.extension(entryName)
              : '.jpg',
          embedding: embedding,
        ));
      }
      final primaryName = map['primaryPhoto'] as String?;
      if (photos.isEmpty && primaryName != null) {
        final entry = archive.findFile(primaryName);
        if (entry != null) {
          photos.add((
            photoBytes: Uint8List.fromList(entry.content as List<int>),
            extension: p.extension(primaryName).isNotEmpty
                ? p.extension(primaryName)
                : '.jpg',
            embedding: const [],
          ));
        }
      }
      result.add(TransferStudent(
        name: name,
        studentCode: (map['studentCode'] as String? ?? '').trim(),
        groupName: (map['groupName'] as String? ?? '').trim(),
        photos: photos,
      ));
    }
    return result;
  }
}

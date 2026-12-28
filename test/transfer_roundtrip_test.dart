import 'dart:io';
import 'package:smart_attendance/models/models.dart';
import 'package:smart_attendance/services/student_transfer_service.dart';
import 'package:flutter_test/flutter_test.dart';
void main() { test('transfer roundtrip', () async {
  final tmp = await Directory.systemTemp.createTemp();
  final photo = File('${tmp.path}/a.jpg');
  await photo.writeAsBytes([1,2,3,4,5]);
  final students = [Student(name:'طالب تجريبي', studentCode:'100', groupName:'2ب', primaryPhotoPath: photo.path,
    photos:[StudentPhoto(studentId:1, imagePath:photo.path, embedding:[0.1,0.2,0.3], createdAt:DateTime.now())])];
  final bytes = await StudentTransferService.buildPackage(students);
  final parsed = StudentTransferService.parsePackage(bytes);
  assert(parsed.length==1 && parsed.first.name=='طالب تجريبي' && parsed.first.groupName=='2ب');
  assert(parsed.first.photos.length==1 && parsed.first.photos.first.embedding.length==3);
  assert(parsed.first.photos.first.photoBytes.length==5);
  print('transfer roundtrip OK, package ${bytes.length} bytes');
  });
}

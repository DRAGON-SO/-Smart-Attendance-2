import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:camera/camera.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

import '../models/models.dart';

class FaceEmbeddingMatch {
  final Student student;
  final double similarity;

  /// True: auto-register tier. False: candidate tier (likely match,
  /// shown for manual confirmation, never auto-registered).
  final bool isAutoAccept;

  FaceEmbeddingMatch({
    required this.student,
    required this.similarity,
    this.isAutoAccept = true,
  });
}

class ExtractedFaceResult {
  final Rect boundingBox;
  final List<double> embedding;

  ExtractedFaceResult({required this.boundingBox, required this.embedding});
}

class FaceRecognitionService {
  FaceRecognitionService._();
  static final FaceRecognitionService instance = FaceRecognitionService._();

  FaceDetector? _detector;
  Interpreter? _interpreter;
  int _inputSize = 112;
  int _embeddingSize = 192;
  bool _isReady = false;
  String? _initError;

  bool get isReady => _isReady;
  String? get initError => _initError;
  int get inputSize => _inputSize;
  int get embeddingSize => _embeddingSize;

  Future<void> initialize() async {
    if (_isReady) return;
    try {
      _detector ??= FaceDetector(
        options: FaceDetectorOptions(
          // Accurate mode: steadier boxes/angles at classroom distance.
          // Frame cost is offset by the fast crop/embedding path below.
          performanceMode: FaceDetectorMode.accurate,
          enableContours: false,
          enableLandmarks: true,
          enableClassification: false,
          minFaceSize: 0.05,
        ),
      );

      final options = InterpreterOptions()..threads = 4;
      _interpreter = await Interpreter.fromAsset(
        'assets/models/mobilefacenet.tflite',
        options: options,
      );

      final inShape = _interpreter!.getInputTensor(0).shape;
      final outShape = _interpreter!.getOutputTensor(0).shape;
      if (inShape.length >= 3 && inShape[1] > 0) {
        _inputSize = inShape[1];
      }
      if (outShape.isNotEmpty && outShape.last > 0) {
        _embeddingSize = outShape.last;
      }

      _isReady = true;
      _initError = null;
    } catch (e) {
      _initError = e.toString();
      _isReady = false;
    }
  }

  /// Detects faces in a saved image file (used for student enrollment & video frames)
  /// and returns embeddings + bounding boxes in oriented image coordinates.
  Future<List<ExtractedFaceResult>> extractFacesFromFile(
    String imagePath, {
    bool largestOnly = false,
  }) async {
    await initialize();
    if (!_isReady || _detector == null || _interpreter == null) {
      return [];
    }

    final inputImage = InputImage.fromFilePath(imagePath);
    final faces = await _detector!.processImage(inputImage);
    if (faces.isEmpty) return [];

    final bytes = await File(imagePath).readAsBytes();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return [];
    final oriented = img.bakeOrientation(decoded);

    List<Face> selected = faces;
    if (largestOnly && faces.length > 1) {
      selected = [
        faces.reduce((a, b) {
          final areaA = a.boundingBox.width * a.boundingBox.height;
          final areaB = b.boundingBox.width * b.boundingBox.height;
          return areaA >= areaB ? a : b;
        }),
      ];
    }

    final List<ExtractedFaceResult> results = [];
    for (final face in selected) {
      // Enrollment quality gate (single-student photo): reject tiny or
      // strongly turned faces so stored embeddings stay clean.
      if (largestOnly) {
        final yaw = (face.headEulerAngleY ?? 0).abs();
        if (face.boundingBox.width < 64 || yaw > 38) continue;
      }
      final emb = _embeddingFromSampler(
        (x, y) => _sampleImage(oriented, x, y),
        face,
      );
      if (emb != null) {
        results.add(ExtractedFaceResult(boundingBox: face.boundingBox, embedding: emb));
      }
    }
    return results;
  }

  /// Detects and recognizes faces in a live CameraImage frame.
  /// Returns overlay results with bounding boxes in the *oriented* frame coordinate space.
  Future<({List<DetectedFaceResult> faces, Size orientedSize})> processCameraFrame({
    required CameraImage cameraImage,
    required CameraDescription camera,
    required List<Student> students,
    required double threshold,
    required String unknownLabel,
  }) async {
    await initialize();
    if (!_isReady || _detector == null || _interpreter == null) {
      return (faces: <DetectedFaceResult>[], orientedSize: Size.zero);
    }

    final rotation = _rotationFromSensor(camera.sensorOrientation);
    final nv21Bytes = _cameraImageToNv21(cameraImage);
    if (nv21Bytes == null) {
      return (faces: <DetectedFaceResult>[], orientedSize: Size.zero);
    }

    final inputImage = InputImage.fromBytes(
      bytes: nv21Bytes,
      metadata: InputImageMetadata(
        size: Size(cameraImage.width.toDouble(), cameraImage.height.toDouble()),
        rotation: rotation,
        format: InputImageFormat.nv21,
        bytesPerRow: cameraImage.width,
      ),
    );

    final detectedFaces = await _detector!.processImage(inputImage);
    final isQuarterTurn = camera.sensorOrientation == 90 || camera.sensorOrientation == 270;
    final orientedSize = Size(
      (isQuarterTurn ? cameraImage.height : cameraImage.width).toDouble(),
      (isQuarterTurn ? cameraImage.width : cameraImage.height).toDouble(),
    );

    if (detectedFaces.isEmpty) {
      return (faces: <DetectedFaceResult>[], orientedSize: orientedSize);
    }

    // Face-region sampling only: each aligned 112x112 output pixel is
    // mapped back through rotation/mirror into the NV21 frame. The full
    // frame is never converted to RGB (the old path's biggest cost).
    final sampler = _Nv21OrientedSampler(
      nv21: nv21Bytes,
      width: cameraImage.width,
      height: cameraImage.height,
      rotationDegrees: camera.sensorOrientation,
      mirrorHorizontal: camera.lensDirection == CameraLensDirection.front,
    );

    final results = <DetectedFaceResult>[];
    for (final face in detectedFaces) {
      final rawBox = face.boundingBox;
      // Quality gate: skip recognition (overlay still shows the face as
      // unknown) for tiny or strongly turned faces — embeddings from
      // those cause false matches. The next frame usually qualifies.
      final yaw = (face.headEulerAngleY ?? 0).abs();
      final roll = (face.headEulerAngleZ ?? 0).abs();
      if (rawBox.width < 48 || yaw > 42 || roll > 35) {
        results.add(
          DetectedFaceResult(
            boundingBox: rawBox,
            label: unknownLabel,
            similarity: 0.0,
            isRecognized: false,
          ),
        );
        continue;
      }
      // Compute embedding from oriented RGB crop
      final emb = _embeddingFromSampler(sampler.sample, face);
      if (emb == null) continue;

      final match = findBestMatch(emb, students, threshold: threshold);
      final isAuto = match != null && match.isAutoAccept;
      results.add(
        DetectedFaceResult(
          boundingBox: rawBox,
          studentId: isAuto ? match.student.id : null,
          // Candidate tier: show the likely name with '؟' but never
          // auto-register; the teacher confirms manually if needed.
          label: match == null
              ? unknownLabel
              : (isAuto ? match.student.name : '${match.student.name} ؟'),
          similarity: match?.similarity ?? 0.0,
          isRecognized: isAuto,
        ),
      );
    }

    return (faces: results, orientedSize: orientedSize);
  }

  /// Finds the best matching student using cosine similarity against all stored face embeddings.
  FaceEmbeddingMatch? findBestMatch(
    List<double> queryEmbedding,
    List<Student> students, {
    required double threshold,
  }) {
    if (queryEmbedding.isEmpty || students.isEmpty) return null;

    Student? bestStudent;
    double bestSim = -1.0;
    double secondSim = -1.0; // best similarity of any *other* student

    for (final student in students) {
      if (student.photos.isEmpty) continue;
      double studentBest = -1.0;
      for (final photo in student.photos) {
        if (photo.embedding.length != queryEmbedding.length) continue;
        final sim = cosineSimilarity(queryEmbedding, photo.embedding);
        if (sim > studentBest) studentBest = sim;
      }
      if (studentBest > bestSim) {
        secondSim = bestSim;
        bestSim = studentBest;
        bestStudent = student;
      } else if (studentBest > secondSim) {
        secondSim = studentBest;
      }
    }

    if (bestStudent == null) return null;
    // Two-tier decision:
    //  - Auto-register: >= threshold (default 0.62) AND margin >= 0.07
    //    over the runner-up student (or an overwhelming match).
    //  - Candidate: >= 0.50 but not auto — surfaced, never registered.
    //  - Below 0.50: unknown.
    final clearMargin =
        bestSim - secondSim >= 0.07 || bestSim >= threshold + 0.18;
    if (bestSim >= threshold && clearMargin) {
      return FaceEmbeddingMatch(student: bestStudent, similarity: bestSim);
    }
    if (bestSim >= 0.50) {
      return FaceEmbeddingMatch(
        student: bestStudent,
        similarity: bestSim,
        isAutoAccept: false,
      );
    }
    return null;
  }

  /// ArcFace 5-point template for a 112x112 aligned face:
  /// left eye, right eye, nose, left mouth corner, right mouth corner.
  static const _template112 = [
    [38.2946, 51.6963],
    [73.5318, 51.5014],
    [56.0252, 71.7366],
    [41.5493, 92.3655],
    [70.7299, 92.2041],
  ];

  /// Builds the model input by 5-point similarity alignment when ML Kit
  /// landmarks are available (same alignment for enrollment and live
  /// scan), else a square, undistorted crop around the face box.
  /// [sample] returns RGB (0-255) at oriented-image coordinates.
  List<double>? _embeddingFromSampler(
    (double, double, double) Function(double x, double y) sample,
    Face face,
  ) {
    final interpreter = _interpreter;
    if (interpreter == null) return null;
    final size = _inputSize;
    final scale = size / 112.0;

    // Source points in oriented coordinates, ordered like the template
    // (by image x, so camera mirroring cannot swap left/right).
    List<(double, double)>? src;
    final le = face.landmarks[FaceLandmarkType.leftEye]?.position;
    final re = face.landmarks[FaceLandmarkType.rightEye]?.position;
    final nose = face.landmarks[FaceLandmarkType.noseBase]?.position;
    final lm = face.landmarks[FaceLandmarkType.leftMouth]?.position;
    final rm = face.landmarks[FaceLandmarkType.rightMouth]?.position;
    if (le != null && re != null && nose != null && lm != null && rm != null) {
      final eyes = [le, re]..sort((a, b) => a.x.compareTo(b.x));
      final mouth = [lm, rm]..sort((a, b) => a.x.compareTo(b.x));
      src = [
        (eyes[0].x.toDouble(), eyes[0].y.toDouble()),
        (eyes[1].x.toDouble(), eyes[1].y.toDouble()),
        (nose.x.toDouble(), nose.y.toDouble()),
        (mouth[0].x.toDouble(), mouth[0].y.toDouble()),
        (mouth[1].x.toDouble(), mouth[1].y.toDouble()),
      ];
    }

    // Similarity transform dst = [a -b; b a] * src + [tx, ty],
    // least-squares over the 5 points. We need its inverse for warping.
    double ia, ib, itx, ity; // inverse: src = [ia -ib; ib ia] * dst + [itx, ity]
    if (src != null) {
      var msx = 0.0, msy = 0.0, mdx = 0.0, mdy = 0.0;
      for (var i = 0; i < 5; i++) {
        msx += src[i].$1;
        msy += src[i].$2;
        mdx += _template112[i][0] * scale;
        mdy += _template112[i][1] * scale;
      }
      msx /= 5; msy /= 5; mdx /= 5; mdy /= 5;
      var numA = 0.0, numB = 0.0, den = 0.0;
      for (var i = 0; i < 5; i++) {
        final sx = src[i].$1 - msx, sy = src[i].$2 - msy;
        final dx = _template112[i][0] * scale - mdx;
        final dy = _template112[i][1] * scale - mdy;
        numA += sx * dx + sy * dy;
        numB += sx * dy - sy * dx;
        den += sx * sx + sy * sy;
      }
      if (den < 1e-6) return null;
      final a = numA / den, b = numB / den;
      final det = a * a + b * b;
      if (det < 1e-9) return null;
      ia = a / det;
      ib = -b / det;
      // src = R^-1 * (dst - meanDst) + meanSrc
      itx = msx - (ia * mdx - ib * mdy);
      ity = msy - (ib * mdx + ia * mdy);
    } else {
      // Square crop fallback (never stretch a rectangle to a square).
      final box = face.boundingBox;
      if (box.width < 16 || box.height < 16) return null;
      final side = math.max(box.width, box.height) * 1.3;
      final cx = box.center.dx, cy = box.center.dy;
      ia = side / size;
      ib = 0;
      itx = cx - side / 2;
      ity = cy - side / 2;
    }

    final input = Float32List(size * size * 3);
    var i = 0;
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final sx = ia * x - ib * y + itx;
        final sy = ib * x + ia * y + ity;
        final (r, g, b) = sample(sx, sy);
        input[i++] = (r - 127.5) / 127.5;
        input[i++] = (g - 127.5) / 127.5;
        input[i++] = (b - 127.5) / 127.5;
      }
    }
    final output = Float32List(_embeddingSize);
    try {
      interpreter.run(input.buffer.asUint8List(), output.buffer.asUint8List());
    } catch (_) {
      final nestedInput = List.generate(
        1,
        (_) => List.generate(
          size,
          (y) => List.generate(size, (x) {
            final o = (y * size + x) * 3;
            return [input[o], input[o + 1], input[o + 2]];
          }),
        ),
      );
      final nestedOutput =
          List.generate(1, (_) => List<double>.filled(_embeddingSize, 0.0));
      interpreter.run(nestedInput, nestedOutput);
      return _l2Normalize(nestedOutput[0]);
    }
    return _l2Normalize(output.toList());
  }

  /// Bilinear RGB sample from a decoded image, clamped at the edges.
  (double, double, double) _sampleImage(img.Image image, double x, double y) {
    final cx = x.clamp(0.0, image.width - 1.001);
    final cy = y.clamp(0.0, image.height - 1.001);
    final x0 = cx.floor(), y0 = cy.floor();
    final fx = cx - x0, fy = cy - y0;
    double mix(num a, num b, num c, num d) =>
        (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy;
    final p00 = image.getPixel(x0, y0);
    final p10 = image.getPixel(x0 + 1, y0);
    final p01 = image.getPixel(x0, y0 + 1);
    final p11 = image.getPixel(x0 + 1, y0 + 1);
    return (
      mix(p00.r, p10.r, p01.r, p11.r),
      mix(p00.g, p10.g, p01.g, p11.g),
      mix(p00.b, p10.b, p01.b, p11.b),
    );
  }

  List<double> _l2Normalize(List<double> vec) {
    double sumSq = 0.0;
    for (final v in vec) {
      sumSq += v * v;
    }
    final norm = math.sqrt(sumSq);
    if (norm < 1e-10) return vec;
    return vec.map((v) => v / norm).toList();
  }

  double cosineSimilarity(List<double> a, List<double> b) {
    double dot = 0.0;
    double normA = 0.0;
    double normB = 0.0;
    for (int i = 0; i < a.length; i++) {
      dot += a[i] * b[i];
      normA += a[i] * a[i];
      normB += b[i] * b[i];
    }
    final denom = math.sqrt(normA) * math.sqrt(normB);
    if (denom < 1e-10) return 0.0;
    return (dot / denom).clamp(-1.0, 1.0);
  }

  InputImageRotation _rotationFromSensor(int degrees) {
    switch (degrees) {
      case 90:
        return InputImageRotation.rotation90deg;
      case 180:
        return InputImageRotation.rotation180deg;
      case 270:
        return InputImageRotation.rotation270deg;
      default:
        return InputImageRotation.rotation0deg;
    }
  }

  /// Converts Android CameraImage (either single-plane NV21 or 3-plane YUV_420_888)
  /// into tightly packed NV21 bytes compatible with ML Kit.
  Uint8List? _cameraImageToNv21(CameraImage image) {
    final width = image.width;
    final height = image.height;

    if (image.planes.length == 1) {
      return image.planes[0].bytes;
    }
    if (image.planes.length < 3) return null;

    final yPlane = image.planes[0];
    final uPlane = image.planes[1];
    final vPlane = image.planes[2];

    final nv21 = Uint8List(width * height + (width * height ~/ 2));
    int outIdx = 0;

    // Copy Y plane
    final yBytes = yPlane.bytes;
    final yRowStride = yPlane.bytesPerRow;
    final yPixelStride = yPlane.bytesPerPixel ?? 1;
    for (int y = 0; y < height; y++) {
      final rowStart = y * yRowStride;
      if (yPixelStride == 1) {
        nv21.setRange(outIdx, outIdx + width, yBytes, rowStart);
        outIdx += width;
      } else {
        for (int x = 0; x < width; x++) {
          nv21[outIdx++] = yBytes[rowStart + x * yPixelStride];
        }
      }
    }

    // Copy V & U interleaved (NV21 = VU)
    final uBytes = uPlane.bytes;
    final vBytes = vPlane.bytes;
    final uvWidth = width ~/ 2;
    final uvHeight = height ~/ 2;
    final uRowStride = uPlane.bytesPerRow;
    final vRowStride = vPlane.bytesPerRow;
    final uPixelStride = uPlane.bytesPerPixel ?? 1;
    final vPixelStride = vPlane.bytesPerPixel ?? 1;

    for (int y = 0; y < uvHeight; y++) {
      final uRow = y * uRowStride;
      final vRow = y * vRowStride;
      for (int x = 0; x < uvWidth; x++) {
        final vIdx = vRow + x * vPixelStride;
        final uIdx = uRow + x * uPixelStride;
        nv21[outIdx++] = vBytes[vIdx < vBytes.length ? vIdx : vBytes.length - 1];
        nv21[outIdx++] = uBytes[uIdx < uBytes.length ? uIdx : uBytes.length - 1];
      }
    }

    return nv21;
  }

  Future<void> dispose() async {
    await _detector?.close();
    _detector = null;
    _interpreter?.close();
    _interpreter = null;
    _isReady = false;
  }
}

/// Samples RGB at *oriented* coordinates directly from an NV21 frame,
/// inverting mirror + sensor rotation per sample. Only the aligned
/// 112x112 face region is ever converted — never the whole frame.
class _Nv21OrientedSampler {
  final Uint8List nv21;
  final int width; // sensor frame width
  final int height; // sensor frame height
  final int rotationDegrees;
  final bool mirrorHorizontal;

  const _Nv21OrientedSampler({
    required this.nv21,
    required this.width,
    required this.height,
    required this.rotationDegrees,
    required this.mirrorHorizontal,
  });

  int get _orientedWidth =>
      (rotationDegrees == 90 || rotationDegrees == 270) ? height : width;
  int get _orientedHeight =>
      (rotationDegrees == 90 || rotationDegrees == 270) ? width : height;

  (double, double, double) sample(double ox, double oy) {
    var x = ox.clamp(0.0, _orientedWidth - 1.001);
    final y = oy.clamp(0.0, _orientedHeight - 1.001);
    if (mirrorHorizontal) x = _orientedWidth - 1 - x;
    // Inverse of clockwise rotation (matches ML Kit oriented space).
    final (sx, sy) = switch (rotationDegrees) {
      90 => (y, height - 1 - x),
      180 => (width - 1 - x, height - 1 - y),
      270 => (width - 1 - y, x),
      _ => (x, y),
    };
    return _bilinearNv21(sx, sy);
  }

  (double, double, double) _pixel(int x, int y) {
    final cx = x.clamp(0, width - 1);
    final cy = y.clamp(0, height - 1);
    final yp = nv21[cy * width + cx] & 0xFF;
    final uvIdx = width * height + (cy >> 1) * width + (cx & ~1);
    final v = (nv21[uvIdx] & 0xFF) - 128;
    final u = (nv21[uvIdx + 1] & 0xFF) - 128;
    final r = yp + ((359 * v) >> 8);
    final g = yp - ((88 * u + 183 * v) >> 8);
    final b = yp + ((454 * u) >> 8);
    return (
      (r < 0 ? 0 : (r > 255 ? 255 : r)).toDouble(),
      (g < 0 ? 0 : (g > 255 ? 255 : g)).toDouble(),
      (b < 0 ? 0 : (b > 255 ? 255 : b)).toDouble(),
    );
  }

  (double, double, double) _bilinearNv21(double x, double y) {
    final cx = x.clamp(0.0, width - 1.001);
    final cy = y.clamp(0.0, height - 1.001);
    final x0 = cx.floor(), y0 = cy.floor();
    final fx = cx - x0, fy = cy - y0;
    final p00 = _pixel(x0, y0);
    final p10 = _pixel(x0 + 1, y0);
    final p01 = _pixel(x0, y0 + 1);
    final p11 = _pixel(x0 + 1, y0 + 1);
    double mix(double a, double b, double c, double d) =>
        (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy;
    return (
      mix(p00.$1, p10.$1, p01.$1, p11.$1),
      mix(p00.$2, p10.$2, p01.$2, p11.$2),
      mix(p00.$3, p10.$3, p01.$3, p11.$3),
    );
  }
}

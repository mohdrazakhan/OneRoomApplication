import 'dart:io' show File;
import 'dart:typed_data';
import 'package:flutter_image_compress/flutter_image_compress.dart';

/// Shared helper to compress HD images to <= 2 MB before uploading to Storage.
class ImageCompressor {
  static const int maxImageBytes = 2 * 1024 * 1024; // 2 MB

  /// Compresses [bytes] to JPEG if larger than [maxBytes] (default 2 MB).
  /// Preserves HD resolution (up to 1920px) whenever possible.
  static Future<Uint8List> compressBytesToMax2Mb(
    Uint8List bytes, {
    int maxBytes = maxImageBytes,
  }) async {
    if (bytes.length <= maxBytes) return bytes;

    const steps = <({int minWidth, int minHeight, int quality})>[
      (minWidth: 1920, minHeight: 1920, quality: 85),
      (minWidth: 1920, minHeight: 1920, quality: 72),
      (minWidth: 1920, minHeight: 1920, quality: 58),
      (minWidth: 1440, minHeight: 1440, quality: 55),
      (minWidth: 1280, minHeight: 1280, quality: 45),
      (minWidth: 1024, minHeight: 1024, quality: 35),
    ];

    Uint8List best = bytes;
    for (final step in steps) {
      final result = await FlutterImageCompress.compressWithList(
        best,
        minWidth: step.minWidth,
        minHeight: step.minHeight,
        quality: step.quality,
        format: CompressFormat.jpeg,
      );
      if (result.isNotEmpty && result.length < best.length) {
        best = result;
      }
      if (best.length <= maxBytes) {
        return best;
      }
    }

    if (best.length <= maxBytes) return best;
    throw Exception('Image could not be reduced below 2 MB.');
  }

  static Future<Uint8List> compressXFileToMax2Mb(
    XFile file, {
    int maxBytes = maxImageBytes,
  }) async {
    final bytes = await file.readAsBytes();
    return compressBytesToMax2Mb(bytes, maxBytes: maxBytes);
  }

  static Future<Uint8List> compressFileToMax2Mb(
    File file, {
    int maxBytes = maxImageBytes,
  }) async {
    final bytes = await file.readAsBytes();
    return compressBytesToMax2Mb(bytes, maxBytes: maxBytes);
  }
}

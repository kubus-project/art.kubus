import 'dart:typed_data';

import 'media_upload_optimizer.dart';
import 'media_upload_video_compression_result.dart';

class PlatformVideoUploadOptimizer {
  const PlatformVideoUploadOptimizer();

  bool get isSupported => false;

  Future<PlatformVideoCompressionResultDto?> optimize({
    required Uint8List bytes,
    required String fileName,
    required UploadCompressionPolicyDto policy,
    void Function(UploadCompressionProgressDto progress)? onProgress,
  }) async {
    return null;
  }
}

import 'dart:typed_data';

class PlatformVideoCompressionResultDto {
  final Uint8List bytes;
  final String fileName;
  final String contentType;

  const PlatformVideoCompressionResultDto({
    required this.bytes,
    required this.fileName,
    required this.contentType,
  });
}

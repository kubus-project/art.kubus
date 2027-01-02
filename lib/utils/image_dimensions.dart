import 'dart:typed_data';
import 'dart:ui' as ui;

/// Pixel dimensions read from the first decoded frame of an image.
class ImageDimensions {
  const ImageDimensions(this.width, this.height);

  final int width;
  final int height;

  double get aspectRatio => width / height;
}

/// Small ownership boundary that lets callers discard decoded pixels promptly.
abstract interface class ImageDimensionFrame {
  int get width;
  int get height;
  void dispose();
}

abstract interface class ImageDimensionCodec {
  Future<ImageDimensionFrame> getNextFrame();
  void dispose();
}

typedef ImageDimensionCodecFactory = Future<ImageDimensionCodec> Function(
    Uint8List bytes);

/// Reads dimensions without retaining a full decoded image.
Future<ImageDimensions?> readImageDimensions(
  Uint8List bytes, {
  ImageDimensionCodecFactory? codecFactory,
}) async {
  ImageDimensionCodec? codec;
  ImageDimensionFrame? frame;
  try {
    codec = await (codecFactory ?? _createImageDimensionCodec)(bytes);
    frame = await codec.getNextFrame();
    final width = frame.width;
    final height = frame.height;
    if (width < 1 || height < 1) return null;
    return ImageDimensions(width, height);
  } catch (_) {
    return null;
  } finally {
    try {
      frame?.dispose();
    } finally {
      codec?.dispose();
    }
  }
}

Future<ImageDimensionCodec> _createImageDimensionCodec(Uint8List bytes) async =>
    _FlutterImageDimensionCodec(await ui.instantiateImageCodec(bytes));

class _FlutterImageDimensionCodec implements ImageDimensionCodec {
  _FlutterImageDimensionCodec(this._codec);

  final ui.Codec _codec;

  @override
  Future<ImageDimensionFrame> getNextFrame() async =>
      _FlutterImageDimensionFrame((await _codec.getNextFrame()).image);

  @override
  void dispose() => _codec.dispose();
}

class _FlutterImageDimensionFrame implements ImageDimensionFrame {
  _FlutterImageDimensionFrame(this._image);

  final ui.Image _image;

  @override
  int get width => _image.width;

  @override
  int get height => _image.height;

  @override
  void dispose() => _image.dispose();
}

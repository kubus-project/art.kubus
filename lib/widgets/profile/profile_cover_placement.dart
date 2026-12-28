import 'dart:math' as math;
import 'dart:ui'
    show
        Codec,
        Image,
        ImageByteFormat,
        ImmutableBuffer,
        Offset,
        Size,
        TargetImageSize,
        instantiateImageCodecWithSize;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as image_lib;

import 'profile_opening_geometry.dart';

@immutable
class ProfileCoverPlacement {
  const ProfileCoverPlacement({required this.zoom, required this.focus});

  static const double minimumZoom = 1;
  static const double maximumZoom = 3;

  final double zoom;

  /// Normalized position through the part of the picture that can move.
  final Offset focus;

  factory ProfileCoverPlacement.initial(Size source) {
    final ratio = source.width / source.height;
    final y = ratio >= 1.5
        ? 0.35
        : ratio >= 0.9
            ? 0.4
            : 0.5;
    return ProfileCoverPlacement(zoom: minimumZoom, focus: Offset(0.5, y));
  }

  ProfileCoverPlacement withZoom(double value) => ProfileCoverPlacement(
        zoom: value.clamp(minimumZoom, maximumZoom).toDouble(),
        focus: focus,
      );

  /// [delta] is measured in the displayed view; both windows use the same
  /// normalized focus, even when their preview sizes differ.
  ProfileCoverPlacement movedBy(
    Offset delta, {
    required ProfileOpeningGeometry geometry,
    required Size source,
    required double displayScale,
  }) {
    final travel = geometry.travel(source: source, zoom: zoom);
    final scale = displayScale <= 0 ? 1 : displayScale;
    final x = travel.dx <= 0
        ? focus.dx
        : (focus.dx - delta.dx / (travel.dx * scale)).clamp(0.0, 1.0);
    final y = travel.dy <= 0
        ? focus.dy
        : (focus.dy - delta.dy / (travel.dy * scale)).clamp(0.0, 1.0);
    return ProfileCoverPlacement(
      zoom: zoom,
      focus: Offset(x.toDouble(), y.toDouble()),
    );
  }
}

@immutable
class ProfileCoverImageInfo {
  const ProfileCoverImageInfo({
    required this.sourceSize,
    required this.animated,
    required this.previewBytes,
  });

  final Size sourceSize;
  final bool animated;
  final Uint8List previewBytes;
}

@immutable
class ProfileCoverCropResult {
  const ProfileCoverCropResult({
    required this.bytes,
    required this.fileName,
    required this.masterRatio,
  });

  final Uint8List bytes;
  final String fileName;
  final double masterRatio;
}

/// Bounds cover decoding before cropping; pixel cropping runs off the UI isolate.
abstract final class ProfileCoverImageProcessor {
  // The 1920 px output at 3x zoom needs 5760 source px; cap the raster at 4096.
  static const int maximumDecodeSide = 4096;
  static const int maximumOutputWidth = 1920;

  static Future<ProfileCoverImageInfo> inspect({
    required Uint8List bytes,
  }) async {
    final result = await _decodeProfileCover(bytes);
    return ProfileCoverImageInfo(
      sourceSize: Size(result.width.toDouble(), result.height.toDouble()),
      animated: result.animated,
      previewBytes: result.previewBytes,
    );
  }

  static Future<ProfileCoverCropResult> crop({
    required Uint8List bytes,
    required String fileName,
    required Size sourceSize,
    required ProfileCoverPlacement placement,
    bool animated = false,
  }) async {
    if (animated) {
      final ratio = (sourceSize.width / sourceSize.height).clamp(
        ProfileOpeningGeometry.narrowestRatio,
        ProfileOpeningGeometry.widestRatio,
      );
      return ProfileCoverCropResult(
        bytes: bytes,
        fileName: fileName,
        masterRatio: ratio.toDouble(),
      );
    }
    final bounded = await _decodeProfileCover(bytes);
    final result = await compute(
      _cropProfileCover,
      _CoverCropRequest(
        bytes: bounded.previewBytes,
        fileName: fileName,
        zoom: placement.zoom,
        focusX: placement.focus.dx,
        focusY: placement.focus.dy,
      ),
    );
    return ProfileCoverCropResult(
      bytes: result.bytes,
      fileName: result.fileName,
      masterRatio: result.masterRatio,
    );
  }
}

Future<_CoverDecodeResult> _decodeProfileCover(Uint8List bytes) async {
  final buffer = await ImmutableBuffer.fromUint8List(bytes);
  Codec? codec;
  Image? firstFrame;
  try {
    // Not ImageDescriptor: the browser cannot tell its width and height.
    codec = await instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (width, height) {
        const longest = ProfileCoverImageProcessor.maximumDecodeSide;
        return width >= height
            ? TargetImageSize(width: math.min(width, longest))
            : TargetImageSize(height: math.min(height, longest));
      },
    );
    final frame = await codec.getNextFrame();
    firstFrame = frame.image;
    if (firstFrame.width < 1 || firstFrame.height < 1) {
      throw const FormatException('Unsupported cover picture');
    }
    final data = await firstFrame.toByteData(format: ImageByteFormat.png);
    if (data == null) {
      throw const FormatException('Unsupported cover picture');
    }
    return _CoverDecodeResult(
      width: firstFrame.width,
      height: firstFrame.height,
      animated: codec.frameCount > 1,
      previewBytes: Uint8List.fromList(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      ),
    );
  } finally {
    firstFrame?.dispose();
    codec?.dispose();
  }
}

_CoverCropResult _cropProfileCover(_CoverCropRequest request) {
  final decoded = image_lib.decodeImage(request.bytes, frame: 0);
  if (decoded == null || decoded.width < 1 || decoded.height < 1) {
    throw const FormatException('Unsupported cover picture');
  }
  final oriented = image_lib.bakeOrientation(decoded);
  final source = Size(oriented.width.toDouble(), oriented.height.toDouble());
  final geometry = ProfileOpeningGeometry.desktop(
    width: ProfileOpeningGeometry.maxPageWidth,
    coverRatio: source.width / source.height,
  );
  final sourceCrop = geometry.sourceCrop(
    source: source,
    zoom: request.zoom,
    focus: Offset(request.focusX, request.focusY),
  );

  var width = sourceCrop.width.floor();
  var height = (width / geometry.masterRatio).round();
  while (width > 1 && height > sourceCrop.height.floor()) {
    width--;
    height = (width / geometry.masterRatio).round();
  }
  width = math.min(width, oriented.width);
  height = math.min(height, oriented.height);
  if (width < 1 || height < 1) {
    throw const FormatException('Cover crop is empty');
  }

  final left = sourceCrop.left.round().clamp(0, oriented.width - width).toInt();
  final top = sourceCrop.top.round().clamp(0, oriented.height - height).toInt();
  var cropped = image_lib.copyCrop(
    oriented,
    x: left,
    y: top,
    width: width,
    height: height,
  );
  // Everything that was shown is kept; only then does it get smaller.
  if (cropped.width > ProfileCoverImageProcessor.maximumOutputWidth) {
    cropped = image_lib.copyResize(
      cropped,
      width: ProfileCoverImageProcessor.maximumOutputWidth,
      interpolation: image_lib.Interpolation.average,
    );
  }

  final extension = request.fileName.toLowerCase();
  final keepPng = extension.endsWith('.png') ||
      extension.endsWith('.webp') ||
      extension.endsWith('.gif') ||
      // The decoded picture always has the channel; a photograph never uses it
      // and would be many times heavier as PNG.
      (cropped.hasAlpha &&
          cropped.any((pixel) => pixel.a < pixel.maxChannelValue));
  final outputBytes = keepPng
      ? Uint8List.fromList(image_lib.encodePng(cropped, level: 6))
      : Uint8List.fromList(image_lib.encodeJpg(cropped, quality: 92));
  final stem = request.fileName.replaceFirst(RegExp(r'\.[^.]+$'), '');
  final outputName =
      '${stem.isEmpty ? 'cover' : stem}-cover.${keepPng ? 'png' : 'jpg'}';
  return _CoverCropResult(
    bytes: outputBytes,
    fileName: outputName,
    masterRatio: geometry.masterRatio,
  );
}

class _CoverCropRequest {
  const _CoverCropRequest({
    required this.bytes,
    required this.fileName,
    required this.zoom,
    required this.focusX,
    required this.focusY,
  });

  final Uint8List bytes;
  final String fileName;
  final double zoom;
  final double focusX;
  final double focusY;
}

class _CoverDecodeResult {
  const _CoverDecodeResult({
    required this.width,
    required this.height,
    required this.animated,
    required this.previewBytes,
  });

  final int width;
  final int height;
  final bool animated;
  final Uint8List previewBytes;
}

class _CoverCropResult {
  const _CoverCropResult({
    required this.bytes,
    required this.fileName,
    required this.masterRatio,
  });

  final Uint8List bytes;
  final String fileName;
  final double masterRatio;
}

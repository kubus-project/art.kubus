import 'dart:async';
import 'dart:typed_data';

import 'package:art_kubus/utils/image_dimensions.dart';
import 'package:flutter_test/flutter_test.dart';

class _Frame implements ImageDimensionFrame {
  _Frame(this.width, this.height);

  @override
  final int width;
  @override
  final int height;
  int releases = 0;

  @override
  void dispose() => releases++;
}

class _Codec implements ImageDimensionCodec {
  _Codec(this.readFrame);

  final Future<ImageDimensionFrame> Function() readFrame;
  int releases = 0;

  @override
  Future<ImageDimensionFrame> getNextFrame() => readFrame();

  @override
  void dispose() => releases++;
}

void main() {
  test('a successful dimension read releases its frame and codec', () async {
    final frame = _Frame(1200, 800);
    final codec = _Codec(() async => frame);

    final dimensions = await readImageDimensions(
      Uint8List(0),
      codecFactory: (_) async => codec,
    );

    expect(dimensions?.width, 1200);
    expect(dimensions?.height, 800);
    expect(frame.releases, 1);
    expect(codec.releases, 1);
  });

  test('dimensions release both frame and codec before size validation',
      () async {
    final frame = _Frame(400, 900);
    final codec = _Codec(() async => frame);

    final dimensions = await readImageDimensions(
      Uint8List(0),
      codecFactory: (_) async => codec,
    );
    final rejected =
        dimensions == null || dimensions.width < 512 || dimensions.height < 512;

    expect(rejected, isTrue);
    expect(frame.releases, 1);
    expect(codec.releases, 1);
  });

  test('a failed frame read still releases its codec', () async {
    final codec = _Codec(() => Future<ImageDimensionFrame>.error(
          StateError('frame read failed'),
        ));

    final dimensions = await readImageDimensions(
      Uint8List(0),
      codecFactory: (_) async => codec,
    );

    expect(dimensions, isNull);
    expect(codec.releases, 1);
  });

  test('a decode that finishes after its caller leaves releases both objects',
      () async {
    final frame = _Frame(1024, 768);
    final codec = _Codec(() async => frame);
    final createCodec = Completer<ImageDimensionCodec>();
    var callerMounted = true;
    var acceptedDimensions = false;
    final selecting = () async {
      final dimensions = await readImageDimensions(
        Uint8List(0),
        codecFactory: (_) => createCodec.future,
      );
      if (!callerMounted) return;
      acceptedDimensions = dimensions != null;
    }();

    callerMounted = false;
    createCodec.complete(codec);
    await selecting;

    expect(callerMounted, isFalse);
    expect(acceptedDimensions, isFalse);
    expect(frame.releases, 1);
    expect(codec.releases, 1);
  });

  test('a dimension read whose frame access fails still disposes its frame',
      () async {
    final frame = _Frame(800, 600);
    final codec = _Codec(() async {
      return _FrameThenFailWidth(frame);
    });

    final dimensions = await readImageDimensions(
      Uint8List(0),
      codecFactory: (_) async => codec,
    );

    expect(dimensions, isNull);
    expect(frame.releases, 1);
    expect(codec.releases, 1);
  });
}

class _FrameThenFailWidth implements ImageDimensionFrame {
  _FrameThenFailWidth(this.frame);

  final _Frame frame;

  @override
  int get width => throw StateError('width unavailable');

  @override
  int get height => frame.height;

  @override
  void dispose() => frame.dispose();
}

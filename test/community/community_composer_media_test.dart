import 'dart:async';
import 'dart:typed_data';

import 'package:art_kubus/community/community_composer_media.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

CommunityComposerPickedMedia _image(String name) =>
    CommunityComposerPickedMedia(
      file: XFile.fromData(
        Uint8List.fromList(<int>[1, 2, 3]),
        path: name,
        mimeType: 'image/jpeg',
      ),
      kind: CommunityComposerMediaKind.image,
      imageBytes: Uint8List.fromList(<int>[1, 2, 3]),
    );

CommunityComposerPickedMedia _video(String name) =>
    CommunityComposerPickedMedia(
      file: XFile.fromData(
        Uint8List.fromList(<int>[9, 9]),
        path: name,
        mimeType: 'video/mp4',
      ),
      kind: CommunityComposerMediaKind.video,
    );

class _HeldVideoFile extends XFile {
  _HeldVideoFile(this.readStarted, this.bytes)
      : super.fromData(
          Uint8List(0),
          name: 'held.mp4',
          mimeType: 'video/mp4',
        );

  final Completer<void> readStarted;
  final Completer<Uint8List> bytes;

  @override
  Future<Uint8List> readAsBytes() {
    if (!readStarted.isCompleted) readStarted.complete();
    return bytes.future;
  }
}

class _Picker extends ImagePickerPlatform {
  _Picker(this.files);
  final Future<List<XFile>> files;

  @override
  Future<List<XFile>> getMultiImageWithOptions({
    MultiImagePickerOptions options = const MultiImagePickerOptions(),
  }) =>
      files;

  @override
  Future<XFile?> getVideo({
    required ImageSource source,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    Duration? maxDuration,
  }) async =>
      _video('clip.mp4').file;
}

List<String> _names(CommunityComposerMediaController controller) =>
    controller.items.map((item) => item.name).toList();

void main() {
  group('choosing media for a post', () {
    final l10n = lookupAppLocalizations(const Locale('en'));

    Future<BuildContext> page(WidgetTester tester, _Picker picker) async {
      final before = ImagePickerPlatform.instance;
      ImagePickerPlatform.instance = picker;
      addTearDown(() => ImagePickerPlatform.instance = before);
      await tester.pumpWidget(const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: SizedBox()),
      ));
      return tester.element(find.byType(SizedBox).first);
    }

    testWidgets('says what did not fit, and then that the post is full',
        (tester) async {
      final media =
          CommunityComposerMediaController(maxItems: 3, postersEnabled: false);
      addTearDown(media.dispose);
      final context = await page(
          tester,
          _Picker(Future.value(
              [for (var i = 0; i < 3; i++) _image('photo-$i.jpg').file])));
      await addCommunityComposerMedia(context, media,
          video: true, isCurrent: () => true);
      expect(_names(media), ['clip.mp4']);

      await tester.runAsync(() =>
          addCommunityComposerMedia(context, media, isCurrent: () => true));
      await tester.pump();
      expect(_names(media), ['clip.mp4', 'photo-0.jpg', 'photo-1.jpg']);
      expect(find.text(l10n.communityComposerMediaTrimmed(2, 3, 3)),
          findsOneWidget);

      ScaffoldMessenger.of(context).clearSnackBars();
      await tester.pumpAndSettle();
      await addCommunityComposerMedia(context, media, isCurrent: () => true);
      await tester.pump();
      expect(media.length, 3);
      expect(find.text(l10n.communityComposerMediaLimitReached(3)),
          findsOneWidget);
    });

    testWidgets('a choice made for a post that is gone is dropped',
        (tester) async {
      final files = Completer<List<XFile>>();
      final media = CommunityComposerMediaController();
      addTearDown(media.dispose);
      final context = await page(tester, _Picker(files.future));
      var current = true;
      final adding =
          addCommunityComposerMedia(context, media, isCurrent: () => current);
      current = false;
      files.complete([_image('photo.jpg').file]);
      await tester.runAsync(() => adding);
      expect(media.isEmpty, isTrue);
    });
  });

  group('ordering and kinds', () {
    test('keeps picks in order across images and videos', () {
      final controller = CommunityComposerMediaController();
      controller.add([_image('a.jpg'), _image('b.jpg')]);
      controller.add([_video('c.mp4')]);
      controller.add([_image('d.jpg')]);

      expect(_names(controller), ['a.jpg', 'b.jpg', 'c.mp4', 'd.jpg']);
      expect(controller.hasImages, isTrue);
      expect(controller.hasVideos, isTrue);
      expect(controller.items[2].isVideo, isTrue);
      expect(controller.items[2].imageBytes, isNull);
      expect(controller.items[0].imageBytes, isNotNull);
    });

    test('allows several videos in one post', () {
      final controller = CommunityComposerMediaController();
      controller.add([_video('one.mp4')]);
      controller.add([_video('two.mp4')]);
      expect(controller.length, 2);
      expect(controller.items.every((item) => item.isVideo), isTrue);
    });
  });

  group('ten-item limit', () {
    test('caps the collection at ten items, counting videos too', () {
      final controller = CommunityComposerMediaController();
      final added = controller.add([
        for (var i = 0; i < 8; i++) _image('img$i.jpg'),
        _video('v1.mp4'),
        _video('v2.mp4'),
        _image('overflow.jpg'),
      ]);

      expect(added, 10);
      expect(controller.length, 10);
      expect(controller.isFull, isTrue);
      expect(controller.remainingSlots, 0);
      expect(_names(controller), isNot(contains('overflow.jpg')));
      expect(controller.add([_image('late.jpg')]), 0);
    });

    test('accepts exactly ten picks in one interaction', () {
      final controller = CommunityComposerMediaController();
      final added = controller.add([
        for (var i = 0; i < 10; i++) _image('img$i.jpg'),
      ]);
      expect(added, 10);
      expect(controller.isFull, isTrue);
    });
  });

  group('removal and reordering', () {
    test('removes an item by id and leaves the rest in order', () {
      final controller = CommunityComposerMediaController();
      controller.add([_image('a.jpg'), _image('b.jpg'), _image('c.jpg')]);
      final middleId = controller.items[1].id;

      controller.remove(middleId);

      expect(_names(controller), ['a.jpg', 'c.jpg']);
    });

    test('moves an item to a final index, matching onReorderItem', () {
      final controller = CommunityComposerMediaController();
      controller.add([_image('a'), _image('b'), _image('c'), _image('d')]);

      controller.reorder(0, 2);
      expect(_names(controller), ['b', 'c', 'a', 'd']);

      controller.reorder(3, 0);
      expect(_names(controller), ['d', 'b', 'c', 'a']);
    });

    test('moveBy ignores moves past either end', () {
      final controller = CommunityComposerMediaController();
      controller.add([_image('a'), _image('b')]);
      final firstId = controller.items.first.id;
      final lastId = controller.items.last.id;

      controller.moveBy(firstId, -1);
      controller.moveBy(lastId, 1);
      expect(_names(controller), ['a', 'b']);

      controller.moveBy(firstId, 1);
      expect(_names(controller), ['b', 'a']);
    });

    test('ignores edits while an upload is in progress', () async {
      final controller = CommunityComposerMediaController();
      controller.add([_image('a'), _image('b')]);
      final gate = Completer<String>();
      final pending = controller.uploadPending((_, __) => gate.future);

      controller
        ..remove(controller.items.first.id)
        ..clear()
        ..reorder(0, 1);
      expect(controller.length, 2);

      gate.complete('/uploads/a.jpg');
      await pending.catchError((_) => <String>[]);
    });

    test('an upload completing after an account reset is discarded', () async {
      final controller = CommunityComposerMediaController();
      addTearDown(controller.dispose);
      controller.add([_image('account-a.jpg')]);
      final gate = Completer<String>();
      final started = Completer<void>();
      var notifications = 0;
      controller.addListener(() => notifications++);
      final pending = controller.uploadPending((_, __) {
        if (!started.isCompleted) started.complete();
        return gate.future;
      });
      await started.future;

      controller.clear(accountChanged: true);
      final afterReset = notifications;
      gate.complete('/uploads/account-a.jpg');

      await expectLater(pending, throwsA(isA<CommunityPublishCancelled>()));
      expect(controller.items, isEmpty);
      expect(notifications, afterReset,
          reason: 'the stale upload must not notify the next composer');
    });

    test('a poster decode completing after an account reset is discarded',
        () async {
      final decodeStarted = Completer<void>();
      final decode = Completer<double?>();
      final controller = CommunityComposerMediaController(
        postersEnabled: true,
        posterCapture: (_) async => Uint8List.fromList(<int>[1, 2, 3]),
        posterAspectRatio: (_) {
          decodeStarted.complete();
          return decode.future;
        },
      );
      addTearDown(controller.dispose);
      controller.add([_video('account-a.mp4')]);
      final item = controller.items.single;
      await decodeStarted.future;

      controller.clear(accountChanged: true);
      decode.complete(1.5);
      await Future<void>.delayed(Duration.zero);

      expect(controller.items, isEmpty);
      expect(item.aspectRatio, isNull);
      expect(item.posterBytes, isNull);
    });
  });

  group('uploads', () {
    test('a reset during video byte reading starts no old-account request',
        () async {
      final controller = CommunityComposerMediaController();
      addTearDown(controller.dispose);
      final readStarted = Completer<void>();
      final bytes = Completer<Uint8List>();
      final file = _HeldVideoFile(readStarted, bytes);
      controller.add([
        CommunityComposerPickedMedia(
          file: file,
          kind: CommunityComposerMediaKind.video,
        ),
      ]);
      final requests = <String>[];
      final pending = controller.uploadPending((item, isCurrentSession) async {
        final reference = await uploadCommunityComposerMediaItemWith(
          item,
          uploadFile: ({
            required List<int> fileBytes,
            required String fileName,
            required String fileType,
            Map<String, String>? metadata,
            bool compress = true,
          }) async {
            requests.add(fileType);
            return <String, dynamic>{'uploadedUrl': '/uploads/$fileName'};
          },
          isCurrentSession: isCurrentSession,
        );
        return reference;
      });

      await readStarted.future;
      controller.clear(accountChanged: true);
      bytes.complete(Uint8List.fromList(<int>[7, 8, 9]));

      await expectLater(pending, throwsA(isA<CommunityPublishCancelled>()));
      expect(requests, isEmpty,
          reason: 'the video request must not start after the reset');
    });

    test('disposal during video byte reading starts no request or notification',
        () async {
      final controller = CommunityComposerMediaController();
      final readStarted = Completer<void>();
      final bytes = Completer<Uint8List>();
      final file = _HeldVideoFile(readStarted, bytes);
      controller.add([
        CommunityComposerPickedMedia(
          file: file,
          kind: CommunityComposerMediaKind.video,
        ),
      ]);
      var notifications = 0;
      controller.addListener(() => notifications++);
      final requests = <String>[];
      final pending = controller.uploadPending((item, isCurrentSession) async {
        return uploadCommunityComposerMediaItemWith(
          item,
          uploadFile: ({
            required List<int> fileBytes,
            required String fileName,
            required String fileType,
            Map<String, String>? metadata,
            bool compress = true,
          }) async {
            requests.add(fileType);
            return <String, dynamic>{'uploadedUrl': '/uploads/$fileName'};
          },
          isCurrentSession: isCurrentSession,
        );
      });

      await readStarted.future;
      final notificationsAtDispose = notifications;
      controller.dispose();
      bytes.complete(Uint8List.fromList(<int>[7, 8, 9]));

      await expectLater(pending, throwsA(isA<CommunityPublishCancelled>()));
      expect(requests, isEmpty,
          reason: 'the upload request must not start after disposal');
      expect(notifications, notificationsAtDispose,
          reason: 'the upload completion must not notify after disposal');
    });

    test('a disposed composer rejects new work without notification', () async {
      final controller = CommunityComposerMediaController();
      controller.add([_image('held.jpg')]);
      final existingItems = controller.items;
      var notifications = 0;
      controller.addListener(() => notifications++);
      controller.dispose();
      final notificationsAtDispose = notifications;
      final requests = <String>[];

      expect(controller.add([_image('late.jpg')]), 0);
      controller
        ..remove(existingItems.single.id)
        ..reorder(0, 0)
        ..clear(accountChanged: true);
      await expectLater(
        controller.uploadPending((_, __) async {
          requests.add('upload');
          return '/uploads/late.jpg';
        }),
        throwsA(isA<CommunityPublishCancelled>()),
      );
      await expectLater(
        controller.publish<String>(
          upload: (_, __) async {
            requests.add('publish-upload');
            return '/uploads/late.jpg';
          },
          submit: (_) async {
            requests.add('submit');
            return 'published';
          },
        ),
        throwsA(isA<CommunityPublishCancelled>()),
      );

      expect(controller.items, equals(existingItems));
      expect(controller.isLocked, isFalse);
      expect(requests, isEmpty);
      expect(notifications, notificationsAtDispose);
    });

    test('a reset during video upload prevents the poster request', () async {
      final controller = CommunityComposerMediaController();
      addTearDown(controller.dispose);
      controller.add([_video('held.mp4')]);
      controller.items.single.posterBytes = Uint8List.fromList(<int>[1, 2, 3]);
      final videoStarted = Completer<void>();
      final videoResponse = Completer<Map<String, dynamic>>();
      final requests = <String>[];
      final pending = controller.uploadPending((item, isCurrentSession) async {
        return uploadCommunityComposerMediaItemWith(
          item,
          postersEnabled: true,
          isCurrentSession: isCurrentSession,
          uploadFile: ({
            required List<int> fileBytes,
            required String fileName,
            required String fileType,
            Map<String, String>? metadata,
            bool compress = true,
          }) {
            requests.add(fileType);
            if (fileType == 'post-video') {
              videoStarted.complete();
              return videoResponse.future;
            }
            return Future<Map<String, dynamic>>.value(
              <String, dynamic>{'uploadedUrl': '/uploads/$fileName'},
            );
          },
        );
      });

      await videoStarted.future;
      controller.clear(accountChanged: true);
      videoResponse.complete(<String, dynamic>{
        'uploadedUrl': '/uploads/held.mp4',
      });

      await expectLater(pending, throwsA(isA<CommunityPublishCancelled>()));
      expect(requests, ['post-video'],
          reason: 'a poster request must not start after the reset');
    });

    test('disposal during video upload prevents poster and notifications',
        () async {
      final controller = CommunityComposerMediaController();
      controller.add([_video('held.mp4')]);
      controller.items.single.posterBytes = Uint8List.fromList(<int>[1, 2, 3]);
      var notifications = 0;
      controller.addListener(() => notifications++);
      final videoStarted = Completer<void>();
      final videoResponse = Completer<Map<String, dynamic>>();
      final requests = <String>[];
      final pending = controller.uploadPending((item, isCurrentSession) async {
        return uploadCommunityComposerMediaItemWith(
          item,
          postersEnabled: true,
          isCurrentSession: isCurrentSession,
          uploadFile: ({
            required List<int> fileBytes,
            required String fileName,
            required String fileType,
            Map<String, String>? metadata,
            bool compress = true,
          }) {
            requests.add(fileType);
            if (fileType == 'post-video') {
              videoStarted.complete();
              return videoResponse.future;
            }
            return Future<Map<String, dynamic>>.value(
              <String, dynamic>{'uploadedUrl': '/uploads/$fileName'},
            );
          },
        );
      });

      await videoStarted.future;
      final notificationsAtDispose = notifications;
      controller.dispose();
      videoResponse.complete(<String, dynamic>{
        'uploadedUrl': '/uploads/held.mp4',
      });

      await expectLater(pending, throwsA(isA<CommunityPublishCancelled>()));
      expect(requests, ['post-video'],
          reason: 'the poster request must not start after disposal');
      expect(notifications, notificationsAtDispose,
          reason: 'the upload completion must not notify after disposal');
    });

    test('uploads in order and returns URLs in composer order', () async {
      final controller = CommunityComposerMediaController();
      controller.add([_image('a.jpg'), _video('b.mp4'), _image('c.jpg')]);
      final uploaded = <String>[];

      final urls = await controller.uploadPending((item, _) async {
        uploaded.add(item.name);
        return '/uploads/${item.name}';
      });

      expect(uploaded, ['a.jpg', 'b.mp4', 'c.jpg']);
      expect(urls, ['/uploads/a.jpg', '/uploads/b.mp4', '/uploads/c.jpg']);
      expect(
          controller.items.every(
            (item) => item.status == CommunityComposerUploadStatus.uploaded,
          ),
          isTrue);
    });

    test('a partial failure keeps completed items and retries only the rest',
        () async {
      final controller = CommunityComposerMediaController();
      controller.add([_image('a.jpg'), _image('b.jpg'), _image('c.jpg')]);
      final attempts = <String>[];
      var failSecond = true;

      Future<String> upload(
        CommunityComposerMediaItem item,
        bool Function() isCurrentSession,
      ) async {
        attempts.add(item.name);
        if (item.name == 'b.jpg' && failSecond) {
          throw StateError('network dropped');
        }
        return '/uploads/${item.name}';
      }

      await expectLater(
        controller.uploadPending(upload),
        throwsA(isA<StateError>()),
      );
      expect(attempts, ['a.jpg', 'b.jpg']);
      expect(
          controller.items[0].status, CommunityComposerUploadStatus.uploaded);
      expect(controller.items[1].status, CommunityComposerUploadStatus.failed);
      expect(controller.items[2].status, CommunityComposerUploadStatus.pending);
      expect(controller.hasFailedUploads, isTrue);
      expect(controller.unuploadedCount, 2);

      failSecond = false;
      attempts.clear();
      final urls = await controller.uploadPending(upload);

      expect(attempts, ['b.jpg', 'c.jpg'],
          reason: 'the completed first item must not be re-uploaded');
      expect(urls, ['/uploads/a.jpg', '/uploads/b.jpg', '/uploads/c.jpg']);
    });

    test('a fully uploaded composer makes no further upload calls', () async {
      final controller = CommunityComposerMediaController();
      controller.add([_image('a.jpg')]);
      await controller.uploadPending((item, _) async => '/uploads/a.jpg');

      var calls = 0;
      final urls = await controller.uploadPending((item, _) async {
        calls++;
        return '/uploads/again.jpg';
      });

      expect(calls, 0);
      expect(urls, ['/uploads/a.jpg']);
    });

    test('a rate-limit rejection stops the run and keeps its type', () async {
      final controller = CommunityComposerMediaController();
      controller.add([_image('a.jpg'), _image('b.jpg')]);
      var calls = 0;

      final error = await controller
          .uploadPending((item, _) async {
            calls++;
            throw UploadRateLimitedException(
              path: '/api/upload',
              retryAfter: const Duration(seconds: 90),
              errorCode: 'UPLOAD_RATE_LIMITED',
            );
          })
          .then<Object?>((_) => null)
          .catchError((Object e) => e);

      expect(error, isA<UploadRateLimitedException>());
      expect((error! as UploadRateLimitedException).retryAfter,
          const Duration(seconds: 90));
      expect(calls, 1, reason: 'the second item must not be attempted');
      expect(controller.items[1].status, CommunityComposerUploadStatus.pending);
    });

    test('an empty upload URL is treated as a failure', () async {
      final controller = CommunityComposerMediaController();
      controller.add([_image('a.jpg')]);

      await expectLater(
        controller.uploadPending((_, __) async => '   '),
        throwsA(isA<StateError>()),
      );
      expect(
          controller.items.single.status, CommunityComposerUploadStatus.failed);
    });

    test('refuses a second concurrent upload run', () async {
      final controller = CommunityComposerMediaController();
      controller.add([_image('a.jpg')]);
      final gate = Completer<String>();
      final first = controller.uploadPending((_, __) => gate.future);

      await expectLater(
        controller.uploadPending((_, __) async => '/uploads/b.jpg'),
        throwsA(isA<StateError>()),
      );

      gate.complete('/uploads/a.jpg');
      expect(await first, ['/uploads/a.jpg']);
    });

    test('notifies listeners as upload state changes', () async {
      final controller = CommunityComposerMediaController();
      controller.add([_image('a.jpg')]);
      var notifications = 0;
      controller.addListener(() => notifications++);

      await controller.uploadPending((_, __) async => '/uploads/a.jpg');

      expect(notifications, greaterThanOrEqualTo(3));
    });
  });
}

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

const String _runtimePromiseName = 'kubusMapLibreRuntimeReady';
const String _runtimeLoadName = 'kubusMapLibreRuntimeLoad';
const String _runtimeScriptId = 'kubus-maplibre-runtime-loader';

Future<void>? _runtimeFuture;
bool _runtimeFailed = false;

/// One read for every map. After a failure the next call asks again.
Future<void> ensureWebMapLibreRuntimeReadyImpl() =>
    _runtimeFuture ??= _ensureRuntime().onError<Object>((error, stackTrace) {
      _runtimeFuture = null;
      _runtimeFailed = true;
      return Future<void>.error(error, stackTrace);
    });

Future<void> _ensureRuntime() async {
  if (_runtimeFailed) {
    _runtimeFailed = false;
    final windowObject = JSObject.fromInteropObject(web.window);
    if (windowObject.has(_runtimeLoadName)) {
      windowObject.callMethod<JSAny?>(_runtimeLoadName.toJS);
    }
  }
  var promise = _runtimePromise();
  if (promise == null) {
    await _loadRuntimeScript();
    promise = _runtimePromise();
  }
  if (promise == null) {
    throw StateError(
      'MapLibre runtime script loaded without exposing $_runtimePromiseName.',
    );
  }
  await promise.toDart;
}

JSPromise<JSAny?>? _runtimePromise() {
  final windowObject = JSObject.fromInteropObject(web.window);
  final value = windowObject.getProperty<JSAny?>(_runtimePromiseName.toJS);
  return value?.isA<JSPromise<JSAny?>>() ?? false
      ? value as JSPromise<JSAny?>
      : null;
}

Future<void> _loadRuntimeScript() async {
  final existing = web.document.getElementById(_runtimeScriptId);
  final script = existing?.isA<web.HTMLScriptElement>() ?? false
      ? existing as web.HTMLScriptElement
      : web.document.createElement('script') as web.HTMLScriptElement;
  final completer = Completer<void>();

  late final JSFunction onLoad;
  late final JSFunction onError;
  void cleanUp() {
    script.removeEventListener('load', onLoad);
    script.removeEventListener('error', onError);
  }

  onLoad = ((web.Event _) {
    cleanUp();
    if (!completer.isCompleted) completer.complete();
  }).toJS;
  onError = ((web.Event _) {
    cleanUp();
    script.remove();
    if (!completer.isCompleted) {
      completer.completeError(
        StateError('Unable to load /kubus_maplibre_runtime.js.'),
      );
    }
  }).toJS;
  script.addEventListener('load', onLoad);
  script.addEventListener('error', onError);

  if (existing == null) {
    script.id = _runtimeScriptId;
    script.src = '/kubus_maplibre_runtime.js';
    script.async = true;
    final parent = web.document.head ?? web.document.body;
    if (parent == null) {
      cleanUp();
      throw StateError('Document has no element for the MapLibre runtime.');
    }
    parent.appendChild(script);
  }

  await completer.future;
}

void setWebMapGroundColorImpl(int argb) {
  final root = web.document.documentElement;
  if (root == null) return;
  final r = (argb >> 16) & 0xFF;
  final g = (argb >> 8) & 0xFF;
  final b = argb & 0xFF;
  final style = (root as web.HTMLElement).style;
  style.setProperty('--kubus-map-fallback', 'rgb($r, $g, $b)');
  style.setProperty('--kubus-map-fallback-opaque', 'rgb($r, $g, $b)');
  style.setProperty('--kubus-map-fallback-subtle', 'rgba($r, $g, $b, 0.92)');
}

void setWebMapPresentationActiveImpl(bool active, {required String owner}) {
  final object = JSObject.fromInteropObject(web.window);
  final currentOwner =
      object.getProperty<JSString?>('kubusMapPresentationOwner'.toJS)?.toDart;
  if (!active && currentOwner != owner) return;
  final currentActive =
      object.getProperty<JSBoolean?>('kubusMapPresentationActive'.toJS)?.toDart;
  if (currentOwner == owner && currentActive == active) return;
  object.setProperty('kubusMapPresentationOwner'.toJS, owner.toJS);
  object.setProperty('kubusMapPresentationActive'.toJS, active.toJS);
  web.window.dispatchEvent(web.Event('kubus-map-presentation-change'));
}

import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'passkey_error_mapper.dart';

Uint8List _decodeBase64Url(String value) {
  return Uint8List.fromList(base64Url.decode(base64Url.normalize(value)));
}

String _encodeBase64Url(List<int> bytes) {
  return base64UrlEncode(bytes).replaceAll('=', '');
}

Uint8List _bufferToBytes(JSArrayBuffer buffer) {
  return JSUint8Array(buffer).toDart;
}

List<String> _stringListFromJson(Object? value) {
  if (value is! List) return const <String>[];
  return value.map((item) => item.toString()).toList(growable: false);
}

JSArray<JSString> _transportsToJs(List<String> transports) {
  return transports.map((transport) => transport.toJS).toList().toJS;
}

web.AuthenticationExtensionsClientInputs? _extensionsFromJson(
  Map<String, dynamic> json, {
  bool byCredential = false,
}) {
  final extensions = json['extensions'];
  if (extensions is! Map) return null;
  final prf = extensions['prf'];
  if (prf is! Map) return null;

  final eval = prf['eval'];
  if (eval is Map) {
    final first = (eval['first'] ?? '').toString().trim();
    if (first.isNotEmpty) {
      return web.AuthenticationExtensionsClientInputs(
        prf: web.AuthenticationExtensionsPRFInputs(
          eval: web.AuthenticationExtensionsPRFValues(
            first: _decodeBase64Url(first).toJS,
          ),
        ),
      );
    }
  }

  final evalByCredential = prf['evalByCredential'];
  if (byCredential && evalByCredential is Map) {
    final jsEvalByCredential = JSObject();
    evalByCredential.forEach((key, value) {
      if (value is! Map) return;
      final first = (value['first'] ?? '').toString().trim();
      if (first.isEmpty) return;
      jsEvalByCredential.setProperty(
        key.toString().toJS,
        web.AuthenticationExtensionsPRFValues(
          first: _decodeBase64Url(first).toJS,
        ),
      );
    });
    return web.AuthenticationExtensionsClientInputs(
      prf: web.AuthenticationExtensionsPRFInputs(
        evalByCredential: jsEvalByCredential,
      ),
    );
  }

  return null;
}

web.PublicKeyCredentialDescriptor _descriptorFromJson(
    Map<String, dynamic> json) {
  final transports = _stringListFromJson(json['transports']);
  if (transports.isEmpty) {
    return web.PublicKeyCredentialDescriptor(
      type: (json['type'] ?? 'public-key').toString(),
      id: _decodeBase64Url((json['id'] ?? '').toString()).toJS,
    );
  }

  return web.PublicKeyCredentialDescriptor(
    type: (json['type'] ?? 'public-key').toString(),
    id: _decodeBase64Url((json['id'] ?? '').toString()).toJS,
    transports: _transportsToJs(transports),
  );
}

web.PublicKeyCredentialCreationOptions _creationOptionsFromJson(
  Map<String, dynamic> json,
) {
  final rp = Map<String, dynamic>.from(
      json['rp'] as Map? ?? const <String, dynamic>{});
  final user = Map<String, dynamic>.from(
      json['user'] as Map? ?? const <String, dynamic>{});
  final pubKeyCredParams =
      (json['pubKeyCredParams'] as List? ?? const <Object>[])
          .whereType<Object>()
          .map((item) {
    final value = Map<String, dynamic>.from(item as Map);
    return web.PublicKeyCredentialParameters(
      type: (value['type'] ?? 'public-key').toString(),
      alg: (value['alg'] as num?)?.toInt() ?? -7,
    );
  }).toList(growable: false);
  final excludeCredentials = (json['excludeCredentials'] as List? ??
          const <Object>[])
      .whereType<Object>()
      .map(
          (item) => _descriptorFromJson(Map<String, dynamic>.from(item as Map)))
      .toList(growable: false);
  final selection = Map<String, dynamic>.from(
      json['authenticatorSelection'] as Map? ?? const <String, dynamic>{});

  final rpName = (rp['name'] ?? '').toString();
  final rpId = (rp['id'] ?? '').toString().trim();
  final rpEntity = rpId.isEmpty
      ? web.PublicKeyCredentialRpEntity(name: rpName)
      : web.PublicKeyCredentialRpEntity(name: rpName, id: rpId);
  final residentKey = (selection['residentKey'] ?? 'preferred').toString();
  final requireResidentKey = selection['requireResidentKey'] == true;
  final userVerification =
      (selection['userVerification'] ?? 'required').toString();
  final attachment =
      (selection['authenticatorAttachment'] ?? '').toString().trim();
  final authenticatorSelection = attachment.isEmpty
      ? web.AuthenticatorSelectionCriteria(
          residentKey: residentKey,
          requireResidentKey: requireResidentKey,
          userVerification: userVerification,
        )
      : web.AuthenticatorSelectionCriteria(
          residentKey: residentKey,
          requireResidentKey: requireResidentKey,
          userVerification: userVerification,
          authenticatorAttachment: attachment,
        );

  if (excludeCredentials.isEmpty) {
    final options = web.PublicKeyCredentialCreationOptions(
      rp: rpEntity,
      user: web.PublicKeyCredentialUserEntity(
        name: (user['name'] ?? '').toString(),
        id: _decodeBase64Url((user['id'] ?? '').toString()).toJS,
        displayName: (user['displayName'] ?? '').toString(),
      ),
      challenge: _decodeBase64Url((json['challenge'] ?? '').toString()).toJS,
      pubKeyCredParams: pubKeyCredParams.toJS,
      timeout: (json['timeout'] as num?)?.toInt() ?? 60000,
      authenticatorSelection: authenticatorSelection,
      attestation: (json['attestation'] ?? 'none').toString(),
    );
    final extensions = _extensionsFromJson(json);
    if (extensions != null) options.extensions = extensions;
    return options;
  }

  final options = web.PublicKeyCredentialCreationOptions(
    rp: rpEntity,
    user: web.PublicKeyCredentialUserEntity(
      name: (user['name'] ?? '').toString(),
      id: _decodeBase64Url((user['id'] ?? '').toString()).toJS,
      displayName: (user['displayName'] ?? '').toString(),
    ),
    challenge: _decodeBase64Url((json['challenge'] ?? '').toString()).toJS,
    pubKeyCredParams: pubKeyCredParams.toJS,
    timeout: (json['timeout'] as num?)?.toInt() ?? 60000,
    excludeCredentials: excludeCredentials.toJS,
    authenticatorSelection: authenticatorSelection,
    attestation: (json['attestation'] ?? 'none').toString(),
  );
  final extensions = _extensionsFromJson(json);
  if (extensions != null) options.extensions = extensions;
  return options;
}

web.PublicKeyCredentialRequestOptions _requestOptionsFromJson(
  Map<String, dynamic> json,
) {
  final allowCredentials = (json['allowCredentials'] as List? ??
          const <Object>[])
      .whereType<Object>()
      .map(
          (item) => _descriptorFromJson(Map<String, dynamic>.from(item as Map)))
      .toList(growable: false);

  if (allowCredentials.isEmpty) {
    final options = web.PublicKeyCredentialRequestOptions(
      challenge: _decodeBase64Url((json['challenge'] ?? '').toString()).toJS,
      timeout: (json['timeout'] as num?)?.toInt() ?? 60000,
      rpId: (json['rpId'] ?? json['rpID'] ?? '').toString(),
      userVerification: (json['userVerification'] ?? 'required').toString(),
    );
    final extensions = _extensionsFromJson(json, byCredential: true);
    if (extensions != null) options.extensions = extensions;
    return options;
  }

  final options = web.PublicKeyCredentialRequestOptions(
    challenge: _decodeBase64Url((json['challenge'] ?? '').toString()).toJS,
    timeout: (json['timeout'] as num?)?.toInt() ?? 60000,
    rpId: (json['rpId'] ?? json['rpID'] ?? '').toString(),
    allowCredentials: allowCredentials.toJS,
    userVerification: (json['userVerification'] ?? 'required').toString(),
  );
  final extensions = _extensionsFromJson(json, byCredential: true);
  if (extensions != null) options.extensions = extensions;
  return options;
}

Map<String, dynamic> _extensionResultsToJson(
  web.PublicKeyCredential credential,
) {
  final results = credential.getClientExtensionResults();
  final prf = results.getProperty<JSAny?>('prf'.toJS);
  if (prf == null) return const <String, dynamic>{};
  final prfObject = prf as JSObject;

  bool enabled = false;
  final enabledValue = prfObject.getProperty<JSAny?>('enabled'.toJS);
  if (enabledValue != null && enabledValue.isA<JSBoolean>()) {
    enabled = (enabledValue as JSBoolean).toDart;
  }

  String? firstBase64;
  final prfResults = prfObject.getProperty<JSAny?>('results'.toJS);
  if (prfResults != null && prfResults.isA<JSObject>()) {
    final first = (prfResults as JSObject).getProperty<JSAny?>('first'.toJS);
    if (first != null && first.isA<JSArrayBuffer>()) {
      firstBase64 = _encodeBase64Url(_bufferToBytes(first as JSArrayBuffer));
    }
  }

  return <String, dynamic>{
    'prf': <String, dynamic>{
      'enabled': enabled,
      if (firstBase64 != null) 'first': firstBase64,
    },
  };
}

Map<String, dynamic> _registrationResponseToJson(
  web.PublicKeyCredential credential,
) {
  final response = credential.response as web.AuthenticatorAttestationResponse;
  final transports =
      response.getTransports().toDart.map((value) => value.toDart).toList();
  final publicKey = response.getPublicKey();

  return <String, dynamic>{
    'id': credential.id,
    'rawId': _encodeBase64Url(_bufferToBytes(credential.rawId)),
    'response': <String, dynamic>{
      'clientDataJSON': _encodeBase64Url(
        _bufferToBytes(response.clientDataJSON),
      ),
      'attestationObject': _encodeBase64Url(
        _bufferToBytes(response.attestationObject),
      ),
      'authenticatorData': _encodeBase64Url(
        _bufferToBytes(response.getAuthenticatorData()),
      ),
      'transports': transports,
      'publicKeyAlgorithm': response.getPublicKeyAlgorithm(),
      if (publicKey != null)
        'publicKey': _encodeBase64Url(_bufferToBytes(publicKey)),
    },
    'type': credential.type,
    'clientExtensionResults': _extensionResultsToJson(credential),
    if (credential.authenticatorAttachment != null &&
        credential.authenticatorAttachment!.isNotEmpty)
      'authenticatorAttachment': credential.authenticatorAttachment,
  };
}

Map<String, dynamic> _authenticationResponseToJson(
  web.PublicKeyCredential credential,
) {
  final response = credential.response as web.AuthenticatorAssertionResponse;
  final userHandle = response.userHandle;

  return <String, dynamic>{
    'id': credential.id,
    'rawId': _encodeBase64Url(_bufferToBytes(credential.rawId)),
    'response': <String, dynamic>{
      'clientDataJSON': _encodeBase64Url(
        _bufferToBytes(response.clientDataJSON),
      ),
      'authenticatorData': _encodeBase64Url(
        _bufferToBytes(response.authenticatorData),
      ),
      'signature': _encodeBase64Url(
        _bufferToBytes(response.signature),
      ),
      if (userHandle != null)
        'userHandle': _encodeBase64Url(_bufferToBytes(userHandle)),
    },
    'type': credential.type,
    'clientExtensionResults': _extensionResultsToJson(credential),
    if (credential.authenticatorAttachment != null &&
        credential.authenticatorAttachment!.isNotEmpty)
      'authenticatorAttachment': credential.authenticatorAttachment,
  };
}

Future<bool> isWalletBackupPasskeySupported() async {
  try {
    if (!web.window.isSecureContext) return false;
    final publicKeyCredential =
        globalContext.getProperty<JSAny?>('PublicKeyCredential'.toJS);
    if (publicKeyCredential == null) return false;
    web.window.navigator.credentials;
    return true;
  } catch (_) {
    return false;
  }
}

Future<bool> isWalletBackupPasskeyPrfSupported() async {
  try {
    final available = await web.PublicKeyCredential
            .isUserVerifyingPlatformAuthenticatorAvailable()
        .toDart;
    return available.toDart;
  } catch (_) {
    return false;
  }
}

Future<Map<String, dynamic>> createWalletBackupPasskeyCredential(
  Map<String, dynamic> creationOptions,
) async {
  validatePasskeyCreationOptions(creationOptions);
  try {
    final credential = await web.window.navigator.credentials
        .create(
          web.CredentialCreationOptions(
            publicKey: _creationOptionsFromJson(creationOptions),
          ),
        )
        .toDart;
    if (credential == null) {
      throw passkeyCancelledException();
    }

    return _registrationResponseToJson(credential as web.PublicKeyCredential);
  } catch (error) {
    if (error is PasskeyAppException) rethrow;
    throw _mapWebAuthnError(error);
  }
}

Future<Map<String, dynamic>> getWalletBackupPasskeyAssertion(
  Map<String, dynamic> requestOptions,
) async {
  validatePasskeyRequestOptions(requestOptions);
  try {
    final credential = await web.window.navigator.credentials
        .get(
          web.CredentialRequestOptions(
            publicKey: _requestOptionsFromJson(requestOptions),
          ),
        )
        .toDart;
    if (credential == null) {
      throw passkeyCancelledException();
    }

    return _authenticationResponseToJson(
      credential as web.PublicKeyCredential,
    );
  } catch (error) {
    if (error is PasskeyAppException) rethrow;
    throw _mapWebAuthnError(error);
  }
}

PasskeyAppException _mapWebAuthnError(Object error) {
  String? name;
  try {
    final jsError = error as JSObject;
    final value = jsError.getProperty<JSAny?>('name'.toJS);
    if (value != null && value.isA<JSString>()) {
      name = (value as JSString).toDart;
    }
  } catch (_) {
    // An unreadable browser error name uses the generic mapper below.
  }
  return mapWebAuthnException(error, name: name);
}

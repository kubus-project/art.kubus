part of 'backend_api_service.dart';

Future<Map<String, dynamic>> _backendApiFetchConversationsImpl(
  BackendApiService service,
) async {
  try {
    try {
      await service._ensureAuthWithStoredWallet();
    } catch (_) {}
    AppConfig.debugPrint(
      'BackendApiService.fetchConversations: authToken present=${service._authToken != null && service._authToken!.isNotEmpty}',
    );
    final response = await service._get(
      Uri.parse('${service.baseUrl}/api/messages'),
      headers: service._getHeaders(),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    return {'success': false, 'status': response.statusCode};
  } catch (e) {
    AppConfig.debugPrint('BackendApiService.fetchConversations failed: $e');
    return {'success': false, 'error': e.toString()};
  }
}

String? _messageErrorCode(String body) {
  try {
    final decoded = jsonDecode(body);
    return decoded is Map ? decoded['errorCode']?.toString() : null;
  } catch (_) {
    return null;
  }
}

Future<Map<String, dynamic>> _backendApiFetchMessagesImpl(
  BackendApiService service,
  String conversationId, {
  int page = 1,
  int limit = 50,
  String? before,
}) async {
  try {
    try {
      await service._ensureAuthWithStoredWallet();
    } catch (_) {}
    AppConfig.debugPrint(
      'BackendApiService.fetchMessages: conversationId=$conversationId authToken present=${service._authToken != null && service._authToken!.isNotEmpty}',
    );
    final uri =
        Uri.parse('${service.baseUrl}/api/messages/$conversationId/messages')
            .replace(
      queryParameters: {
        if (before == null) 'page': page.toString(),
        if (before != null) 'before': before,
        'limit': limit.toString(),
      },
    );
    final response = await service._get(uri, headers: service._getHeaders());
    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    return {
      'success': false,
      'status': response.statusCode,
      'errorCode': _messageErrorCode(response.body),
    };
  } catch (e) {
    AppConfig.debugPrint('BackendApiService.fetchMessages failed: $e');
    return {'success': false, 'error': e.toString()};
  }
}

Future<Map<String, dynamic>> _backendApiSendMessageImpl(
  BackendApiService service,
  String conversationId,
  String message, {
  Map<String, dynamic>? data,
  String? replyToId,
}) async {
  service._throwIfIpfsFallbackUnavailable('Messages');
  try {
    final body = <String, dynamic>{'message': message};
    if (data != null) body['data'] = data;
    if (replyToId != null && replyToId.isNotEmpty) {
      body['replyToId'] = replyToId;
      // The live server reads only replyTo.
      body['replyTo'] = replyToId;
    }
    final response = await service._post(
      Uri.parse('${service.baseUrl}/api/messages/$conversationId/messages'),
      headers: service._getHeaders(),
      body: jsonEncode(body),
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    return {
      'success': false,
      'status': response.statusCode,
      'errorCode': _messageErrorCode(response.body),
      'body': response.body,
    };
  } catch (e) {
    AppConfig.debugPrint('BackendApiService.sendMessage failed: $e');
    return {'success': false, 'error': e.toString()};
  }
}

Future<Map<String, dynamic>> _backendApiFetchConversationMembersImpl(
  BackendApiService service,
  String conversationId,
) async {
  try {
    try {
      await service._ensureAuthWithStoredWallet();
    } catch (_) {}
    final response = await service._get(
      Uri.parse('${service.baseUrl}/api/messages/$conversationId/members'),
      headers: service._getHeaders(),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    if (response.statusCode == 429) {
      AppConfig.debugPrint(
        'BackendApiService.fetchConversationMembers: 429 Too Many Requests for $conversationId',
      );
      return {
        'success': false,
        'status': 429,
        'retryAfter': response.headers['retry-after'],
      };
    }
    return {'success': false, 'status': response.statusCode};
  } catch (e) {
    AppConfig.debugPrint(
        'BackendApiService.fetchConversationMembers failed: $e');
    return {'success': false, 'error': e.toString()};
  }
}

Future<Map<String, dynamic>> _backendApiUploadMessageAttachmentImpl(
  BackendApiService service,
  String conversationId,
  List<int> bytes,
  String filename,
  String contentType, {
  String? clientTempId,
  bool compress = true,
  UploadCompressionPolicy? compressionPolicy,
  void Function(UploadCompressionProgress progress)? onCompressionProgress,
}) async {
  final writerToken = service._authToken;
  try {
    final uri =
        Uri.parse('${service.baseUrl}/api/messages/$conversationId/messages');
    final placeholder =
        filename.isNotEmpty ? 'Attachment - $filename' : 'Shared an attachment';
    var uploadBytes = Uint8List.fromList(bytes);
    var uploadFileName = filename;
    var uploadContentType = contentType;
    Map<String, String> compressionMetadata = const <String, String>{};

    if (compress) {
      final compression = await service._mediaUploadOptimizer.optimize(
        UploadCompressionRequestDto(
          bytes: uploadBytes,
          fileName: filename,
          fileType: contentType,
          contentType: contentType,
          metadata: const <String, String>{
            'entity': 'message',
            'kind': 'attachment',
          },
          policy: compressionPolicy ?? UploadCompressionPolicyDto.standard,
        ),
        onProgress: onCompressionProgress,
      );
      uploadBytes = compression.bytes;
      uploadFileName = compression.fileName;
      uploadContentType = compression.contentType ?? uploadContentType;
      compressionMetadata = compression.toMetadataFields();
    }

    http.MultipartRequest buildRequest() {
      final request = http.MultipartRequest('POST', uri);
      request.headers.addAll({'Accept': 'application/json'});
      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          uploadBytes,
          filename: uploadFileName,
          contentType: MediaType.parse(uploadContentType),
        ),
      );
      request.fields['message'] = placeholder;
      request.fields['content'] = placeholder;
      if (clientTempId != null) request.fields['clientTempId'] = clientTempId;
      if (compressionMetadata.isNotEmpty) {
        request.fields['metadata'] = jsonEncode(compressionMetadata);
      }
      return request;
    }

    final response = await service._sendMultipart(
      buildRequest,
      includeAuth: true,
      writerToken: writerToken,
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    return {
      'success': false,
      'status': response.statusCode,
      'body': response.body,
    };
  } catch (e) {
    AppConfig.debugPrint(
        'BackendApiService.uploadMessageAttachment failed: $e');
    return {'success': false, 'error': e.toString()};
  }
}

/// The machine-readable `errorCode` of a refused response body, or null.
String? _backendApiRefusalErrorCode(String body) {
  try {
    final decoded = jsonDecode(body);
    if (decoded is! Map) return null;
    final code =
        (decoded['errorCode'] ?? decoded['error_code'] ?? '').toString().trim();
    return code.isEmpty ? null : code;
  } catch (_) {
    return null;
  }
}

Future<Map<String, dynamic>> _backendApiCreateConversationImpl(
  BackendApiService service, {
  String? title,
  bool isGroup = false,
  List<String>? members,
}) async {
  service._throwIfIpfsFallbackUnavailable('Messages');
  try {
    final response = await service._post(
      Uri.parse('${service.baseUrl}/api/messages'),
      headers: service._getHeaders(),
      body: jsonEncode({
        'title': title,
        'members': members ?? <String>[],
        'isGroup': isGroup,
      }),
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    final refusalCode = _backendApiRefusalErrorCode(response.body);
    return {
      'success': false,
      'status': response.statusCode,
      if (refusalCode != null) 'errorCode': refusalCode,
    };
  } catch (e) {
    AppConfig.debugPrint('BackendApiService.createConversation failed: $e');
    return {'success': false, 'error': e.toString()};
  }
}

Future<Map<String, dynamic>> _backendApiUploadConversationAvatarImpl(
  BackendApiService service,
  String conversationId,
  List<int> bytes,
  String filename,
  String contentType, {
  bool compress = true,
  UploadCompressionPolicy? compressionPolicy,
  void Function(UploadCompressionProgress progress)? onCompressionProgress,
}) async {
  final writerToken = service._authToken;
  try {
    var uri =
        Uri.parse('${service.baseUrl}/api/messages/$conversationId/avatar');
    var uploadBytes = Uint8List.fromList(bytes);
    var uploadFileName = filename;
    var uploadContentType = contentType;

    if (compress) {
      final compression = await service._mediaUploadOptimizer.optimize(
        UploadCompressionRequestDto(
          bytes: uploadBytes,
          fileName: filename,
          fileType: contentType,
          contentType: contentType,
          metadata: const <String, String>{
            'entity': 'conversation',
            'kind': 'avatar',
          },
          policy: compressionPolicy ?? UploadCompressionPolicyDto.standard,
        ),
        onProgress: onCompressionProgress,
      );
      uploadBytes = compression.bytes;
      uploadFileName = compression.fileName;
      uploadContentType = compression.contentType ?? uploadContentType;
    }

    http.MultipartRequest buildPrimary() {
      final request = http.MultipartRequest('POST', uri);
      request.headers.addAll({'Accept': 'application/json'});
      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          uploadBytes,
          filename: uploadFileName,
          contentType: MediaType.parse(uploadContentType),
        ),
      );
      return request;
    }

    var response = await service._sendMultipart(
      buildPrimary,
      includeAuth: true,
      writerToken: writerToken,
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }

    uri = Uri.parse('${service.baseUrl}/api/messages/$conversationId/avatar');

    http.MultipartRequest buildFallback() {
      final request = http.MultipartRequest('POST', uri);
      request.headers.addAll({'Accept': 'application/json'});
      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          uploadBytes,
          filename: uploadFileName,
          contentType: MediaType.parse(uploadContentType),
        ),
      );
      return request;
    }

    response = await service._sendMultipart(
      buildFallback,
      includeAuth: true,
      writerToken: writerToken,
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }

    return {
      'success': false,
      'status': response.statusCode,
      'body': response.body,
    };
  } catch (e) {
    AppConfig.debugPrint(
        'BackendApiService.uploadConversationAvatar failed: $e');
    return {'success': false, 'error': e.toString()};
  }
}

Future<Map<String, dynamic>> _backendApiAddConversationMemberImpl(
  BackendApiService service,
  String conversationId,
  String walletAddress, {
  String? userId,
}) async {
  // A walletless target is named by its account id; the route accepts userId.
  final wallet = walletAddress.trim();
  final accountId = (userId ?? '').trim();
  final target = wallet.isEmpty && accountId.isNotEmpty
      ? <String, dynamic>{'userId': accountId}
      : <String, dynamic>{'walletAddress': wallet};
  try {
    final response = await service._post(
      Uri.parse('${service.baseUrl}/api/messages/$conversationId/members'),
      headers: service._getHeaders(),
      body: jsonEncode(target),
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    return _refusedMemberAction(response);
  } catch (e) {
    AppConfig.debugPrint('BackendApiService.addConversationMember failed: $e');
    return {'success': false, 'error': e.toString()};
  }
}

Future<Map<String, dynamic>> _backendApiRemoveConversationMemberImpl(
  BackendApiService service,
  String conversationId,
  String walletOrUsername, {
  String? userId,
}) async {
  final accountId = (userId ?? '').trim();
  try {
    final response = await service._delete(
      Uri.parse('${service.baseUrl}/api/messages/$conversationId/members'),
      headers: service._getHeaders(),
      body: jsonEncode(accountId.isNotEmpty
          ? <String, dynamic>{'userId': accountId}
          : <String, dynamic>{
              'walletAddress': walletOrUsername,
              'username': walletOrUsername,
            }),
    );
    if (response.statusCode == 200 || response.statusCode == 204) {
      // What is left of the group, where the server says it.
      Object? data;
      try {
        data = (jsonDecode(response.body) as Map)['data'];
      } catch (_) {}
      return {'success': true, 'data': data};
    }
    return _refusedMemberAction(response);
  } catch (e) {
    AppConfig.debugPrint(
        'BackendApiService.removeConversationMember failed: $e');
    return {'success': false, 'error': e.toString()};
  }
}

/// A route the server does not have answers without an errorCode.
Map<String, dynamic> _refusedMemberAction(http.Response response) {
  String? code;
  try {
    final body = jsonDecode(response.body);
    if (body is Map) code = body['errorCode']?.toString();
  } catch (_) {}
  return {
    'success': false,
    'status': response.statusCode,
    if (code != null) 'errorCode': code,
  };
}

Future<Map<String, dynamic>> _backendApiTransferConversationOwnerImpl(
  BackendApiService service,
  String conversationId,
  String newOwnerWallet, {
  String? userId,
}) async {
  final accountId = (userId ?? '').trim();
  try {
    final response = await service._post(
      Uri.parse(
          '${service.baseUrl}/api/messages/$conversationId/transfer-owner'),
      headers: service._getHeaders(),
      body: jsonEncode(accountId.isNotEmpty
          ? <String, dynamic>{'newOwnerUserId': accountId}
          : <String, dynamic>{'newOwnerWallet': newOwnerWallet}),
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    return _refusedMemberAction(response);
  } catch (e) {
    AppConfig.debugPrint(
        'BackendApiService.transferConversationOwner failed: $e');
    return {'success': false, 'error': e.toString()};
  }
}

Future<Map<String, dynamic>> _backendApiMarkConversationReadImpl(
  BackendApiService service,
  String conversationId,
) async {
  try {
    final response = await service._put(
      Uri.parse('${service.baseUrl}/api/messages/$conversationId/read'),
      headers: service._getHeaders(),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    return {'success': false, 'status': response.statusCode};
  } catch (e) {
    AppConfig.debugPrint('BackendApiService.markConversationRead failed: $e');
    return {'success': false, 'error': e.toString()};
  }
}

Future<Map<String, dynamic>> _backendApiMarkMessageReadImpl(
  BackendApiService service,
  String conversationId,
  String messageId,
) async {
  try {
    final response = await service._put(
      Uri.parse(
          '${service.baseUrl}/api/messages/$conversationId/messages/$messageId/read'),
      headers: service._getHeaders(),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    return {'success': false, 'status': response.statusCode};
  } catch (e) {
    AppConfig.debugPrint('BackendApiService.markMessageRead failed: $e');
    return {'success': false, 'error': e.toString()};
  }
}

Future<Map<String, dynamic>> _backendApiRenameConversationImpl(
  BackendApiService service,
  String conversationId,
  String newTitle,
) async {
  try {
    final response = await service._patch(
      Uri.parse('${service.baseUrl}/api/messages/$conversationId/rename'),
      headers: service._getHeaders(),
      body: jsonEncode({'title': newTitle}),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    throw Exception('Failed to rename conversation: ${response.statusCode}');
  } catch (e) {
    throw Exception('Failed to rename conversation: $e');
  }
}

Future<Map<String, dynamic>> _backendApiDeleteConversationImpl(
  BackendApiService service,
  String conversationId,
) async {
  try {
    final response = await service._delete(
      Uri.parse('${service.baseUrl}/api/messages/$conversationId'),
      headers: service._getHeaders(),
      isIdempotent: true,
    );
    if (response.statusCode == 200 || response.statusCode == 204) {
      if ((response.body).trim().isEmpty) {
        return {'success': true};
      }
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    return {'success': false, 'status': response.statusCode};
  } catch (e) {
    AppConfig.debugPrint('BackendApiService.deleteConversation failed: $e');
    return {'success': false, 'error': e.toString()};
  }
}

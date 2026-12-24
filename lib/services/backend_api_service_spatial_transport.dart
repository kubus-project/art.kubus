part of 'backend_api_service.dart';

extension BackendApiServiceSpatialTransport on BackendApiService {
  Future<ArtworkSpatialHistory> getArtworkSpatialHistory(
    String artworkId,
  ) async {
    final response = await _get(
      Uri.parse(
          '$baseUrl/api/artworks/${Uri.encodeComponent(artworkId)}/spatial'),
      headers: _getHeaders(),
    );
    if (!_isSuccessStatus(response.statusCode)) {
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: '/api/artworks/$artworkId/spatial',
        body: response.body,
      );
    }
    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final data = decoded['data'] is Map
        ? Map<String, dynamic>.from(decoded['data'] as Map)
        : decoded;
    return ArtworkSpatialHistory.fromJson(data);
  }

  Future<Map<String, dynamic>> publishExistingSpatialCid({
    required Map<String, dynamic> spatial,
    required String artworkId,
    String? markerId,
  }) async {
    final response = await _post(
      Uri.parse('$baseUrl/api/publications/spatial/cid'),
      headers: _getHeaders(),
      body: jsonEncode(<String, dynamic>{
        'spatial': spatial,
        'artworkId': artworkId,
        if (markerId != null && markerId.trim().isNotEmpty)
          'markerId': markerId,
      }),
    );
    if (!_isSuccessStatus(response.statusCode)) {
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: '/api/publications/spatial/cid',
        body: response.body,
      );
    }
    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    return decoded['data'] is Map<String, dynamic>
        ? decoded['data'] as Map<String, dynamic>
        : decoded;
  }

  Uri _preparedScanUri(String artworkId, [String suffix = '']) => Uri.parse(
        '$baseUrl/api/publications/spatial/prepared/${Uri.encodeComponent(artworkId)}$suffix',
      );

  PreparedScan _preparedScanResponse(http.Response response, Uri uri) {
    Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      decoded = null;
    }
    if (_isSuccessStatus(response.statusCode) &&
        decoded is Map &&
        decoded['data'] is Map) {
      return PreparedScan.fromJson(
          Map<String, dynamic>.from(decoded['data'] as Map));
    }
    throw BackendApiRequestException(
      statusCode: response.statusCode,
      path: uri.path,
      body: response.body,
    );
  }

  /// The owner's private read of a prepared scan. Never cached on disk.
  Future<PreparedScan> getPreparedScan(String artworkId) async {
    final uri = _preparedScanUri(artworkId);
    return _preparedScanResponse(await _get(uri, headers: _getHeaders()), uri);
  }

  Future<PreparedScan> confirmPreparedScan(
    String artworkId, {
    required String candidateDigest,
    required List<String> filesViewed,
    required bool ownCapture,
  }) async {
    final uri = _preparedScanUri(artworkId, '/confirm');
    return _preparedScanResponse(
        await _post(
          uri,
          headers: _getHeaders(),
          body: jsonEncode(<String, dynamic>{
            'candidateDigest': candidateDigest,
            'filesViewed': filesViewed,
            if (ownCapture) 'ownCapture': true,
          }),
        ),
        uri);
  }

  Future<PreparedScan> declinePreparedScan(
    String artworkId, {
    required String note,
  }) async {
    final uri = _preparedScanUri(artworkId, '/decline');
    return _preparedScanResponse(
        await _post(
          uri,
          headers: _getHeaders(),
          body: jsonEncode(<String, dynamic>{'note': note}),
        ),
        uri);
  }

  /// Where the bytes of [file] are, and the credential that reads them.
  String preparedScanFileUrl(PreparedScanFile file) =>
      '$baseUrl${file.contentPath}';

  Map<String, String> preparedScanFileHeaders() {
    final authorization = _getHeaders()['Authorization'];
    return <String, String>{
      if (authorization != null) 'Authorization': authorization,
    };
  }

  Uri _spatialDraftUri(String artworkId, [String suffix = '']) => Uri.parse(
        '$baseUrl/api/publications/spatial/drafts/${Uri.encodeComponent(artworkId)}$suffix',
      );

  SpatialUploadDraft? _spatialDraftResponse(http.Response response, Uri uri) {
    if (!_isSuccessStatus(response.statusCode)) {
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: uri.path,
        body: response.body,
      );
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    if (body['success'] != true || !body.containsKey('data')) {
      throw const FormatException('Invalid spatial draft upload response');
    }
    final data = body['data'];
    return data == null
        ? null
        : SpatialUploadDraft.fromJson(data as Map<String, dynamic>);
  }

  Future<SpatialUploadDraft?> getSpatialUploadDraft(String artworkId) async {
    final uri = _spatialDraftUri(artworkId);
    return _spatialDraftResponse(await _get(uri), uri);
  }

  Future<SpatialUploadDraft> createSpatialUploadDraft({
    required String artworkId,
    required String fileName,
    required String format,
    required int sizeBytes,
    required String sha256,
  }) async {
    final uri = _spatialDraftUri(artworkId);
    final response = await _post(
      uri,
      body: jsonEncode({
        'fileName': fileName,
        'format': format,
        'sizeBytes': sizeBytes,
        'sha256': sha256,
      }),
    );
    return _spatialDraftResponse(response, uri) ??
        (throw const FormatException('Missing spatial draft upload'));
  }

  Future<SpatialUploadDraft> uploadSpatialDraftChunk({
    required SpatialUploadDraft draft,
    required Uint8List bytes,
  }) async {
    final uri = _spatialDraftUri(
      draft.artworkId,
      '/${Uri.encodeComponent(draft.id)}/chunks/${draft.receivedBytes}',
    );
    final response = await _request(
      'PUT',
      uri,
      headers: {..._getHeaders(), 'Content-Type': 'application/octet-stream'},
      body: bytes,
      timeout: const Duration(seconds: 90),
    );
    final updated = _spatialDraftResponse(response, uri);
    if (updated == null ||
        updated.id != draft.id ||
        updated.artworkId != draft.artworkId ||
        updated.sizeBytes != draft.sizeBytes ||
        updated.sha256 != draft.sha256 ||
        updated.receivedBytes != draft.receivedBytes + bytes.length) {
      throw const FormatException('Invalid spatial draft upload progress');
    }
    return updated;
  }

  Uri _spatialDraftAction(SpatialUploadDraft draft, String action) =>
      _spatialDraftUri(
          draft.artworkId, '/${Uri.encodeComponent(draft.id)}/$action');

  Future<Map<String, dynamic>> getSpatialDraftReview(
      SpatialUploadDraft draft) async {
    final uri = _spatialDraftAction(draft, 'submission');
    return _spatialReviewResponse(await _get(uri), uri);
  }

  Future<void> submitSpatialDraft(
      SpatialUploadDraft draft, Map<String, dynamic> input) async {
    final uri = _spatialDraftAction(draft, 'submission');
    final response = await _post(uri, body: jsonEncode(input));
    _spatialReviewResponse(response, uri);
  }

  Map<String, dynamic> _spatialReviewResponse(http.Response response, Uri uri) {
    if (!_isSuccessStatus(response.statusCode)) {
      throw BackendApiRequestException(
          statusCode: response.statusCode, path: uri.path, body: response.body);
    }
    return (jsonDecode(response.body) as Map<String, dynamic>)['data']
        as Map<String, dynamic>;
  }

  Future<void> retireSpatialDraft(
      SpatialUploadDraft draft, String submissionId, int revision) async {
    final uri = _spatialDraftAction(draft, 'retire');
    final response = await _post(uri,
        body: jsonEncode({
          'expectedSubmissionId': submissionId,
          'expectedRevision': revision,
        }));
    if (!_isSuccessStatus(response.statusCode)) {
      throw BackendApiRequestException(
          statusCode: response.statusCode, path: uri.path, body: response.body);
    }
  }

  /// The owner's private preview bytes. [lightweight] fetches the candidate's
  /// smaller companion (`?variant=lightweight`) instead of the full file.
  Future<Uint8List> getSpatialDraftPreview(
    SpatialUploadDraft draft, {
    bool lightweight = false,
  }) async {
    final companion = draft.lightweight;
    if (lightweight && companion == null) {
      throw ArgumentError('Draft has no lightweight preview');
    }
    final uri = lightweight
        ? _spatialDraftAction(draft, 'preview')
            .replace(queryParameters: const {'variant': 'lightweight'})
        : _spatialDraftAction(draft, 'preview');
    final expected = lightweight ? companion!.sizeBytes : draft.sizeBytes;
    final response = await _get(uri, timeout: const Duration(minutes: 2));
    if (!_isSuccessStatus(response.statusCode) ||
        response.bodyBytes.length != expected) {
      throw BackendApiRequestException(
          statusCode: response.statusCode, path: uri.path, body: '');
    }
    return response.bodyBytes;
  }

  Uri _spatialSourceUri(String artworkId, [String suffix = '']) =>
      _spatialDraftUri(artworkId, '/sources$suffix');

  Future<SpatialSourceIntake?> getSpatialSourceIntake(String artworkId) async {
    final uri = _spatialSourceUri(artworkId);
    final response = await _get(uri);
    if (response.statusCode == 404) return null;
    return SpatialSourceIntake.fromJson(_spatialReviewResponse(response, uri));
  }

  Future<String> startSpatialSourceWorkspace(String artworkId) async {
    final uri = _spatialSourceUri(artworkId);
    final response = await _post(uri,
        body: jsonEncode({'providerDisclosureConfirmed': true}));
    return _spatialReviewResponse(response, uri)['id'] as String;
  }

  Future<SpatialSourceFile> stageSpatialSourceFile(
      String artworkId, String workspaceId,
      {required String fileName,
      required String format,
      required int size,
      required String sha256}) async {
    final uri = _spatialSourceUri(
        artworkId, '/${Uri.encodeComponent(workspaceId)}/files');
    final response = await _post(uri,
        body: jsonEncode({
          'fileName': fileName,
          'format': format,
          'sizeBytes': size,
          'sha256': sha256,
        }));
    return SpatialSourceFile.fromJson(_spatialReviewResponse(response, uri));
  }

  Future<SpatialSourceFile> appendSpatialSourceFile(String artworkId,
      String workspaceId, SpatialSourceFile file, Uint8List bytes) async {
    final uri = _spatialSourceUri(artworkId,
        '/${Uri.encodeComponent(workspaceId)}/files/${Uri.encodeComponent(file.id)}/chunks/${file.received}');
    final response = await _request('PUT', uri,
        headers: {..._getHeaders(), 'Content-Type': 'application/octet-stream'},
        body: bytes,
        timeout: const Duration(minutes: 2));
    final update =
        SpatialSourceFile.fromJson(_spatialReviewResponse(response, uri));
    if (update.id != file.id ||
        update.sha256 != file.sha256 ||
        update.size != file.size ||
        update.received != file.received + bytes.length) {
      throw const FormatException('Unexpected spatial source upload progress');
    }
    return update;
  }

  Future<void> deleteSpatialSourceWorkspace(
      String artworkId, String workspaceId,
      {String? fileId}) async {
    final workspace = '/${Uri.encodeComponent(workspaceId)}';
    final uri = _spatialSourceUri(
        artworkId,
        fileId == null
            ? workspace
            : '$workspace/files/${Uri.encodeComponent(fileId)}');
    final response = await _request('DELETE', uri);
    if (!_isSuccessStatus(response.statusCode)) {
      throw BackendApiRequestException(
          statusCode: response.statusCode, path: uri.path, body: response.body);
    }
  }

  Uri _spatialReconstructionUri(String artworkId, [String suffix = '']) =>
      _spatialDraftUri(artworkId, '/reconstructions$suffix');

  Future<SpatialReconstructionStatus?> getSpatialReconstruction(
      String artworkId) async {
    final uri = _spatialReconstructionUri(artworkId);
    final response = await _get(uri);
    if (response.statusCode == 404) return null;
    return SpatialReconstructionStatus.fromJson(
        _spatialReviewResponse(response, uri));
  }

  Future<SpatialProcessingOffer> getSpatialProcessingOffer(
      String artworkId, String workspaceId) async {
    final uri = _spatialReconstructionUri(artworkId, '/processing-offer')
        .replace(queryParameters: {'workspaceId': workspaceId});
    final response = await _get(uri);
    return SpatialProcessingOffer.fromJson(
        _spatialReviewResponse(response, uri));
  }

  /// Starts an attempt over the workspace revision the artist last saw.
  Future<SpatialReconstruction> startSpatialReconstruction(String artworkId,
      String workspaceId, int revision, SpatialProcessingOffer offer) async {
    final uri = _spatialReconstructionUri(artworkId);
    final response = await _post(uri,
        body: jsonEncode({
          'workspaceId': workspaceId,
          'expectedRevision': revision,
          'processingPermission': {
            'accepted': true,
            'version': offer.version,
            'binding': offer.binding,
          },
        }));
    return SpatialReconstruction.fromJson(
        _spatialReviewResponse(response, uri));
  }

  Future<SpatialReconstruction> cancelSpatialReconstruction(
      String artworkId, String reconstructionId) async {
    final uri = _spatialReconstructionUri(
        artworkId, '/${Uri.encodeComponent(reconstructionId)}/cancel');
    final response =
        await _post(uri, body: jsonEncode(const <String, Object>{}));
    return SpatialReconstruction.fromJson(
        _spatialReviewResponse(response, uri));
  }

  Future<SpatialUploadDraft> getSpatialReconstructionCandidate(
      String artworkId, String reconstructionId) async {
    final uri = _spatialReconstructionUri(
        artworkId, '/${Uri.encodeComponent(reconstructionId)}/candidate');
    final response = await _get(uri);
    return SpatialUploadDraft.fromJson(_spatialReviewResponse(response, uri));
  }

  Uri _spatialMaskReviewUri(String reconstructionId, [String suffix = '']) =>
      Uri.parse('$baseUrl/api/spatial/reconstructions/'
          '${Uri.encodeComponent(reconstructionId)}/mask-review$suffix');

  /// The artist's mask review of one attempt. Images are listed only while the
  /// review awaits a decision.
  ///
  /// Like the image read, it never repeats on another host. The bearer goes to
  /// this API's review route only, so a server error from this host is an
  /// error, not a reason to send the same bearer to another host.
  Future<SpatialMaskReviewSet> getSpatialMaskReview(
      String reconstructionId) async {
    final uri = _spatialMaskReviewUri(reconstructionId);
    final response = await _request(
      'GET',
      uri,
      isIdempotent: true,
    );
    return SpatialMaskReviewSet.fromJson(_spatialReviewResponse(response, uri));
  }

  /// The address of one picture of the review, as the artist's read gave it.
  ///
  /// The read names every picture's address with the set in its `set` query
  /// parameter. The address is used only when it is this API's own review route
  /// for this picture and this set: a relative address with the same path and
  /// exactly `set=<reviewSet>`. Anything else is refused before a request is
  /// sent, so the bearer token never goes to an address the read did not give
  /// for this picture, and a picture is never asked for on a set the decisions
  /// were not made on.
  Uri _spatialMaskReviewImageUri(
    String reconstructionId, {
    required String given,
    required String kind,
    required String name,
    required String reviewSet,
  }) {
    final expected = _spatialMaskReviewUri(
            reconstructionId, '/images/$kind/${Uri.encodeComponent(name)}')
        .replace(queryParameters: {'set': reviewSet});
    final returned = Uri.tryParse(given);
    if (returned == null ||
        returned.hasScheme ||
        returned.hasAuthority ||
        returned.hasFragment ||
        returned.path != expected.path ||
        returned.query != expected.query) {
      throw ArgumentError.value(given, 'url');
    }
    return expected;
  }

  /// One image of the review as JPEG bytes, for the screen's memory only.
  ///
  /// The address is the one the artist's read gave for this picture, checked by
  /// [_spatialMaskReviewImageUri], so the bearer token only ever goes to this
  /// API's own review route. The body is bounded to the backend's image limit
  /// and dropped when the session that asked for it has moved on.
  ///
  /// [reviewSet] is the digest of the set the picture is read for. The backend
  /// answers 409 once the Node has replaced the set, so a picture of an earlier
  /// set is never shown beside decisions made on the set it belongs to.
  Future<Uint8List> getSpatialMaskReviewImage(
    String reconstructionId, {
    required String url,
    required String kind,
    required String name,
    required String reviewSet,
  }) async {
    if (kind != 'thumb' && kind != 'original') {
      throw ArgumentError.value(kind, 'kind');
    }
    // Refused before anything is sent: a picture with no set to name is not
    // fetched at all.
    if (!isSpatialMaskSetDigest(reviewSet)) {
      throw ArgumentError.value(reviewSet, 'reviewSet');
    }
    final uri = _spatialMaskReviewImageUri(
      reconstructionId,
      given: url,
      kind: kind,
      name: name,
      reviewSet: reviewSet,
    );
    await ensureAuthLoaded();
    final token = (_authToken ?? '').trim();
    if (token.isEmpty) throw StateError('Authentication required');
    // Checked per chunk, and once more after the request. The session is the
    // account, not the bearer: see _isSameSession.
    bool isCurrent() => _isSameSession(token);
    final response = await _request(
      'GET',
      uri,
      includeAuth: true,
      isIdempotent: true,
      timeout: const Duration(seconds: 30),
      boundedBody: _BoundedBodyRequest(
        maxBytes: 1024 * 1024,
        isCurrent: isCurrent,
      ),
    );
    if (!isCurrent()) throw StateError('Authentication session changed');
    if (response.statusCode != 200) {
      // The body is kept: its code tells a replaced set from any other refusal.
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: uri.path,
        body: response.body,
      );
    }
    final contentType = (response.headers['content-type'] ?? '').toLowerCase();
    final cacheControl =
        (response.headers['cache-control'] ?? '').toLowerCase();
    if (!contentType.startsWith('image/jpeg')) {
      throw const FormatException('Unsupported mask review image type');
    }
    if (!cacheControl.contains('private') ||
        !cacheControl.contains('no-store')) {
      throw const FormatException('Mask review image is cacheable');
    }
    if (response.bodyBytes.isEmpty) {
      throw const FormatException('Invalid mask review image size');
    }
    return response.bodyBytes;
  }

  /// Sends the artist's decisions. The backend answers `decided`, or `applied`
  /// once the Node has applied these same decisions: an identical repost gets
  /// the stored state back. Any other answer is refused here, so the screen
  /// never reads success it did not get.
  ///
  /// The decisions have their own route, `.../mask-review/decisions`. The bare
  /// review route takes only the read, so a POST there has no handler and would
  /// answer 404 on every try.
  ///
  /// The body must name the set the choices were made on. Without that digest
  /// nothing is sent, so a decision can never reach the backend unbound to a
  /// set.
  Future<void> submitSpatialMaskReview(
    String reconstructionId,
    Map<String, dynamic> decisions,
  ) async {
    final digest = decisions['manifestSha256'];
    if (digest is! String || !isSpatialMaskSetDigest(digest)) {
      throw ArgumentError.value(digest, 'manifestSha256');
    }
    final uri = _spatialMaskReviewUri(reconstructionId, '/decisions');
    final response = await _post(uri, body: jsonEncode(decisions));
    final data = _spatialReviewResponse(response, uri);
    // A first response lost on the way and an identical second send are the
    // same decision, so 'applied' must not read as a failed send.
    final state = data['state'];
    if (state != 'decided' && state != 'applied') {
      throw const FormatException('Unexpected mask review decision response');
    }
  }

  Future<void> deleteSpatialUploadDraft(SpatialUploadDraft draft) async {
    final uri =
        _spatialDraftUri(draft.artworkId, '/${Uri.encodeComponent(draft.id)}');
    final response = await _request('DELETE', uri);
    if (!_isSuccessStatus(response.statusCode)) {
      throw BackendApiRequestException(
        statusCode: response.statusCode,
        path: uri.path,
        body: response.body,
      );
    }
  }
}

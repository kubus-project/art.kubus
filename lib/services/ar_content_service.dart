import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/storage_provider.dart';
import 'art_content_service.dart';

/// Service for managing AR content with IPFS/HTTP support
class ARContentService {
  static const String _storageProviderKey = 'storage_provider_preference';

  /// Get preferred storage provider
  static Future<StorageProvider> getPreferredStorageProvider() async {
    final prefs = await SharedPreferences.getInstance();
    final providerName = prefs.getString(_storageProviderKey) ?? 'hybrid';
    return StorageProvider.values.firstWhere(
      (e) => e.name == providerName,
      orElse: () => StorageProvider.hybrid,
    );
  }

  static String _targetStorageFor(
    StorageProvider provider,
  ) {
    switch (provider) {
      case StorageProvider.ipfs:
        return 'ipfs';
      case StorageProvider.http:
        return 'http';
      case StorageProvider.hybrid:
        // Ask the backend for hybrid storage when supported.
        return 'hybrid';
    }
  }

  static Future<String?> _uploadViaBackendStorage(
    Uint8List data,
    String filename, {
    Map<String, dynamic>? metadata,
    required String targetStorage,
  }) async {
    final uploadMetadata = <String, dynamic>{
      if (metadata != null) ...metadata,
      'fileType': 'model',
      'storageIntent': targetStorage,
    };
    return ArtContentService.uploadMedia(
      data,
      filename,
      metadata: uploadMetadata,
      targetStorage: targetStorage,
    );
  }

  /// Upload content using preferred storage provider
  static Future<Map<String, String?>> uploadContent(
    Uint8List data,
    String filename, {
    Map<String, dynamic>? metadata,
  }) async {
    final provider = await getPreferredStorageProvider();
    final results = <String, String?>{
      'cid': null,
      'url': null,
    };

    // The client never sends Pinata credentials; backend storage owns IPFS pinning.
    switch (provider) {
      case StorageProvider.ipfs:
        results['url'] = await _uploadViaBackendStorage(
          data,
          filename,
          metadata: metadata,
          targetStorage: _targetStorageFor(provider),
        );
        break;

      case StorageProvider.http:
        results['url'] = await _uploadViaBackendStorage(
          data,
          filename,
          metadata: metadata,
          targetStorage: _targetStorageFor(provider),
        );
        break;

      case StorageProvider.hybrid:
        results['url'] = await _uploadViaBackendStorage(
          data,
          filename,
          metadata: metadata,
          targetStorage: _targetStorageFor(provider),
        );
        break;
    }

    return results;
  }
}

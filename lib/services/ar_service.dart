import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:path_provider/path_provider.dart';
import 'package:http/http.dart' as http;
import 'storage_config.dart';
import 'telemetry/telemetry_service.dart';

/// Professional AR Service using Google ARCore Scene Viewer and ARKit Quick Look
/// Supports IPFS models via HTTP gateways
class ARService {
  static final ARService _instance = ARService._internal();
  factory ARService() => _instance;
  ARService._internal();

  /// Launch ARCore Scene Viewer (Android) or AR Quick Look (iOS) with a 3D model
  ///
  /// [modelUrl] - URL to the .glb or .gltf model (can be IPFS URL)
  /// [title] - Title of the artwork
  /// [link] - Optional link for more info
  /// [sound] - Optional sound URL
  Future<bool> launchARViewer({
    required String modelUrl,
    String? title,
    String? link,
    String? sound,
  }) async {
    try {
      // Resolve IPFS/relative URLs via centralized storage config
      final resolvedUrl = StorageConfig.resolveUrl(modelUrl) ?? modelUrl;

      // For Android: Use ARCore Scene Viewer
      if (Platform.isAndroid) {
        return await _launchAndroidARViewer(
          resolvedUrl: resolvedUrl,
          title: title,
          link: link,
          sound: sound,
        );
      }

      // For iOS: Use AR Quick Look
      else if (Platform.isIOS) {
        return await _launchIOSARViewer(
          resolvedUrl: resolvedUrl,
          title: title,
        );
      }

      return false;
    } catch (e) {
      debugPrint('Error launching AR viewer: $e');
      return false;
    }
  }

  /// Launch Android ARCore Scene Viewer
  Future<bool> _launchAndroidARViewer({
    required String resolvedUrl,
    String? title,
    String? link,
    String? sound,
  }) async {
    final Uri arUri = Uri.parse('intent://arvr.google.com/scene-viewer/1.0'
        '?file=$resolvedUrl'
        '${title != null ? '&title=${Uri.encodeComponent(title)}' : ''}'
        '${link != null ? '&link=${Uri.encodeComponent(link)}' : ''}'
        '${sound != null ? '&sound=${Uri.encodeComponent(sound)}' : ''}'
        '&mode=ar_preferred'
        '&resizable=true'
        '#Intent;'
        'scheme=https;'
        'package=com.google.android.googlequicksearchbox;'
        'action=android.intent.action.VIEW;'
        'S.browser_fallback_url=https://developers.google.com/ar;'
        'end;');

    if (await canLaunchUrl(arUri)) {
      final launched = await launchUrl(
        arUri,
        mode: LaunchMode.externalApplication,
      );
      if (launched) {
        unawaited(TelemetryService().trackArSessionStart());
      }
      return launched;
    }
    return false;
  }

  /// Launch iOS AR Quick Look
  Future<bool> _launchIOSARViewer({
    required String resolvedUrl,
    String? title,
  }) async {
    try {
      // Download model to temp directory for iOS (requires USDZ format)
      final tempDir = await getTemporaryDirectory();
      final modelPath = '${tempDir.path}/model.usdz';

      // Download the model
      final response = await http.get(Uri.parse(resolvedUrl));
      if (response.statusCode == 200) {
        final file = File(modelPath);
        await file.writeAsBytes(response.bodyBytes);

        final Uri arUri = Uri.parse('file://$modelPath');
        if (await canLaunchUrl(arUri)) {
          final launched = await launchUrl(
            arUri,
            mode: LaunchMode.externalApplication,
          );
          if (launched) {
            unawaited(TelemetryService().trackArSessionStart());
          }
          return launched;
        }
      }
      return false;
    } catch (e) {
      debugPrint('Error launching iOS AR viewer: $e');
      return false;
    }
  }

  /// Open Google Play to install ARCore
  Future<void> installARCore() async {
    if (Platform.isAndroid) {
      final uri = Uri.parse('market://details?id=com.google.ar.core');
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    }
  }
}

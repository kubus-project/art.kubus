import '../models/dao.dart';
import 'telemetry/telemetry_uuid.dart';
import '../utils/stable_json.dart';

class DAOSignedEnvelopeService {
  const DAOSignedEnvelopeService();

  Future<DAOSignedEnvelope> signEnvelope({
    required DAOSignedActionType actionType,
    required String walletAddress,
    required Future<String> Function(String message) signMessage,
    required Map<String, dynamic> payload,
    Map<String, dynamic>? references,
    String? referenceId,
  }) async {
    final normalizedPayload = stableJson(payload) as Map<String, dynamic>;
    final normalizedReferences =
        stableJson(references ?? const {}) as Map<String, dynamic>;
    final resolvedTimestamp = DateTime.now().toUtc();
    final envelope = DAOSignedEnvelope.unsigned(
      actionId: TelemetryUuid.v4(),
      actionType: actionType,
      walletAddress: walletAddress.trim(),
      publicKey: walletAddress.trim(),
      timestamp: resolvedTimestamp,
      nonce: TelemetryUuid.v4(),
      payload: normalizedPayload,
      references: normalizedReferences,
      referenceId: referenceId,
    );
    final signature =
        await signMessage(stableJsonEncode(envelope.toSigningPayloadJson()));
    return envelope.withSignature(signature);
  }
}

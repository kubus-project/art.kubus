part of 'artwork_detail_page.dart';

extension _Visit on _ArtworkDetailState {
  Widget _buildPoapInfoCard(Artwork artwork) {
    final l10n = AppLocalizations.of(context)!;
    final metadata = artwork.metadata;
    if (metadata == null) return const SizedBox.shrink();
    final raw = metadata['poap'] ?? {};
    if (raw is! Map) return const SizedBox.shrink();

    final poap = Map<String, dynamic>.from(raw);
    final enabled = poap['enabled'] == true ||
        poap['poapEnabled'] == true ||
        poap['poap_enabled'] == true;
    final eventId = (poap['eventId'] ?? poap['poapEventId'] ?? poap['event_id'])
        ?.toString()
        .trim();
    final claimUrl =
        (poap['claimUrl'] ?? poap['poapClaimUrl'] ?? poap['claim_url'])
            ?.toString()
            .trim();
    final rewardAmount = poap['rewardAmount'] ?? poap['poapRewardAmount'];
    final validFromRaw =
        (poap['validFrom'] ?? poap['poapValidFrom'])?.toString();
    final validToRaw = (poap['validTo'] ?? poap['poapValidTo'])?.toString();
    final validFrom =
        validFromRaw != null ? DateTime.tryParse(validFromRaw) : null;
    final validTo = validToRaw != null ? DateTime.tryParse(validToRaw) : null;

    final hasReference = (eventId != null && eventId.isNotEmpty) ||
        (claimUrl != null && claimUrl.isNotEmpty);
    if (!enabled && !hasReference) return const SizedBox.shrink();

    final type = KubusFamilyType.of(context);
    String date(DateTime time) =>
        DateFormat.yMMMd(l10n.localeName).format(time.toLocal());
    final uri = Uri.tryParse(claimUrl ?? '');
    return _stack([
      const SizedBox(height: 34),
      Text(l10n.exhibitionDetailPoapTitle, style: type.rowTitle),
      Text(l10n.workRecordHint, style: type.small),
      if (AppConfig.web3Enabled && rewardAmount != null)
        Text(
            l10n.exhibitionDetailAttendanceRewardPending(
                rewardAmount.toString()),
            style: type.small),
      if (validFrom != null && validTo != null)
        Text(l10n.workRecordRange(date(validFrom), date(validTo)),
            style: type.small)
      else if (validFrom != null)
        Text(l10n.workRecordFrom(date(validFrom)), style: type.small)
      else if (validTo != null)
        Text(l10n.workRecordTo(date(validTo)), style: type.small),
      if (eventId != null && eventId.isNotEmpty)
        Text('${l10n.workRecordEvent} $eventId', style: type.small),
      // The claim link leaves the app for a wallet page: web only.
      if (AppConfig.web3Enabled &&
          uri != null &&
          uri.host.isNotEmpty &&
          ['https', 'http'].contains(uri.scheme))
        _action(
            context,
            'attendance-record',
            KubusGlyph.external,
            l10n.workRecordOpen,
            () => launchUrl(uri, mode: LaunchMode.externalApplication),
            text: l10n.workRecordOpen)
    ]);
  }

  Widget _buildAttendanceConfirmSection(Artwork artwork, double width) {
    if (!AppConfig.isFeatureEnabled('attendance')) {
      return const SizedBox.shrink();
    }

    final markerIdCandidate =
        (widget.attendanceMarkerId ?? artwork.arMarkerId)?.toString().trim();
    if (markerIdCandidate == null || markerIdCandidate.isEmpty) {
      return const SizedBox.shrink();
    }

    final isSignedIn = context.watch<ProfileProvider>().isSignedIn;
    if (!isSignedIn) {
      return const SizedBox.shrink();
    }

    return Consumer<AttendanceProvider>(
        builder: (context, attendanceProvider, _) {
      final session = _capturePageSession();
      final l10n = AppLocalizations.of(context)!;
      final state = attendanceProvider.stateFor(markerIdCandidate);
      final proximity = state.proximity;
      if (proximity == null || !state.canAttemptConfirm) {
        return const SizedBox.shrink();
      }

      if (state.challenge == null &&
          !state.isFetchingChallenge &&
          _prefetchedAttendanceMarkerId != markerIdCandidate) {
        _prefetchedAttendanceMarkerId = markerIdCandidate;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_pageSessionStillHolds(session)) return;
          unawaited(
            attendanceProvider
                .ensureChallenge(markerIdCandidate)
                .catchError((_) => null),
          );
        });
      }
      final isConfirming = state.isConfirming;
      final alreadyAttended = state.challenge?.alreadyAttended == true;

      final label = isConfirming
          ? l10n.workVisitBusy
          : alreadyAttended
              ? l10n.workVisitAlready
              : l10n.workVisit;
      return _stack([
        const SizedBox(height: 21),
        Text(l10n.workVisitHint,
            key: const Key('visit-hint'),
            style: KubusFamilyType.of(context).small),
        const SizedBox(height: 13),
        SizedBox(
            width: width,
            child: _action(
                context,
                'visit',
                KubusGlyph.check,
                label,
                isConfirming ||
                        alreadyAttended ||
                        _pendingAttendanceTokens.containsKey(markerIdCandidate)
                    ? null
                    : () => _confirmAttendance(
                        markerId: markerIdCandidate, artwork: artwork),
                text: label,
                outline: true))
      ]);
    });
  }

  Future<void> _confirmAttendance({
    required String markerId,
    required Artwork artwork,
  }) async {
    if (_pendingAttendanceTokens.containsKey(markerId)) return;
    final session = _capturePageSession();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final l10n = AppLocalizations.of(context)!;

    final attendanceProvider = context.read<AttendanceProvider>();
    final state = attendanceProvider.stateFor(markerId);
    final proximity = state.proximity;

    if (proximity == null ||
        !state.hasFreshProximity ||
        !proximity.withinRadius) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.workVisitCloser)),
        tone: KubusSnackBarTone.warning,
      );
      return;
    }

    final requestToken = Object();
    _pendingAttendanceTokens[markerId] = requestToken;
    _update(() {});
    try {
      final result = await attendanceProvider.confirmAttendance(markerId);
      if (!mounted || !_pageSessionStillHolds(session)) return;

      if (result == null) {
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(l10n.workVisitFailed),
          ),
          tone: KubusSnackBarTone.warning,
        );
        return;
      }

      final kub8 = result.kub8;
      final rawAmount = kub8?['awardedAmount'] ?? kub8?['awarded_amount'];
      final awarded = rawAmount is num
          ? rawAmount.toDouble()
          : double.tryParse('${rawAmount ?? ''}');

      final poap = result.poap;
      final poapStatus = (poap?['status'] ?? '').toString().trim();
      final claimUrl =
          (poap?['claimUrl'] ?? poap?['claim_url'])?.toString().trim();

      final wasIdempotent =
          result.attendanceRecorded != true && result.viewedAdded != true;
      final parts = <String>[
        wasIdempotent ? l10n.workVisitAlready : l10n.workVisitConfirmed,
      ];
      if (AppConfig.web3Enabled && awarded != null && awarded > 0) {
        parts.add(
          l10n.exhibitionDetailAttendanceRewardPending(
            awarded.toStringAsFixed(awarded % 1 == 0 ? 0 : 1),
          ),
        );
      }
      if (poapStatus.isNotEmpty &&
          poapStatus != 'none' &&
          poapStatus != 'not_configured') {
        parts.add('${l10n.exhibitionDetailPoapTitle}: $poapStatus');
      }

      SnackBarAction? action;
      if (AppConfig.web3Enabled && claimUrl != null && claimUrl.isNotEmpty) {
        final uri = Uri.tryParse(claimUrl);
        if (uri != null &&
            uri.host.isNotEmpty &&
            (uri.scheme == 'https' || uri.scheme == 'http')) {
          action = SnackBarAction(
            label: l10n.exhibitionDetailPoapClaimAction,
            onPressed: () =>
                unawaited(launchUrl(uri, mode: LaunchMode.externalApplication)),
          );
        }
      }

      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(parts.join(' · ')),
          action: action,
          duration: const Duration(seconds: 4),
        ),
        tone: KubusSnackBarTone.success,
      );

      unawaited(
        context.read<ArtworkProvider>().refreshArtwork(artwork.id).catchError((
          e,
        ) {
          AppConfig.debugPrint('ArtDetailScreen: refreshArtwork failed: $e');
          return null;
        }),
      );
      unawaited(
        context.read<TaskProvider>().refreshAchievementsForCurrentUser(),
      );
    } on BackendApiRequestException catch (e) {
      if (!mounted || !_pageSessionStillHolds(session)) return;
      final authRequired = e.statusCode == 401 || e.statusCode == 403;
      String? backendMessage;
      if (!authRequired) {
        try {
          final raw = (e.body ?? '').trim();
          if (raw.isNotEmpty) {
            final decoded = jsonDecode(raw);
            if (decoded is Map<String, dynamic>) {
              final msg = (decoded['error'] ?? decoded['message'] ?? '')
                  .toString()
                  .trim();
              if (msg.isNotEmpty) backendMessage = msg;
            }
          }
        } catch (_) {
          // ignore
        }
      }

      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            authRequired
                ? l10n.workVisitSignIn
                : (backendMessage ??
                    '${l10n.commonSomethingWentWrong} (${e.statusCode})'),
          ),
          action: authRequired
              ? SnackBarAction(
                  label: l10n.commonSignIn,
                  onPressed: () {
                    navigator.pushNamed(
                      '/sign-in',
                      arguments: {
                        'redirectRoute': _publicReturnRoute(context),
                        'redirectArguments': {
                          'artworkId': artwork.id,
                          'attendanceMarkerId': markerId,
                        },
                      },
                    );
                  },
                )
              : null,
        ),
        tone:
            authRequired ? KubusSnackBarTone.warning : KubusSnackBarTone.error,
      );
    } catch (_) {
      if (!mounted || !_pageSessionStillHolds(session)) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonSomethingWentWrong)),
        tone: KubusSnackBarTone.error,
      );
    } finally {
      if (identical(_pendingAttendanceTokens[markerId], requestToken)) {
        _pendingAttendanceTokens.remove(markerId);
      }
      if (_pageSessionStillHolds(session)) _update(() {});
    }
  }
}

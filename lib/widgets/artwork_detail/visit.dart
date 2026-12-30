part of 'artwork_detail_page.dart';

Widget? _desktopShellScreenFor(BuildContext context) {
  final subScreen = context.findAncestorWidgetOfExactType<DesktopSubScreen>();
  if (subScreen != null) return subScreen;

  Widget? screen;
  context.visitAncestorElements((element) {
    if (element.widget is DesktopPageHead) {
      screen = element.widget;
      return false;
    }
    return true;
  });
  return screen;
}

extension _Visit on _ArtworkDetailState {
  bool _shellEntryIsCurrent(
    DesktopShellScope currentShell,
    Object? entry,
    Widget? screen,
  ) {
    final isCurrentScreen = currentShell.isCurrentScreen;
    if (entry != null && screen != null && isCurrentScreen != null) {
      return isCurrentScreen(screen);
    }
    return identical(currentShell.currentScreenIdentity, entry);
  }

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
        KubusDateFormat.dMMMy(l10n.localeName).format(time.toLocal());
    final uri = Uri.tryParse(claimUrl ?? '');
    return _stack([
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

  String? _attendanceMarkerOf(Artwork artwork) {
    if (!AppConfig.isFeatureEnabled('attendance')) return null;
    final id =
        (widget.attendanceMarkerId ?? artwork.arMarkerId)?.toString().trim();
    return id == null || id.isEmpty ? null : id;
  }

  /// Whether the reader stands at the work and has not confirmed it yet. Then
  /// confirming is the page's first action: nobody needs the way to the place
  /// they are at.
  bool _canConfirmHere(BuildContext context, Artwork artwork) {
    final id = _attendanceMarkerOf(artwork);
    if (id == null || !context.watch<ProfileProvider>().isSignedIn) {
      return false;
    }
    final state = context.watch<AttendanceProvider?>()?.stateFor(id);
    return state != null &&
        state.canOfferConfirm &&
        state.challenge?.alreadyAttended != true;
  }

  /// With [opening] the control among the page's first actions; without it the
  /// quiet line further down that says the visit is already recorded.
  Widget _buildAttendanceConfirmSection(Artwork artwork, double width,
      {bool opening = false}) {
    final markerIdCandidate = _attendanceMarkerOf(artwork);
    if (markerIdCandidate == null) return const SizedBox.shrink();

    _restoreVisitFocusAfterShellReturn(markerIdCandidate);

    final isSignedIn = context.watch<ProfileProvider>().isSignedIn;
    if (!isSignedIn) {
      return const SizedBox.shrink();
    }

    return Consumer<AttendanceProvider>(
        builder: (context, attendanceProvider, _) {
      final session = _capturePageSession();
      final l10n = AppLocalizations.of(context)!;
      final state = attendanceProvider.stateFor(markerIdCandidate);
      if (!state.canOfferConfirm) {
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
      if (opening == alreadyAttended) return const SizedBox.shrink();

      final label = isConfirming
          ? l10n.workVisitBusy
          : alreadyAttended
              ? l10n.workVisitAlready
              : l10n.workVisit;
      return Focus(
          focusNode: _visitFocus,
          skipTraversal: true,
          child: _stack([
            if (!alreadyAttended) ...[
              Text(l10n.workVisitHint,
                  key: const Key('visit-hint'),
                  style: KubusFamilyType.of(context).small),
              const SizedBox(height: 13),
            ],
            if (opening)
              KubusButton(
                  key: const ValueKey('work-visit'),
                  label: label,
                  glyph: KubusGlyph.check,
                  isFullWidth: true,
                  form: true,
                  horizontalPadding: KubusSpace.s8,
                  onPressed: isConfirming ||
                          _pendingAttendanceTokens
                              .containsKey(markerIdCandidate)
                      ? null
                      : () => _confirmAttendance(
                          markerId: markerIdCandidate, artwork: artwork))
            else
              // The longer "already recorded" widens the frame, not the lines.
              Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: ConstrainedBox(
                      constraints: BoxConstraints(minWidth: width),
                      child: _action(
                          context, 'visit', KubusGlyph.check, label, null,
                          text: label, outline: true)))
          ]));
    });
  }

  void _restoreVisitFocusAfterShellReturn(String markerId) {
    final shell = DesktopShellScope.of(context);
    if (shell == null) return;
    final bucket = PageStorage.maybeOf(context);
    if (bucket == null) return;

    final identifier = 'work-visit-focus:${widget.artworkId}:$markerId';
    if (bucket.readState(context, identifier: identifier) != true) return;
    bucket.writeState(context, false, identifier: identifier);
    final entry = shell.currentScreenIdentity;
    if (entry == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!identical(
        DesktopShellScope.of(context)?.currentScreenIdentity,
        entry,
      )) {
        return;
      }
      _visitFocus.requestFocus();
    });
  }

  void _openFound(
    AttendanceConfirmDto result,
    Artwork artwork,
    String markerId,
  ) {
    final visit = _visitFocus;
    final shell = DesktopShellScope.of(context);
    final bucket = shell == null ? null : PageStorage.maybeOf(context);
    final route = ModalRoute.of(context);
    final focusIdentifier = 'work-visit-focus:${widget.artworkId}:$markerId';
    final page = FoundScreen(
      find: FoundFind.from(result, artwork: artwork, at: DateTime.now()),
      openedFromMap: widget.openedFromMap,
      onReturningToWork: bucket == null
          ? null
          : (context) => bucket.writeState(
                context,
                true,
                identifier: focusIdentifier,
              ),
      onClosed: (_) {
        if (shell != null) return;
        if (route != null && !route.isCurrent) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || (route != null && !route.isCurrent)) return;
          visit.requestFocus();
        });
      },
    );
    unawaited(openInShell(
      context,
      page: page,
      title: AppLocalizations.of(context)!.foundTitle,
      phonePageOwnsIsland: true,
    ));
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
    final route = ModalRoute.of(context);
    final shell = DesktopShellScope.of(context);
    final shellEntry = shell?.currentScreenIdentity;
    final shellScreen = shell == null ? null : _desktopShellScreenFor(context);

    final attendanceProvider = context.read<AttendanceProvider>();
    final state = attendanceProvider.stateFor(markerId);
    final proximity = state.proximity;

    if (proximity == null || !proximity.withinRadius) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.workVisitCloser)),
        tone: KubusSnackBarTone.warning,
      );
      return;
    }

    final requestToken = Object();
    _pendingAttendanceTokens[markerId] = requestToken;
    // A confirm the server calls already attended hands the last answer back.
    final previous = state.lastConfirm;
    _update(() {});
    try {
      final result = await attendanceProvider.confirmAttendance(markerId);
      if (!mounted || !_pageSessionStillHolds(session)) return;

      if (result == null) {
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text(
                attendanceProvider.proximityFor(markerId)?.withinRadius == false
                    ? l10n.workVisitCloser
                    : l10n.workVisitFailed),
          ),
          tone: KubusSnackBarTone.warning,
        );
        return;
      }

      final replayed = identical(result, previous);
      // A work new to this reader's finds opens its own page instead.
      final found = !replayed && result.discoveryPathUpdated;
      if (!found) {
        final rewards = visitRewards(result, l10n);
        final wasIdempotent = replayed ||
            result.attendanceRecorded != true && result.viewedAdded != true;
        final claim = rewards.claim;
        messenger.showKubusSnackBar(
          SnackBar(
            content: Text([
              wasIdempotent ? l10n.workVisitAlready : l10n.workVisitConfirmed,
              ...rewards.lines,
            ].join(' \u00b7 ')),
            action: claim == null
                ? null
                : SnackBarAction(
                    label: l10n.exhibitionDetailPoapClaimAction,
                    onPressed: () => unawaited(
                        launchUrl(claim, mode: LaunchMode.externalApplication)),
                  ),
            duration: const Duration(seconds: 4),
          ),
          tone: KubusSnackBarTone.success,
        );
      }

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
      if (found) {
        // Let route and shell navigation already in progress settle first.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted ||
              !_pageSessionStillHolds(session) ||
              (route != null && !route.isCurrent)) {
            return;
          }
          final currentShell = DesktopShellScope.of(context);
          if (shell != null &&
              (currentShell == null ||
                  !_shellEntryIsCurrent(
                    currentShell,
                    shellEntry,
                    shellScreen,
                  ))) {
            return;
          }
          _openFound(result, artwork, markerId);
        });
      }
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

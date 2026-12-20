part of 'artwork_detail_page.dart';

extension _Management on _ArtworkDetailState {
  bool _owns(Artwork a) =>
      context.read<ProfileProvider>().isCurrentAccount(a.walletAddress);
  bool _editionAllowed(Artwork a) =>
      _owns(a) &&
      AppConfig.isFeatureEnabled('web3') &&
      AppConfig.isFeatureEnabled('nftMinting') &&
      context.read<WalletProvider?>()?.currentSolanaNetwork == 'devnet';
  void _openArtworkArManager(Artwork artwork) {
    final session = _capturePageSession();
    if (!mounted || !_pageSessionStillHolds(session) || !_owns(artwork)) return;
    final route = MaterialPageRoute<void>(
      builder: (_) => ArtworkArManagerScreen(artworkId: artwork.id),
    );
    _ownedSurfaces.trackRoute(route);
    unawaited(Navigator.of(context).push(route));
  }

  Future<void> _showArtworkOptions(Artwork artwork) async {
    final session = _capturePageSession();
    if (!mounted || !_pageSessionStillHolds(session) || !_owns(artwork)) return;
    final l10n = AppLocalizations.of(context)!;
    await showSubjectOptionsSheet(
      context: context,
      title: artwork.title.isNotEmpty ? artwork.title : l10n.commonUntitled,
      subtitle: l10n.artistGalleryTitle,
      onRouteOpened: _ownedSurfaces.trackRoute,
      actions: [
        SubjectOptionsAction(
          id: 'edit',
          icon: Icons.edit_outlined,
          label: l10n.commonEdit,
          onSelected: () {
            if (!mounted ||
                !_pageSessionStillHolds(session) ||
                !_owns(artwork)) {
              return;
            }
            unawaited(openArtworkEditor(
              context,
              artwork.id,
              source: 'art_detail',
              canOpen: () => _pageSessionStillHolds(session) && _owns(artwork),
              onRouteOpened: _ownedSurfaces.trackRoute,
              onShellEntryOpened: _ownedSurfaces.trackShellEntry,
            ));
          },
        ),
        if (AppConfig.isFeatureEnabled('sharing') &&
            artwork.isPublic &&
            artwork.isActive)
          SubjectOptionsAction(
              id: 'share',
              icon: Icons.share_outlined,
              label: l10n.commonShare,
              onSelected: () => _share(artwork)),
        SubjectOptionsAction(
          id: artwork.isPublic ? 'unpublish' : 'publish',
          icon: artwork.isPublic
              ? Icons.visibility_off_outlined
              : Icons.publish_outlined,
          label: artwork.isPublic ? l10n.commonUnpublish : l10n.commonPublish,
          enabled:
              !context.read<ArtworkProvider>().isArtworkReserved(artwork.id),
          onSelected: () => _toggleArtworkPublication(artwork),
        ),
        if (_editionAllowed(artwork))
          SubjectOptionsAction(
              id: 'edition',
              icon: Icons.diamond_outlined,
              label: l10n.artworkDetailMintNft,
              enabled: !context
                  .read<ArtworkProvider>()
                  .isArtworkReserved(artwork.id),
              onSelected: () => _showMintNFTDialog(artwork)),
        SubjectOptionsAction(
          id: 'delete',
          icon: Icons.delete_outline,
          label: l10n.commonDelete,
          enabled:
              !context.read<ArtworkProvider>().isArtworkReserved(artwork.id),
          isDestructive: true,
          onSelected: () => _deleteArtwork(artwork),
        ),
      ],
    );
  }

  Future<void> _toggleArtworkPublication(Artwork artwork) async {
    final provider = context.read<ArtworkProvider>();
    final reservation = provider.takeArtworkReservation(
      artwork.id,
      ArtworkReservationKind.publication,
    );
    if (reservation == null) return;
    final session = _capturePageSession();
    _update(() {});
    try {
      if (!mounted || !_pageSessionStillHolds(session) || !_owns(artwork)) {
        return;
      }
      final l10n = AppLocalizations.of(context)!;
      final profileProvider = context.read<ProfileProvider>();
      final messenger = ScaffoldMessenger.of(context);
      final verb = artwork.isPublic ? l10n.commonUnpublish : l10n.commonPublish;
      final confirmed = await showKubusDialog<bool>(
        context: context,
        builder: (dialog) {
          _ownedSurfaces.trackRoute(ModalRoute.of(dialog));
          return KubusAlertDialog(
            title: Text(artwork.title.trim().isEmpty
                ? l10n.commonUntitled
                : artwork.title),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: Text(l10n.commonCancel),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: Text(verb),
              ),
            ],
          );
        },
      );
      if (!mounted ||
          !_pageSessionStillHolds(session) ||
          confirmed != true ||
          !_owns(artwork)) {
        return;
      }

      final walletProvider = context.read<WalletProvider>();
      final canProceed = await WalletActionGuard.ensureSignerAccess(
        context: context,
        profileProvider: profileProvider,
        walletProvider: walletProvider,
      );
      if (!mounted ||
          !_pageSessionStillHolds(session) ||
          !canProceed ||
          !_owns(artwork)) {
        return;
      }

      final updated = artwork.isPublic
          ? await provider.unpublishArtwork(artwork.id)
          : await provider.publishArtwork(artwork.id);
      if (!mounted || !_pageSessionStillHolds(session)) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(
            updated != null
                ? l10n.commonSavedToast
                : l10n.commonActionFailedToast,
          ),
        ),
      );
    } on ArtworkEditorialHoldException catch (hold) {
      if (!mounted || !_pageSessionStillHolds(session)) return;
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(artworkEditorialHoldMessage(l10n, hold))),
      );
    } catch (_) {
      if (!mounted || !_pageSessionStillHolds(session)) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.commonActionFailedToast),
        ),
      );
    } finally {
      provider.releaseArtworkReservation(
        artwork.id,
        ArtworkReservationKind.publication,
        reservation,
      );
      if (mounted && _pageSessionStillHolds(session)) _update(() {});
    }
  }

  Future<void> _deleteArtwork(Artwork artwork) async {
    final provider = context.read<ArtworkProvider>();
    final reservation = provider.takeArtworkReservation(
      artwork.id,
      ArtworkReservationKind.deletion,
    );
    if (reservation == null) return;
    final session = _capturePageSession();
    _update(() {});
    try {
      if (!mounted || !_pageSessionStillHolds(session) || !_owns(artwork)) {
        return;
      }
      final l10n = AppLocalizations.of(context)!;
      final scheme = Theme.of(context).colorScheme;
      final confirmed = await showKubusDialog<bool>(
        context: context,
        builder: (dialogContext) {
          _ownedSurfaces.trackRoute(ModalRoute.of(dialogContext));
          return KubusAlertDialog(
            size: KubusDialogSize.compact,
            backgroundColor: scheme.surfaceContainerHighest,
            title: Text(l10n.artistGalleryDeleteArtworkTitle),
            content: Text(l10n.artistGalleryDeleteConfirmBody(artwork.title)),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(l10n.commonCancel),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                style: ElevatedButton.styleFrom(backgroundColor: scheme.error),
                child: Text(l10n.commonDelete),
              ),
            ],
          );
        },
      );
      if (!mounted ||
          !_pageSessionStillHolds(session) ||
          confirmed != true ||
          !_owns(artwork)) {
        return;
      }

      final profileProvider = context.read<ProfileProvider>();
      final walletProvider = context.read<WalletProvider>();
      final canProceed = await WalletActionGuard.ensureSignerAccess(
        context: context,
        profileProvider: profileProvider,
        walletProvider: walletProvider,
      );
      if (!mounted ||
          !_pageSessionStillHolds(session) ||
          !canProceed ||
          !_owns(artwork)) {
        return;
      }

      final deleted = await BackendApiService().deleteArtwork(artwork.id);
      if (!mounted || !_pageSessionStillHolds(session)) return;
      if (!deleted) {
        ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(content: Text(l10n.commonActionFailedToast)),
        );
        return;
      }
      ProfilePackageMutationTracker.artworkChanged(
        artwork,
        kind: ProfilePackageMutationKind.artworkDeleted,
      );
      context.read<ArtworkProvider>().removeArtwork(artwork.id);
      _exitAfterDelete();
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.artistGalleryDeletedToast(artwork.title))),
      );
    } catch (_) {
      if (!mounted || !_pageSessionStillHolds(session)) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.commonActionFailedToast),
        ),
      );
    } finally {
      provider.releaseArtworkReservation(
        artwork.id,
        ArtworkReservationKind.deletion,
        reservation,
      );
      if (mounted && _pageSessionStillHolds(session)) _update(() {});
    }
  }

  Future<void> _openStreetArtClaimsForMarkerId(String markerId) async {
    if (!AppConfig.isFeatureEnabled('streetArtClaims')) return;

    final session = _capturePageSession();
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);

    final marker = await MapDataController().getArtMarkerById(markerId);
    if (!mounted || !_pageSessionStillHolds(session)) return;

    if (marker == null ||
        !KubusMarkerOverlayHelpers.canOpenStreetArtClaims(marker)) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonNotAvailable)),
        tone: KubusSnackBarTone.warning,
      );
      return;
    }

    final isMarkerOwner = KubusMarkerOverlayHelpers.markerOwnedByCurrentUser(
      marker: marker,
      profile: context.read<ProfileProvider>(),
    );

    await StreetArtClaimsDialog.show(
      context: context,
      marker: marker,
      isMarkerOwner: isMarkerOwner,
      canUseDaoReviewActions: false,
      onRouteOpened: _ownedSurfaces.trackRoute,
    );
  }

  void _exitAfterDelete() {
    final back = DesktopPagePresentation.maybeOf(context)?.onBack;
    if (back != null) {
      back();
    } else {
      Navigator.maybePop(context);
    }
  }

  Future<void> _showMintNFTDialog(Artwork artwork) async {
    final provider = context.read<ArtworkProvider>();
    final reservation = provider.takeArtworkReservation(
      artwork.id,
      ArtworkReservationKind.edition,
    );
    if (reservation == null) return;
    final session = _capturePageSession();
    _update(() {});
    var editionControllers = const <TextEditingController>[];
    void disposeEditionControllers() {
      for (final controller in editionControllers) {
        controller.dispose();
      }
      editionControllers = const <TextEditingController>[];
    }

    try {
      final profileProvider = context.read<ProfileProvider>();
      final walletProvider = context.read<WalletProvider>();
      final canProceed = await WalletActionGuard.ensureSignerAccess(
        context: context,
        profileProvider: profileProvider,
        walletProvider: walletProvider,
      );
      if (!mounted ||
          !_pageSessionStillHolds(session) ||
          !canProceed ||
          !_editionAllowed(artwork)) {
        return;
      }

      if (!mounted) return;

      final l10n = AppLocalizations.of(context)!;
      final controllers = <TextEditingController>[
        TextEditingController(text: artwork.title),
        TextEditingController(text: artwork.description),
        TextEditingController(text: '100'),
        TextEditingController(text: '50.0'),
        TextEditingController(text: '10'),
      ];
      editionControllers = controllers;
      final nameController = controllers[0];
      final descController = controllers[1];
      final supplyController = controllers[2];
      final priceController = controllers[3];
      final royaltyController = controllers[4];

      ModalRoute<dynamic>? editor;
      bool invalid = false;
      bool submitStarted = false;
      Future<void>? submitted;
      CollectibleType selectedType = CollectibleType.nft;

      await showKubusDialog<void>(
        context: context,
        builder: (context) {
          editor = ModalRoute.of(context);
          _ownedSurfaces.trackRoute(editor);
          return StatefulBuilder(
            builder: (context, setState) => KubusAlertDialog(
              backgroundColor: Theme.of(context).colorScheme.surface,
              title: Text(
                l10n.artworkEditionSeriesDialogTitle,
                style: KubusTypography.inter(
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.workEditionTest,
                      style: KubusTypography.inter(
                        fontSize: 14,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: nameController,
                      decoration: InputDecoration(
                        labelText: l10n.artworkEditionSeriesNameLabel,
                        labelStyle: KubusTypography.inter(),
                        border: const OutlineInputBorder(),
                      ),
                      style: KubusTypography.inter(),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: descController,
                      decoration: InputDecoration(
                        labelText: l10n.commonDescription,
                        labelStyle: KubusTypography.inter(),
                        border: const OutlineInputBorder(),
                      ),
                      style: KubusTypography.inter(),
                      maxLines: 3,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: supplyController,
                      decoration: InputDecoration(
                        labelText: l10n.artworkEditionSizeLabel,
                        labelStyle: KubusTypography.inter(),
                        border: const OutlineInputBorder(),
                      ),
                      style: KubusTypography.inter(),
                      keyboardType: TextInputType.number,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: priceController,
                      decoration: InputDecoration(
                        labelText: l10n.artworkEditionPriceLabel,
                        labelStyle: KubusTypography.inter(),
                        border: const OutlineInputBorder(),
                      ),
                      style: KubusTypography.inter(),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: royaltyController,
                      decoration: InputDecoration(
                        labelText: l10n.artworkEditionCreatorRoyaltyLabel,
                        labelStyle: KubusTypography.inter(),
                        border: const OutlineInputBorder(),
                        helperText: l10n.artworkEditionCreatorRoyaltyHelp,
                        helperStyle: KubusTypography.inter(fontSize: 12),
                      ),
                      style: KubusTypography.inter(),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<CollectibleType>(
                      isExpanded: true,
                      initialValue: selectedType,
                      decoration: InputDecoration(
                        labelText: l10n.artworkEditionTypeLabel,
                        labelStyle: KubusTypography.inter(),
                        border: const OutlineInputBorder(),
                      ),
                      style: KubusTypography.inter(
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                      dropdownColor: Theme.of(context).colorScheme.surface,
                      items: CollectibleType.values.map((type) {
                        return DropdownMenuItem(
                          value: type,
                          child: Text(
                            _collectibleTypeLabel(l10n, type),
                            style: KubusTypography.inter(
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                        );
                      }).toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => selectedType = value);
                        }
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                if (invalid) Text(l10n.workEditionNumber),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    l10n.commonCancel,
                    style: KubusTypography.inter(
                      color: Theme.of(context).colorScheme.outline,
                    ),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor:
                        KubusColorRoles.of(context).achievementGold,
                    foregroundColor: Colors.black,
                  ),
                  onPressed: () async {
                    if (submitStarted) return;
                    final supply = int.tryParse(supplyController.text);
                    final price = double.tryParse(priceController.text);
                    final royalty = double.tryParse(royaltyController.text);
                    if (supply == null ||
                        supply < 1 ||
                        price == null ||
                        !price.isFinite ||
                        price < 0 ||
                        royalty == null ||
                        !royalty.isFinite ||
                        royalty < 0 ||
                        royalty > 100) {
                      setState(() => invalid = true);
                      return;
                    }
                    submitStarted = true;
                    Navigator.pop(context);
                    submitted = provider.releaseArtworkReservationWhenSettled(
                      artwork.id,
                      ArtworkReservationKind.edition,
                      reservation,
                      _mintNFT(
                        session: session,
                        artwork: artwork,
                        name: nameController.text,
                        description: descController.text,
                        totalSupply: supply,
                        mintPrice: price,
                        royaltyPercentage: royalty,
                        type: selectedType,
                      ),
                    );
                  },
                  child: Text(
                    l10n.artworkEditionCreateAction,
                    style: KubusTypography.inter(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          );
        },
      );
      await editor?.completed;
      // The form is gone; the request it sent may take much longer.
      disposeEditionControllers();
      if (submitted != null) await submitted;
    } finally {
      disposeEditionControllers();
      provider.releaseArtworkReservation(
        artwork.id,
        ArtworkReservationKind.edition,
        reservation,
      );
      if (mounted && _pageSessionStillHolds(session)) _update(() {});
    }
  }

  String _collectibleTypeLabel(AppLocalizations l10n, CollectibleType type) {
    return switch (type) {
      CollectibleType.nft => l10n.artworkEditionTypeStandard,
      CollectibleType.poap => l10n.artworkEditionTypeAttendanceRecord,
      CollectibleType.achievement => l10n.artworkEditionTypeAchievement,
      CollectibleType.limitedEdition => l10n.artworkEditionTypeLimited,
    };
  }

  Future<void> _mintNFT({
    required _ArtworkPageSessionCapture session,
    required Artwork artwork,
    required String name,
    required String description,
    required int totalSupply,
    required double mintPrice,
    required double royaltyPercentage,
    required CollectibleType type,
  }) async {
    final walletProvider = context.read<WalletProvider>();
    final profileProvider = context.read<ProfileProvider>();
    final canProceed = await WalletActionGuard.ensureSignerAccess(
      context: context,
      profileProvider: profileProvider,
      walletProvider: walletProvider,
    );
    if (!mounted ||
        !_pageSessionStillHolds(session) ||
        !canProceed ||
        !_editionAllowed(artwork)) {
      return;
    }

    final walletAddress = (walletProvider.currentWalletAddress ?? '').trim();
    if (walletAddress.isEmpty) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(
              context,
            )!
                .walletActionConnectWalletRequiredToast,
          ),
        ),
        tone: KubusSnackBarTone.warning,
      );
      return;
    }

    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;

    Route<dynamic>? progressRoute;
    showKubusDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        progressRoute = ModalRoute.of(context);
        _ownedSurfaces.trackRoute(progressRoute);
        return KubusAlertDialog(
          backgroundColor: Theme.of(context).colorScheme.surface,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 56,
                height: 56,
                child: InlineLoading(
                  shape: BoxShape.circle,
                  color: Theme.of(context).colorScheme.primary,
                  tileSize: 8.0,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                l10n.pushArchiveObjectCreatingTitle,
                style: KubusTypography.inter(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.archiveObjectCreationPleaseWait,
                style: KubusTypography.inter(
                  fontSize: 14,
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurface.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
        );
      },
    );

    void closeProgressDialog() {
      final route = progressRoute;
      if (route != null && route.isActive) {
        route.navigator?.removeRoute(route);
      }
    }

    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !_pageSessionStillHolds(session)) {
      closeProgressDialog();
      return;
    }

    try {
      final mintingService = NFTMintingService();
      final result = await mintingService.mintNFT(
        artworkId: artwork.id,
        artworkTitle: artwork.title,
        artistName: artwork.artist,
        ownerAddress: walletAddress,
        seriesName: name,
        seriesDescription: description,
        rarity: CollectibleRarity.rare,
        requiresARInteraction: artwork.arEnabled,
        type: type,
        totalSupply: totalSupply,
        mintPrice: mintPrice,
        royaltyPercentage: royaltyPercentage,
      );

      closeProgressDialog();
      if (mounted && _pageSessionStillHolds(session)) {
        if (result.success) {
          ScaffoldMessenger.of(context).showKubusSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.check_circle, color: Colors.white),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      l10n.archiveObjectCreatedToast,
                      style: KubusTypography.inter(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              backgroundColor: Colors.green,
              duration: const Duration(seconds: 3),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showKubusSnackBar(
            SnackBar(
              content: Text(
                l10n.workEditionFailed,
                style: KubusTypography.inter(),
              ),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 3),
            ),
          );
        }
      }
    } catch (e) {
      closeProgressDialog();
      if (mounted && _pageSessionStillHolds(session)) {
        ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(
            content: Text(
              l10n.workEditionFailed,
              style: KubusTypography.inter(),
            ),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }
}

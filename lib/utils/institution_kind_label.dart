import '../l10n/app_localizations.dart';
import '../models/institution.dart';

/// A place's kind in the reader's words, the same on its map card, its page
/// and its form.
String institutionKindLabel(AppLocalizations l10n, InstitutionKind kind) =>
    switch (kind) {
      InstitutionKind.museum => l10n.institutionDetailKindMuseum,
      InstitutionKind.gallery => l10n.institutionDetailKindGallery,
      InstitutionKind.artsCentre => l10n.institutionDetailKindArtsCentre,
      InstitutionKind.exhibitionSpace =>
        l10n.institutionDetailKindExhibitionSpace,
      InstitutionKind.culturalCentre =>
        l10n.institutionDetailKindCulturalCentre,
      InstitutionKind.artistRunSpace =>
        l10n.institutionDetailKindArtistRunSpace,
      InstitutionKind.foundation => l10n.institutionDetailKindFoundation,
      InstitutionKind.archive => l10n.institutionDetailKindArchive,
      InstitutionKind.library => l10n.institutionDetailKindLibrary,
      InstitutionKind.other => l10n.institutionDetailKindOther,
    };

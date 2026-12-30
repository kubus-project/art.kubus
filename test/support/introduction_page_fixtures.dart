import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:art_kubus/screens/introduction/allow_page.dart';
import 'package:art_kubus/screens/introduction/approval_page.dart';
import 'package:art_kubus/screens/introduction/backup_page.dart';
import 'package:art_kubus/screens/introduction/hello_after_action_page.dart';
import 'package:art_kubus/screens/introduction/hello_page.dart';
import 'package:art_kubus/screens/introduction/introduction_frame.dart';
import 'package:art_kubus/screens/introduction/profile_page.dart';
import 'package:art_kubus/screens/introduction/wallet_page.dart';
import 'package:art_kubus/screens/introduction/you_page.dart';
import 'package:art_kubus/widgets/common/artwork_cover_fallback.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/identity/default_portrait.dart';
import 'package:flutter/material.dart';

String _t(String locale, String en, String sl) => locale == 'sl' ? sl : en;

List<IntroductionMapModel> _mapModels() => const [
      IntroductionMapModel(
        id: 'look',
        modelCode: 'art_explorer',
        category: 'discovery',
      ),
      IntroductionMapModel(
        id: 'make',
        modelCode: 'street_art_curator',
        category: 'street_art',
      ),
      IntroductionMapModel(
        id: 'show',
        modelCode: 'art_museum',
        category: 'exhibition',
        steps: 2,
      ),
    ];

List<IntroductionPersonaChoice> introductionChoices(String locale) => [
      IntroductionPersonaChoice(
        id: 'look',
        modelCode: 'art_explorer',
        category: 'discovery',
        title: _t(locale, 'I look', 'Gledam'),
        subtitle: _t(locale, 'Art lover', 'Ljubitelj umetnosti'),
        description: _t(
          locale,
          'Find art near you, keep it, and follow the people who make it.',
          'Najdi umetnost v bližini, shrani jo in sledi ljudem, ki jo ustvarjajo.',
        ),
      ),
      IntroductionPersonaChoice(
        id: 'make',
        modelCode: 'street_art_curator',
        category: 'street_art',
        title: _t(locale, 'I make', 'Ustvarjam'),
        subtitle: _t(locale, 'Artist or collective', 'Umetnik ali kolektiv'),
        description: _t(
          locale,
          'Put your work on the map, with your name beside it.',
          'Postavi svoja dela na zemljevid, s svojim imenom ob njih.',
        ),
      ),
      IntroductionPersonaChoice(
        id: 'show',
        modelCode: 'art_museum',
        category: 'exhibition',
        title: _t(locale, 'I show', 'Razstavljam'),
        subtitle:
            _t(locale, 'Museum, gallery, space', 'Muzej, galerija, prostor'),
        description: _t(
          locale,
          'Your programme on the map, your team in one place.',
          'Tvoj program na zemljevidu, tvoja ekipa na enem mestu.',
        ),
        steps: 2,
      ),
    ];

ProfilePage introductionProfile(
  String locale, {
  required IntroductionProfileKind kind,
  Future<String?> Function(IntroductionProfileDraft)? onSave,
  String name = 'Ana',
  String about = '',
  IntroductionProfileDraft? draft,
  ValueChanged<IntroductionProfileDraft>? onChanged,
}) =>
    ProfilePage(
      title: _t(locale, 'Profile', 'Profil'),
      kind: kind,
      photo: DefaultPortrait(
        subjectId: 'intro-test-person',
        isInstitution: kind == IntroductionProfileKind.institution,
        size: 97,
      ),
      photoLabel: _t(locale, 'Profile photo', 'Fotografija profila'),
      addPhotoLabel: _t(locale, 'Add a photo', 'Dodaj fotografijo'),
      nameLabel: _t(locale, 'Name', 'Ime'),
      usernameLabel: _t(locale, 'Username', 'Uporabniško ime'),
      aboutLabel: _t(locale, 'About you', 'O tebi'),
      aboutHint: _t(
          locale, 'Two sentences are plenty.', 'Dva stavka sta čisto dovolj.'),
      practiceLabel: _t(locale, 'What do you work with?', 'S čim ustvarjaš?'),
      yearsLabel: _t(locale, 'Years active', 'Leta delovanja'),
      websiteLabel: _t(locale, 'Website', 'Spletna stran'),
      saveLabel: _t(locale, 'Save and continue', 'Shrani in nadaljuj'),
      laterLabel: _t(locale, 'Later', 'Pozneje'),
      actionFailureFallback: _t(
        locale,
        'The profile could not be saved.',
        'Profila ni bilo mogoče shraniti.',
      ),
      initialName: name,
      initialUsername: 'ana',
      initialAbout: about,
      initialPractice: '',
      initialYears: '',
      initialWebsite: '',
      stepIndex: 3,
      stepCount: 4,
      stepAnnouncement: _t(locale, 'Step 3 of 4', 'Korak 3 od 4'),
      onBack: () {},
      draft: draft,
      onChanged: onChanged,
      onChoosePhoto: () async => null,
      onSave: onSave ?? (_) async => null,
      onLater: () async => null,
    );

AllowPage introductionAllow(
  String locale, {
  IntroductionAsyncCallback? onFinish,
}) =>
    AllowPage(
      title: _t(locale, 'Allow', 'Dovoli'),
      permissionRows: <IntroductionPermissionRow>[
        IntroductionPermissionRow(
          id: 'location',
          title: _t(locale, 'Location', 'Lokacija'),
          description: _t(
            locale,
            'To show the art that is near you.',
            'Da vidiš umetnost v svoji bližini.',
          ),
          icon: KubusGlyph.locate,
          status: IntroductionPermissionStatus.allowed,
          statusLabel: _t(locale, 'Allowed', 'Dovoljeno'),
          actionLabel: _t(locale, 'Allow', 'Dovoli'),
          failureSentence: _t(locale, 'Location could not be allowed.',
              'Lokacije ni bilo mogoče omogočiti.'),
          onAction: () async => null,
        ),
        IntroductionPermissionRow(
          id: 'notifications',
          title: _t(locale, 'Notifications', 'Obvestila'),
          description: _t(
            locale,
            'When someone you follow opens something.',
            'Ko nekdo, ki mu slediš, kaj odpre.',
          ),
          icon: KubusGlyph.bell,
          status: IntroductionPermissionStatus.notAsked,
          statusLabel: '',
          actionLabel: _t(locale, 'Allow', 'Dovoli'),
          failureSentence: _t(locale, 'Notifications could not be allowed.',
              'Obvestil ni bilo mogoče omogočiti.'),
          onAction: () async => null,
        ),
      ],
      models: introductionChoices(locale),
      selectedModelId: 'make',
      finalAction: IntroductionAllowAction.openMap,
      finalActionLabel: _t(locale, 'Open the map', 'Odpri zemljevid'),
      actionFailureFallback: _t(locale, 'The map did not open.',
          'Zemljevida ni bilo mogoče odpreti.'),
      permissionNote: _t(
          locale,
          'Neither is needed. You can change both in Settings.',
          'Nič od tega ni nujno. Oboje lahko spremeniš v nastavitvah.'),
      mapDescription:
          _t(locale, 'Three models on the map.', 'Trije modeli na zemljevidu.'),
      stepIndex: 5,
      stepCount: 5,
      stepAnnouncement: _t(locale, 'Step 5 of 5', 'Korak 5 od 5'),
      onBack: () {},
      onFinish: onFinish ?? () async => null,
    );

List<Widget> introductionPageFixtures(String locale) {
  final choices = introductionChoices(locale);
  final hello = HelloPage(
    title: _t(locale, 'Hello', 'Zdravo'),
    headline: _t(
      locale,
      'Art is everywhere. Find it, keep it, add what you see.',
      'Umetnost je povsod. Najdi jo, shrani jo, dodaj, kar vidiš.',
    ),
    benefits: <IntroductionBenefit>[
      IntroductionBenefit(
        label: _t(
          locale,
          'Public art, places and events around you, on one map.',
          'Javna umetnost, prostori in dogodki okrog tebe, na enem zemljevidu.',
        ),
        modelCode: 'street_art_scout',
        category: 'street_art',
      ),
      IntroductionBenefit(
        label: _t(locale, 'Works that live in AR, where they were placed.',
            'Dela, ki živijo v AR, tam, kamor so postavljena.'),
        modelCode: 'first_ar_view',
        category: 'ar',
      ),
      IntroductionBenefit(
        label: _t(locale, 'The artists and places you follow, in one feed.',
            'Umetniki in prostori, ki jim slediš, na enem mestu.'),
        modelCode: 'community_builder',
        category: 'community',
      ),
    ],
    makeAccountLabel: _t(locale, 'Make an account', 'Ustvari račun'),
    existingAccountLabel:
        _t(locale, 'I already have an account', 'Račun že imam'),
    lookAroundLabel: _t(locale, 'Look around first', 'Najprej se razglej'),
    accountClosureLabel: _t(
      locale,
      'Closing an account? See how far along it is',
      'Zapiraš račun? Poglej, kako daleč je',
    ),
    desktopModels: _mapModels(),
    onMakeAccount: () {},
    onExistingAccount: () {},
    onLookAround: () {},
    onAccountClosure: () {},
  );
  HelloAfterActionPage afterAction({
    bool waiting = false,
    String? failure,
  }) =>
      HelloAfterActionPage(
        title: _t(locale, 'Hello', 'Zdravo'),
        completedHeadline: _t(
            locale, 'The Dragon Bridge is saved.', 'Shranjeno: Zmajski most.'),
        completedDetail: _t(
            locale, 'It waits for you under Saved.', 'Čaka te pod Shranjeno.'),
        waitingHeadline: _t(locale, 'One thing left: confirm your e-mail.',
            'Samo še potrdi svoj e-naslov.'),
        waitingDetail: _t(locale, 'Then we save The Dragon Bridge.',
            'Potem shranimo: Zmajski most.'),
        failureSentence: failure,
        waiting: waiting,
        subjectLabel: _t(locale, 'The Dragon Bridge', 'Zmajski most'),
        subjectPicture: const ArtworkCoverFallback(
            recordId: 'intro-test-work', small: true),
        continueLabel: _t(locale, 'Continue', 'Naprej'),
        actionFailureFallback:
            _t(locale, 'This did not work.', 'To ni uspelo.'),
        onContinue: () async => null,
      );
  ApprovalPage approval(
    IntroductionApprovalRole role,
    IntroductionApprovalState state,
  ) =>
      ApprovalPage(
        title: _t(locale, 'Approval', 'Odobritev'),
        role: role,
        state: state,
        statusSentence: _t(
          locale,
          state == IntroductionApprovalState.approved
              ? 'Your artist profile is approved.'
              : state == IntroductionApprovalState.pending
                  ? 'Your request is with the editors.'
                  : 'Tell the editors about your work. A person reads it. Once it is approved, your profile says you are an artist here.',
          state == IntroductionApprovalState.approved
              ? 'Tvoj umetniški profil je odobren.'
              : state == IntroductionApprovalState.pending
                  ? 'Zahteva je pri urednikih.'
                  : 'Povej urednikom o svojem delu. Prebere ga človek. Ko je odobreno, tvoj profil pokaže, da ustvarjaš.',
        ),
        portfolioLabel:
            _t(locale, 'Website or portfolio', 'Spletna stran ali portfelj'),
        portfolioHint: 'https://',
        focusLabel: _t(locale, 'What do you work with?', 'S čim ustvarjaš?'),
        focusHint: _t(locale, 'Murals, sound, stone …',
            'Stenske poslikave, zvok, kamen …'),
        statementLabel: _t(locale, 'About your work', 'O tvojem delu'),
        sendLabel: _t(locale, 'Send', 'Pošlji'),
        continueLabel: _t(locale, 'Continue', 'Naprej'),
        laterLabel: _t(
            locale,
            role == IntroductionApprovalRole.artist
                ? 'Later, from the Studio'
                : 'Later, from the Hub',
            role == IntroductionApprovalRole.artist
                ? 'Pozneje, iz studia'
                : 'Pozneje, iz središča'),
        failureFallback: _t(locale, 'This did not work.', 'To ni uspelo.'),
        retryLabel: _t(locale, 'Retry', 'Poskusi znova'),
        institutionClaimPanel: role == IntroductionApprovalRole.institution
            ? const SizedBox(height: 144)
            : null,
        stepIndex: 4,
        stepCount: 5,
        stepAnnouncement: _t(locale, 'Step 4 of 5', 'Korak 4 od 5'),
        onBack: () {},
        onSend: (_) async => null,
        onContinue: () async => null,
        onLater: () async => null,
      );
  final you = YouPage(
    title: _t(locale, 'You', 'Ti'),
    groupLabel:
        _t(locale, 'Choose how you take part', 'Izberi, kako sodeluješ'),
    choices: choices,
    selectedId: 'make',
    settingsNote: _t(locale, 'You can change this in Settings.',
        'To lahko spremeniš v nastavitvah.'),
    requiredReason: _t(locale, 'Choose one option to continue.',
        'Izberi možnost za nadaljevanje.'),
    continueLabel: _t(locale, 'Continue', 'Naprej'),
    saveFailureFallback: _t(locale, 'We could not save this choice.',
        'Te izbire ni bilo mogoče shraniti.'),
    stepIndex: 2,
    stepCount: 4,
    stepAnnouncement: _t(locale, 'Step 2 of 4', 'Korak 2 od 4'),
    onBack: () {},
    onSelectionChanged: (_) {},
    onContinue: () async => null,
  );
  return <Widget>[
    hello,
    afterAction(),
    afterAction(waiting: true),
    afterAction(
        failure: _t(locale, 'The action did not work.', 'Dejanje ni uspelo.')),
    you,
    introductionProfile(locale, kind: IntroductionProfileKind.artist),
    introductionProfile(locale, kind: IntroductionProfileKind.institution),
    approval(
        IntroductionApprovalRole.artist, IntroductionApprovalState.needsReview),
    approval(IntroductionApprovalRole.institution,
        IntroductionApprovalState.needsReview),
    approval(IntroductionApprovalRole.institution,
        IntroductionApprovalState.pending),
    approval(
        IntroductionApprovalRole.artist, IntroductionApprovalState.approved),
    introductionAllow(locale),
    WalletIntroductionPage(
      title: _t(locale, 'Wallet', 'Denarnica'),
      rows: <IntroductionOptionRow>[
        IntroductionOptionRow(
          id: 'create',
          title: _t(locale, 'Create a wallet', 'Ustvari denarnico'),
          description: _t(
              locale, 'Create a local wallet.', 'Ustvari lokalno denarnico.'),
          actionLabel: _t(locale, 'Create', 'Ustvari'),
          onAction: () async => null,
        ),
        IntroductionOptionRow(
          id: 'connect',
          title: _t(locale, 'Connect a wallet', 'Poveži denarnico'),
          description: _t(locale, 'Use an existing wallet.',
              'Uporabi obstoječo denarnico.'),
          actionLabel: _t(locale, 'Connect', 'Poveži'),
          onAction: () async => null,
        ),
        IntroductionOptionRow(
          id: 'skip',
          title: _t(
              locale, 'Continue without a wallet', 'Nadaljuj brez denarnice'),
          description: _t(locale, 'You can connect one later.',
              'Denarnico lahko povežeš pozneje.'),
          actionLabel: _t(locale, 'Continue', 'Nadaljuj'),
          onAction: () async => null,
        ),
      ],
      actionFailureFallback:
          _t(locale, 'Wallet setup failed.', 'Nastavitev denarnice ni uspela.'),
    ),
    BackupIntroductionPage(
      title: _t(locale, 'Back up your wallet', 'Varnostna kopija denarnice'),
      rows: <IntroductionOptionRow>[
        IntroductionOptionRow(
          id: 'phrase',
          title: _t(locale, 'Recovery phrase', 'Obnovitvena fraza'),
          description: _t(
              locale,
              'Keep your recovery phrase somewhere safe and offline.',
              'Obnovitveno frazo shrani na varno mesto brez povezave.'),
          statusLabel: _t(locale, 'Backup complete', 'Kopija je pripravljena'),
          actionLabel: _t(locale, 'Show', 'Prikaži'),
          onAction: () async => null,
        ),
      ],
      laterLabel: _t(locale, 'I’ll do this later', 'To uredim pozneje'),
      actionFailureFallback:
          _t(locale, 'Backup failed.', 'Kopiranje ni uspelo.'),
      onLater: () async => null,
    ),
  ];
}

/// Introduction page titles are painted by [KubusSquareTitle], not Text.
/// The first page sets its headline one thought to a line where it fits.
Finder findHelloHeadline(String headline) => find.byWidgetPredicate(
      (widget) =>
          widget is Text && widget.data?.replaceAll('\n', ' ') == headline,
      description: 'first page headline "$headline"',
    );

Finder findIntroductionTitle(String title) => find.byWidgetPredicate(
      (widget) => widget is KubusSquareTitle && widget.title == title,
      description: 'introduction title "$title"',
    );

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/saved_items_repository.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/widgets/institution/institution_save_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemorySavedItemsRepository extends SavedItemsRepository {
  _MemorySavedItemsRepository() : super(api: BackendApiService());

  int saveCalls = 0;
  int unsaveCalls = 0;
  bool failSave = false;

  @override
  Future<bool> hasBackendSession() async => true;

  @override
  Future<List<SavedItemRecord>> loadCachedItems() async =>
      const <SavedItemRecord>[];

  @override
  Future<void> cacheItems(List<SavedItemRecord> items) async {}

  @override
  Future<SavedItemRecord> save(SavedItemRecord item) async {
    saveCalls += 1;
    if (failSave) throw StateError('synthetic save failure');
    return item;
  }

  @override
  Future<void> unsave(SavedItemType type, String id) async {
    unsaveCalls += 1;
  }
}

Widget _app({
  required SavedItemsProvider savedItems,
  Brightness brightness = Brightness.light,
  Locale locale = const Locale('en'),
}) {
  return ChangeNotifierProvider<SavedItemsProvider>.value(
    value: savedItems,
    child: MaterialApp(
      theme: ThemeData.light(),
      darkTheme: ThemeData.dark(),
      themeMode:
          brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Scaffold(
        body: Center(
          child: InstitutionSaveButton(
            institutionId: 'fake-institution-1',
            title: 'Synthetic Museum',
            subtitle: 'Synthetic Street 1',
            returnRoute: '/en/institutions/fake-institution-1',
            sourceScreen: 'institution_detail',
          ),
        ),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting('fake.session.token');
  });

  tearDown(() {
    BackendApiService().setAuthTokenForTesting(null);
  });

  testWidgets(
    'institution save works without a Web3 provider and is shared state',
    (tester) async {
      final repository = _MemorySavedItemsRepository();
      final savedItems = SavedItemsProvider(repository: repository);
      addTearDown(savedItems.dispose);

      await tester.pumpWidget(_app(savedItems: savedItems));
      final button = find.byKey(
        const ValueKey('institution_save_action_button'),
      );
      final handle = tester.ensureSemantics();
      await tester.pump();

      expect(
        tester.getSize(button),
        Size(KubusSizes.iconActionSize, KubusSizes.iconActionSize),
      );
      expect(tester.widget<IconButton>(button).tooltip, 'Save institution');
      expect(
        tester.widget<IconButton>(button).color,
        ThemeData.light().colorScheme.onSurfaceVariant,
      );
      expect(
        tester
            .widget<Icon>(
              find.descendant(of: button, matching: find.byType(Icon)),
            )
            .icon,
        Icons.bookmark_border,
      );
      expect(find.bySemanticsLabel('Save institution'), findsOneWidget);

      await tester.tap(button);
      await tester.pump();

      expect(repository.saveCalls, 1);
      expect(savedItems.isInstitutionSaved('fake-institution-1'), isTrue);
      expect(
        tester.widget<IconButton>(button).tooltip,
        'Remove institution from saved items',
      );
      expect(
        tester.widget<IconButton>(button).color,
        ThemeData.light().colorScheme.primary,
      );
      expect(
        tester
            .widget<Icon>(
              find.descendant(of: button, matching: find.byType(Icon)),
            )
            .icon,
        Icons.bookmark,
      );
      handle.dispose();
    },
  );

  testWidgets('a double tap sends one institution save request', (
    tester,
  ) async {
    final repository = _MemorySavedItemsRepository();
    final savedItems = SavedItemsProvider(repository: repository);
    addTearDown(savedItems.dispose);
    await tester.pumpWidget(_app(savedItems: savedItems));
    final button = find.byKey(const ValueKey('institution_save_action_button'));

    await tester.tap(button);
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(repository.saveCalls, 1);
    expect(savedItems.isInstitutionSaved('fake-institution-1'), isTrue);
  });

  testWidgets('the shared institution detail action removes a saved item', (
    tester,
  ) async {
    final repository = _MemorySavedItemsRepository();
    final savedItems = SavedItemsProvider(repository: repository);
    addTearDown(savedItems.dispose);
    await tester.pumpWidget(_app(savedItems: savedItems));
    final button = find.byKey(const ValueKey('institution_save_action_button'));

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(savedItems.isInstitutionSaved('fake-institution-1'), isTrue);

    await tester.tap(find.byTooltip('Remove institution from saved items'));
    await tester.pumpAndSettle();

    expect(savedItems.isInstitutionSaved('fake-institution-1'), isFalse);
    expect(repository.saveCalls, 1);
    expect(repository.unsaveCalls, 1);
  });

  testWidgets('institution action tooltip is localized in both save states', (
    tester,
  ) async {
    final savedItems = SavedItemsProvider(
      repository: _MemorySavedItemsRepository(),
    );
    addTearDown(savedItems.dispose);
    await tester.pumpWidget(
      _app(savedItems: savedItems, locale: const Locale('sl')),
    );
    final button = find.byKey(const ValueKey('institution_save_action_button'));

    expect(tester.widget<IconButton>(button).tooltip, 'Shrani institucijo');

    await savedItems.setInstitutionSaved('fake-institution-1', true);
    await tester.pump();

    expect(
      tester.widget<IconButton>(button).tooltip,
      'Odstrani institucijo iz shranjenih vsebin',
    );
  });

  testWidgets('a save failure rolls back and shows the shared error', (
    tester,
  ) async {
    final repository = _MemorySavedItemsRepository()..failSave = true;
    final savedItems = SavedItemsProvider(repository: repository);
    addTearDown(savedItems.dispose);
    await tester.pumpWidget(_app(savedItems: savedItems));
    final button = find.byKey(const ValueKey('institution_save_action_button'));

    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(savedItems.isInstitutionSaved('fake-institution-1'), isFalse);
    expect(
      find.text('Something went wrong. Please try again.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<Icon>(
            find.descendant(of: button, matching: find.byType(Icon)),
          )
          .icon,
      Icons.bookmark_border,
    );
  });

  testWidgets('saved icon state reads clearly in the dark theme', (
    tester,
  ) async {
    final repository = _MemorySavedItemsRepository();
    final savedItems = SavedItemsProvider(repository: repository);
    addTearDown(savedItems.dispose);
    await savedItems.setInstitutionSaved(
      'fake-institution-1',
      true,
      title: 'Synthetic Museum',
    );
    await tester.pumpWidget(
      _app(savedItems: savedItems, brightness: Brightness.dark),
    );

    final button = tester.widget<IconButton>(
      find.byKey(const ValueKey('institution_save_action_button')),
    );
    expect(button.color, ThemeData.dark().colorScheme.primary);
    expect(
        find.byTooltip('Remove institution from saved items'), findsOneWidget);
  });
}

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:art_kubus/widgets/home/home_search.dart';
import 'package:flutter/material.dart';
import 'package:art_kubus/widgets/identity/default_portrait.dart';
import 'package:flutter_test/flutter_test.dart';

class _SearchApi implements BackendApiService {
  int requests = 0;
  @override
  Future<List<Map<String, dynamic>>> getSearchSuggestions(
          {required String query,
          int limit = 10,
          bool includeCollections = false,
          bool throwOnFailure = false}) async =>
      [];
  @override
  List<Map<String, dynamic>> normalizeSearchSuggestions(dynamic raw) => [];
  @override
  Future<Map<String, dynamic>> search(
      {required String query,
      String type = 'all',
      int limit = 20,
      int page = 1}) async {
    requests++;
    return {
      'success': requests != 1,
      'results': {
        'institutions': [
          if (query == 'Cuk') {'name': 'Cukrarna', 'id': 'place-1'},
          {'name': 'No target'},
        ]
      }
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final width in [320.0, 390.0, 768.0, 1440.0]) {
    for (final size in [1.0, 2.0]) {
      testWidgets(
          'Home search retry, open, clear and no matches at $width x $size',
          (tester) async {
        tester.view.physicalSize = Size(width, 760);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        String? selected;
        final api = _SearchApi();
        await tester.pumpWidget(MaterialApp(
            locale: const Locale('sl'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: Scaffold(
                body: MediaQuery(
                    data: MediaQueryData(
                        size: Size(width, 760),
                        disableAnimations: true,
                        textScaler: TextScaler.linear(size)),
                    child: HomeSearch(
                        service: HomeSearchService(api: api),
                        select: (r) => selected = r.id,
                        close: () {})))));
        await tester.pumpAndSettle();
        final field = find.byType(TextField);
        final decoration = tester.widget<TextField>(field).decoration!;
        expect(decoration.border, InputBorder.none);
        expect(decoration.enabledBorder, InputBorder.none);
        expect(decoration.focusedBorder, InputBorder.none);
        expect(decoration.errorBorder, InputBorder.none);
        final l = AppLocalizations.of(tester.element(field))!;
        Future<void> wait() async {
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pump();
        }

        await tester.enterText(field, 'C');
        await wait();
        expect(api.requests, 0);
        await tester.enterText(field, 'Cuk');
        await tester.pump();
        expect(tester.widget<HomeMessage>(find.byType(HomeMessage)).text,
            l.commonLoading);
        await wait();
        expect(tester.widget<HomeMessage>(find.byType(HomeMessage)).text,
            l.desktopCommunitySearchFailedTryAgain);
        await tester.tap(find.byType(HomeLink));
        await wait();
        expect(api.requests, 2);
        expect(find.text('No target'), findsNothing);
        final portrait =
            tester.widget<DefaultPortrait>(find.byType(DefaultPortrait));
        expect(portrait.subjectId, 'place-1');
        expect(portrait.isInstitution, isTrue);
        await tester.tap(find.text('Cukrarna'));
        expect(selected, 'place-1');
        await tester.tap(find.byType(HomeSquare).last);
        await tester.pump();
        expect(tester.widget<TextField>(field).controller!.text, isEmpty);
        expect(find.text('Cukrarna'), findsNothing);
        await tester.enterText(field, 'abc');
        await wait();
        expect(tester.widget<HomeMessage>(find.byType(HomeMessage)).text,
            l.commonNoSuggestions);
        expect(tester.takeException(), isNull);
      });
    }
  }
}

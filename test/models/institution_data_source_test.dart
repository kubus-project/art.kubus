import 'package:art_kubus/models/institution.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _osmSource({
  Object? id = 'osm',
  Object? fields = const ['name', 'coordinates'],
  Object? exportUrl = '/api/open-data/institutions-odbl.geojson',
  Object? licenseUrl = 'https://opendatacommons.org/licenses/odbl/1-0/',
  Object? copyrightUrl = 'https://www.openstreetmap.org/copyright',
  Object? sourceUrls = const ['https://www.openstreetmap.org/node/1'],
}) =>
    {
      'id': id,
      'attribution': '© OpenStreetMap contributors',
      'attributionLine': 'Data © OpenStreetMap contributors (ODbL)',
      'license': 'ODbL-1.0',
      'licenseUrl': licenseUrl,
      'copyrightUrl': copyrightUrl,
      'exportUrl': exportUrl,
      'sourceUrls': sourceUrls,
      'fields': fields,
    };

Map<String, dynamic> _payload({Object? dataSources}) => {
      'id': 'inst-1',
      'name': 'Museum',
      'description': '',
      'type': 'museum',
      'address': 'Main Street 1',
      'latitude': 46.05,
      'longitude': 14.5,
      'contactEmail': '',
      'website': '',
      'stats': {
        'totalVisitors': 0,
        'activeEvents': 0,
        'artworkViews': 0,
        'revenue': 0,
        'visitorGrowth': 0,
        'revenueGrowth': 0,
      },
      'createdAt': '2026-07-01T10:00:00.000Z',
      if (dataSources != null) 'dataSources': dataSources,
    };

void main() {
  group('Institution data sources (ODbL credit)', () {
    test('reads the OpenStreetMap credit, licence and export offer', () {
      final institution =
          Institution.fromJson(_payload(dataSources: [_osmSource()]));
      final source = institution.openStreetMapSource!;

      expect(
          source.attributionLine, 'Data © OpenStreetMap contributors (ODbL)');
      expect(source.license, 'ODbL-1.0');
      expect(
          source.licenseUrl, 'https://opendatacommons.org/licenses/odbl/1-0/');
      expect(source.copyrightUrl, 'https://www.openstreetmap.org/copyright');
      expect(source.sourceUrls, ['https://www.openstreetmap.org/node/1']);
      expect(source.fields, ['name', 'coordinates']);
      expect(
        source.exportUri('https://api.example.test/')?.path,
        '/api/open-data/institutions-odbl.geojson',
      );
      expect(
        InstitutionDataSource.openStreetMapExportPath,
        '/api/open-data/institutions-odbl.geojson',
      );
    });

    test('missing OSM URLs receive the canonical licence and export offer', () {
      final source = Institution.fromJson(_payload(dataSources: [
        _osmSource(licenseUrl: null, exportUrl: null),
      ])).openStreetMapSource!;

      expect(
        source.licenseUrl,
        InstitutionDataSource.openStreetMapLicenseUrl,
      );
      expect(
        source.exportUri('https://api.example.test')?.toString(),
        'https://api.example.test${InstitutionDataSource.openStreetMapExportPath}',
      );
    });

    test('accepts the canonical HTTPS export path on the configured API host',
        () {
      final source = Institution.fromJson(_payload(dataSources: [
        _osmSource(
          exportUrl: 'https://api.example.test'
              '${InstitutionDataSource.openStreetMapExportPath}',
        ),
      ])).openStreetMapSource!;

      expect(
        source.exportUri('https://api.example.test')?.toString(),
        'https://api.example.test${InstitutionDataSource.openStreetMapExportPath}',
      );
    });

    test('rejects same-host export URLs outside the canonical endpoint', () {
      final expected =
          'https://api.example.test${InstitutionDataSource.openStreetMapExportPath}';
      for (final exportUrl in [
        'https://api.example.test/api/open-data/custom-export.geojson',
        'https://api.example.test${InstitutionDataSource.openStreetMapExportPath}?token=abc',
        'https://api.example.test${InstitutionDataSource.openStreetMapExportPath}#fragment',
        'https://user:pw@api.example.test${InstitutionDataSource.openStreetMapExportPath}',
        'https://api.example.test:444${InstitutionDataSource.openStreetMapExportPath}',
      ]) {
        final source = Institution.fromJson(_payload(dataSources: [
          _osmSource(exportUrl: exportUrl),
        ])).openStreetMapSource!;

        expect(
          source.exportUri('https://api.example.test')?.toString(),
          expected,
          reason: exportUrl,
        );
      }
    });

    test('drops hostile OpenStreetMap copyright and object URLs', () {
      const hostileUrls = [
        'http://openstreetmap.org/copyright',
        'https://evilopenstreetmap.org/copyright',
        'https://openstreetmap.org.evil.example/copyright',
        'https://user:pw@openstreetmap.org/copyright',
        'ftp://www.openstreetmap.org/copyright',
      ];

      for (final hostileUrl in hostileUrls) {
        final source = Institution.fromJson(_payload(dataSources: [
          _osmSource(
            copyrightUrl: hostileUrl,
            sourceUrls: [hostileUrl],
          ),
        ])).openStreetMapSource!;

        expect(source.copyrightUrl, isNull, reason: hostileUrl);
        expect(source.sourceUrls, isEmpty, reason: hostileUrl);
      }
    });

    test('recognizes normalized OSM ids and the backend alias', () {
      for (final id in ['OSM', ' osm ', ' OpenStreetMap ']) {
        final source = Institution.fromJson(
          _payload(dataSources: [_osmSource(id: id)]),
        ).openStreetMapSource;

        expect(source, isNotNull, reason: 'id=$id');
        expect(source!.isOpenStreetMap, isTrue, reason: 'id=$id');
      }
    });

    test('a payload without data sources has none', () {
      expect(Institution.fromJson(_payload()).dataSources, isEmpty);
      expect(Institution.fromJson(_payload()).openStreetMapSource, isNull);
      expect(Institution.fromJson(_payload(dataSources: 'nope')).dataSources,
          isEmpty);
    });

    test('a source with no derived field is not a source', () {
      final institution = Institution.fromJson(
          _payload(dataSources: [_osmSource(fields: const <String>[])]));
      expect(institution.dataSources, isEmpty);
    });

    test('does not use a foreign export host and falls back on the API host',
        () {
      final institution = Institution.fromJson(_payload(dataSources: [
        _osmSource(
          exportUrl: 'https://evil.example/data.geojson',
          licenseUrl: 'javascript:alert(1)',
          sourceUrls: const [
            'https://user:pw@example.test/x',
            'https://www.openstreetmap.org/way/2',
          ],
        ),
      ]));
      final source = institution.openStreetMapSource!;
      expect(
        source.exportUri('https://api.example.test')?.toString(),
        'https://api.example.test${InstitutionDataSource.openStreetMapExportPath}',
      );
      expect(source.exportUri('http://api.example.test'), isNull);
      expect(
        source.licenseUrl,
        InstitutionDataSource.openStreetMapLicenseUrl,
      );
      expect(source.sourceUrls, ['https://www.openstreetmap.org/way/2']);
    });

    test('non-OpenStreetMap sources never get ODbL fallbacks', () {
      final source = Institution.fromJson(_payload(dataSources: [
        _osmSource(
          id: 'regional-register',
          licenseUrl: null,
          exportUrl: null,
        ),
      ])).dataSources.single;

      expect(source.isOpenStreetMap, isFalse);
      expect(source.licenseUrl, isNull);
      expect(source.effectiveLicenseUrl, isNull);
      expect(source.exportUri('https://api.example.test'), isNull);
    });

    test('survives a JSON round trip', () {
      final institution =
          Institution.fromJson(_payload(dataSources: [_osmSource()]));
      final again = Institution.fromJson(institution.toJson());
      expect(again.dataSources, institution.dataSources);
      expect(
        Institution.fromJson(<String, dynamic>{
          ...institution.toJson(),
          'name': 'X',
        }).dataSources,
        institution.dataSources,
      );
    });
  });
}

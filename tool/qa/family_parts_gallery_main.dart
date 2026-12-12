// Opens the family parts gallery in a debug window. It talks to no server.
//
//   flutter run -d chrome -t tool/qa/family_parts_gallery_main.dart
import 'package:flutter/material.dart';

import 'family_parts_gallery.dart';

void main() => runApp(const _GalleryApp());

class _GalleryApp extends StatefulWidget {
  const _GalleryApp();

  @override
  State<_GalleryApp> createState() => _GalleryAppState();
}

class _GalleryAppState extends State<_GalleryApp> {
  FamilyGalleryPage _page = FamilyGalleryPage.titles;
  bool _dark = false;

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme:
            ThemeData(brightness: _dark ? Brightness.dark : Brightness.light),
        home: Scaffold(
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  for (final page in FamilyGalleryPage.values)
                    TextButton(
                      onPressed: () => setState(() => _page = page),
                      child: Text(page.name),
                    ),
                  TextButton(
                    onPressed: () => setState(() => _dark = !_dark),
                    child: Text(_dark ? 'light' : 'dark'),
                  ),
                ],
              ),
              Expanded(
                child: SingleChildScrollView(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: FamilyPartsGallery(page: _page),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}

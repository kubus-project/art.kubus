import 'package:web/web.dart' as web;

void setWebPageThemeImpl(bool dark) =>
    web.document.documentElement?.classList.toggle('dark', dark);

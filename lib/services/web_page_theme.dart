import 'web_page_theme_stub.dart'
    if (dart.library.js_interop) 'web_page_theme_web.dart';

/// Tells the browser page around the app which theme it wears, so the kubus
/// pointer takes the purple of that theme. Does nothing outside a browser.
void setWebPageTheme({required bool dark}) => setWebPageThemeImpl(dark);

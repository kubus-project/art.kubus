/// Credits copied from web pages can still hold the signs of their markup
/// ("Darij &amp; Ana"). They are shown as people write them.
String? plainCredit(String? value) => value?.replaceAllMapped(
    _markupSign, (match) => _markupSigns[match.group(0)!.toLowerCase()]!);

const Map<String, String> _markupSigns = <String, String>{
  '&amp;': '&',
  '&quot;': '"',
  '&apos;': "'",
  '&#39;': "'",
  '&#039;': "'",
  '&lt;': '<',
  '&gt;': '>',
  '&nbsp;': ' ',
  '&#160;': ' ',
};

final RegExp _markupSign =
    RegExp(_markupSigns.keys.join('|'), caseSensitive: false);

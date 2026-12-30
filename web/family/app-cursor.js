// The same entry point runs on the Flutter launch page and the public HTML documents.
const root = document.documentElement;
// Public documents already apply their chosen palette through data-theme. The
// Flutter launch page wears the theme chosen in the app, or follows the OS while
// the application opens; from then on ThemeProvider keeps the class.
if (document.getElementById('kubus-home-links')) {
  const chosen = root.getAttribute('data-kubus-theme');
  root.classList.toggle('dark', chosen ? chosen === 'dark' : matchMedia('(prefers-color-scheme: dark)').matches);
}
root.dataset.kMember = 'app';
for (const file of ['./k-native-cursor.css', './flutter-cursor.css']) {
  const sheet = document.createElement('link');
  sheet.rel = 'stylesheet';
  sheet.href = new URL(file, import.meta.url).href;
  document.head.append(sheet);
}
void import('./k-cursor.js');

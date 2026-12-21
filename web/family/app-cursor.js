// The same entry point runs on the Flutter launch page and the public HTML documents.
const root = document.documentElement;
// Public documents already apply their chosen palette through data-theme. The
// Flutter launch page follows the OS while the application opens.
if (document.getElementById('kubus-home-links')) {
  const system = matchMedia('(prefers-color-scheme: dark)');
  const syncLaunchTheme = () => root.classList.toggle('dark', system.matches);
  syncLaunchTheme();
  system.addEventListener('change', syncLaunchTheme);
}
root.dataset.kMember = 'app';
for (const file of ['./k-native-cursor.css', './flutter-cursor.css']) {
  const sheet = document.createElement('link');
  sheet.rel = 'stylesheet';
  sheet.href = new URL(file, import.meta.url).href;
  document.head.append(sheet);
}
void import('./k-cursor.js');

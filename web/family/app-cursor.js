// The same entry point runs on the Flutter launch page and the public HTML documents.
const root = document.documentElement;
// Public documents already apply their chosen palette through data-theme. The
// Flutter launch page follows the OS while the application opens.
if (root.dataset.kMember === 'app' && !document.querySelector('[data-kubus-header]')) {
  const system = matchMedia('(prefers-color-scheme: dark)');
  const syncLaunchTheme = () => root.classList.toggle('dark', system.matches);
  syncLaunchTheme();
  system.addEventListener('change', syncLaunchTheme);
}
root.dataset.kMember = 'app';
const sheet = document.createElement('link');
sheet.rel = 'stylesheet';
sheet.href = new URL('./k-native-cursor.css', import.meta.url).href;
document.head.append(sheet);
void import('./k-cursor.js');

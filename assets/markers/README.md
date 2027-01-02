# Map marker SVG exports

An older export of the app's markers. Nothing in `lib/` or `pubspec.yaml` reads it and
it does not show the current markers: the app draws those from `assets/map_models/`
(`tool/export_marker_models.cjs`). It stays because art.kubus.site takes its marker
pictures from here (`scripts/import-app-markers.py` in that repository).

## Where the files are

- `assets/markers/svg/*.svg` — one SVG per MapLibre icon id (e.g. `mk_artwork_active_l_std.svg`)
- `assets/markers/manifest.json` — machine-readable list of all exported icons

## Naming

The file names follow the image names the app used at the time:

- Marker icons:
  - `mk_<type>_<tier>_<l|d>_<std|pro>.svg`
  - `mk_<type>_<tier>_sel_<l|d>_<std|pro>.svg`
- Cluster icons (representative set):
  - `cl_<type>_<label>_<l|d>.svg`

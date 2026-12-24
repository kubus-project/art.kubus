import '../../features/map/capabilities/kubus_map_capabilities.dart';
import '../../features/map/shared/map_spatial_framing.dart';

/// Below the region zoom a globe is showing the world. The desktop and phone
/// maps open a group of markers only when it is pressed (R59/7).
bool isMapWorld(double zoom) =>
    KubusMapCapabilities.current.supportsGlobe &&
    zoom < MapSpatialFraming.regionMinZoom;

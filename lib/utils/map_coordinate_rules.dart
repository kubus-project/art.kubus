import 'package:latlong2/latlong.dart';

/// The one rule for whether a coordinate can be shown on a map or sent to a
/// navigation provider: finite, in range, and not the (0, 0) "no coordinate"
/// default that unlocated records are stored with.
///
/// Artwork, marker and destination surfaces all defer to this function, so
/// they cannot disagree about whether a place has a location.
bool isValidMapCoordinate(LatLng position) {
  final latitude = position.latitude;
  final longitude = position.longitude;
  return isUsableMapCoordinate(latitude, longitude) &&
      !(latitude.abs() < 0.0001 && longitude.abs() < 0.0001);
}

/// Checks whether supplied coordinates can describe a geographic position.
/// Zero is valid in either component, including the point (0, 0).
bool isUsableMapCoordinate(double? latitude, double? longitude) {
  if (latitude == null || longitude == null) return false;
  if (!latitude.isFinite || !longitude.isFinite) return false;
  if (latitude < -90 || latitude > 90) return false;
  if (longitude < -180 || longitude > 180) return false;
  return true;
}

/// What a person typed as a latitude, with a comma or a dot; null unless it
/// is one.
double? parseLatitude(String text) => _typedDegrees(text, 90);

/// The same for a longitude.
double? parseLongitude(String text) => _typedDegrees(text, 180);

double? _typedDegrees(String text, double most) {
  final value = double.tryParse(text.trim().replaceAll(',', '.'));
  return value != null && value.abs() <= most ? value : null;
}

/// The place two typed fields name, or null unless both are good.
LatLng? parseCoordinates(String latitude, String longitude) {
  final lat = parseLatitude(latitude), lng = parseLongitude(longitude);
  return lat == null || lng == null ? null : LatLng(lat, lng);
}

/// The one serialization of a coordinate component for display text and for
/// URIs. Fixed precision keeps values out of exponent notation (a `double`
/// such as 1e-7 would otherwise print as `1e-7`).
String formatMapCoordinate(double value) => value.toStringAsFixed(6);

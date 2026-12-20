import 'package:art_kubus/providers/platform_provider.dart';

/// Returns the shared test platform provider without transferring ownership.
///
/// [PlatformProvider] is a singleton factory. Test trees must provide it by
/// value so disposing a widget tree cannot dispose the process-wide instance.
PlatformProvider qaPlatformProvider() => PlatformProvider();

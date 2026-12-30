import 'package:art_kubus/providers/activation_prompt_provider.dart';
import 'package:art_kubus/providers/map_deep_link_provider.dart';
import 'package:art_kubus/providers/marker_management_provider.dart';
import 'package:art_kubus/providers/presence_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/providers/tile_providers.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

/// What a shell needs besides the common product surface, because it opens on
/// the map.
List<SingleChildWidget> mapShellProviders() => <SingleChildWidget>[
      ChangeNotifierProvider<ActivationPromptProvider>(
          create: (_) => ActivationPromptProvider()),
      ChangeNotifierProvider<MapDeepLinkProvider>(
          create: (_) => MapDeepLinkProvider()),
      ChangeNotifierProvider<MarkerManagementProvider>(
          create: (_) => MarkerManagementProvider()),
      ChangeNotifierProvider<PresenceProvider>(
          create: (_) => PresenceProvider()),
      Provider<TileProviders>(
        create: (context) => TileProviders(context.read<ThemeProvider>()),
        dispose: (_, value) => value.dispose(),
      ),
    ];

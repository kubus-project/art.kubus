import '../models/kubus_node_models.dart';
import 'ar_splat_placement.dart';

class ArSplatCacheLoader {
  ArSplatCacheLoader();

  Future<String> download(SpatialVariant variant) async =>
      throw const ArSplatLoadCancelled();

  void cancelPending() {}

  Future<void> dispose() async {}
}

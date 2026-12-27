import 'package:gal/gal.dart';

abstract interface class GallerySaver {
  Future<void> saveImages(List<String> paths);
}

class GalGallerySaver implements GallerySaver {
  const GalGallerySaver();

  @override
  Future<void> saveImages(List<String> paths) async {
    if (paths.isEmpty) {
      return;
    }
    if (!await Gal.hasPermission(toAlbum: true)) {
      final bool granted = await Gal.requestPermission(toAlbum: true);
      if (!granted) {
        throw StateError('未获得相册保存权限，请在系统设置中开启照片权限');
      }
    }
    for (final String path in paths) {
      await Gal.putImage(path, album: '现场安检台账');
    }
  }
}

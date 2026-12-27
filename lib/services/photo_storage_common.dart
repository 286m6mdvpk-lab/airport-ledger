import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../models/task.dart';

class PhotoCompressionProfile {
  const PhotoCompressionProfile({
    required this.maxSide,
    required this.quality,
  });

  static const PhotoCompressionProfile sign = PhotoCompressionProfile(
    maxSide: 2000,
    quality: 85,
  );

  static const PhotoCompressionProfile luggage = PhotoCompressionProfile(
    maxSide: 1600,
    quality: 78,
  );

  static const PhotoCompressionProfile battery = PhotoCompressionProfile(
    maxSide: 1600,
    quality: 78,
  );

  factory PhotoCompressionProfile.forKind(PhotoKind kind) {
    return switch (kind) {
      PhotoKind.sign => sign,
      PhotoKind.luggage => luggage,
      PhotoKind.battery => battery,
    };
  }

  final int maxSide;
  final int quality;
}

Uint8List compressPhotoBytes(
  Uint8List sourceBytes, {
  required PhotoCompressionProfile profile,
}) {
  final img.Image? decoded = img.decodeImage(sourceBytes);
  if (decoded == null) {
    throw const FormatException('照片无法解码，请重新拍摄或选择');
  }
  img.Image image = img.bakeOrientation(decoded);
  final int longestSide = image.width > image.height ? image.width : image.height;
  if (longestSide > profile.maxSide) {
    final double scale = profile.maxSide / longestSide;
    image = img.copyResize(
      image,
      width: (image.width * scale).round().clamp(1, profile.maxSide),
      height: (image.height * scale).round().clamp(1, profile.maxSide),
      interpolation: img.Interpolation.average,
    );
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: profile.quality));
}

import 'dart:io';

import 'package:material_ui/material_ui.dart';

Widget? buildLocalFileImageImpl({
  required String path,
  Key? key,
  BoxFit fit = BoxFit.cover,
  Alignment alignment = Alignment.center,
  double? width,
  double? height,
  int? cacheWidth,
  FilterQuality filterQuality = FilterQuality.medium,
  bool excludeFromSemantics = false,
  ImageErrorWidgetBuilder? errorBuilder,
}) {
  final file = File(path);
  return Image.file(
    file,
    key: key,
    fit: fit,
    alignment: alignment,
    width: width,
    height: height,
    gaplessPlayback: true,
    cacheWidth: cacheWidth,
    filterQuality: filterQuality,
    excludeFromSemantics: excludeFromSemantics,
    errorBuilder: errorBuilder,
  );
}

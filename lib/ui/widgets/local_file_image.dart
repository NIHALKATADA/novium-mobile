import 'package:material_ui/material_ui.dart';

import 'local_file_image_stub.dart'
    if (dart.library.io) 'local_file_image_io.dart' as impl;

/// Platform-safe local file [Image] builder (`Image.file` on native, `null` on Web).
Widget? buildLocalFileImage({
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
}) => impl.buildLocalFileImageImpl(
  path: path,
  key: key,
  fit: fit,
  alignment: alignment,
  width: width,
  height: height,
  cacheWidth: cacheWidth,
  filterQuality: filterQuality,
  excludeFromSemantics: excludeFromSemantics,
  errorBuilder: errorBuilder,
);

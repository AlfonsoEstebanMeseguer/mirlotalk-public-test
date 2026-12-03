// Gesture -> pixels for the avatar crop (ported from Grasp). Pure, so the part
// that could go wrong silently (uploading a different framing than the one the
// user saw) is checked with numbers in test/features/avatar_test.dart.
import 'dart:ui';

import 'package:flutter/widgets.dart' show Matrix4;

/// Size the image is drawn at before any gesture: BoxFit.cover of a square
/// viewport, so the circle always starts full.
Size coverSize({required Size imageSize, required double viewportSide}) {
  if (imageSize.width <= 0 || imageSize.height <= 0) return Size(viewportSide, viewportSide);
  final scale = viewportSide / (imageSize.width < imageSize.height ? imageSize.width : imageSize.height);
  return Size(imageSize.width * scale, imageSize.height * scale);
}

/// The image region inside the viewport. [matrix] maps child -> viewport
/// (InteractiveViewer: uniform scale + translation only). Clamped to the image;
/// an empty result falls back to the whole image.
Rect computeCropRect({required Matrix4 matrix, required double viewportSide, required Size childSize, required Size imageSize}) {
  final inverse = Matrix4.inverted(matrix).storage;
  // Viewport point -> child point (column-major 4x4: scale and translation).
  Offset toChild(double x, double y) =>
      Offset(inverse[0] * x + inverse[4] * y + inverse[12], inverse[1] * x + inverse[5] * y + inverse[13]);
  final topLeft = toChild(0, 0);
  final bottomRight = toChild(viewportSide, viewportSide);
  final scaleX = imageSize.width / childSize.width;
  final scaleY = imageSize.height / childSize.height;
  final crop = Rect.fromLTRB(
    (topLeft.dx * scaleX).clamp(0.0, imageSize.width),
    (topLeft.dy * scaleY).clamp(0.0, imageSize.height),
    (bottomRight.dx * scaleX).clamp(0.0, imageSize.width),
    (bottomRight.dy * scaleY).clamp(0.0, imageSize.height),
  );
  return crop.width <= 0 || crop.height <= 0 ? Offset.zero & imageSize : crop;
}

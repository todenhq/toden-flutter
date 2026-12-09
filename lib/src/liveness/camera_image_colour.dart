import 'package:camera/camera.dart';

import 'camera_colour.dart';

/// The colour of a camera stream frame (liveness/camera_colour.dart), by its
/// layout: BGRA on iOS; on Android NV21 (one buffer, the interleaved V and U
/// after the luma, as the camera plugin streams it here) or three YUV planes.
/// Any other layout is not measured, so it is never judged.
ColourMeasure measureCameraImage(CameraImage image) {
  try {
    final planes = image.planes;
    if (planes.isEmpty) return ColourMeasure.none;
    final w = image.width, h = image.height;
    switch (image.format.group) {
      case ImageFormatGroup.bgra8888:
        final p = planes.first;
        return measureBgra(p.bytes,
            width: w,
            height: h,
            bytesPerRow: p.bytesPerRow,
            bytesPerPixel: p.bytesPerPixel ?? 4);
      case ImageFormatGroup.nv21 when planes.length == 1:
        final p = planes.first;
        final chromaStart = p.bytesPerRow * h;
        return measureYuv420(
          width: w,
          height: h,
          y: YuvPlane(p.bytes, bytesPerRow: p.bytesPerRow),
          u: YuvPlane(p.bytes,
              bytesPerRow: p.bytesPerRow, bytesPerPixel: 2, offset: chromaStart + 1),
          v: YuvPlane(p.bytes,
              bytesPerRow: p.bytesPerRow, bytesPerPixel: 2, offset: chromaStart),
        );
      case ImageFormatGroup.yuv420 || ImageFormatGroup.nv21
          when planes.length >= 3:
        YuvPlane plane(int i) => YuvPlane(planes[i].bytes,
            bytesPerRow: planes[i].bytesPerRow,
            bytesPerPixel: planes[i].bytesPerPixel ?? 1);
        return measureYuv420(
            width: w, height: h, y: plane(0), u: plane(1), v: plane(2));
      default:
        return ColourMeasure.none;
    }
  } catch (_) {
    // A frame that cannot be read is not evidence of anything.
    return ColourMeasure.none;
  }
}

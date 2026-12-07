import 'dart:math' as math;
import 'dart:ui';

/// Where [p], a point of a [frame]-sized camera frame, shows in a [view] box that a preview of shape [previewAspect]
/// covers (BoxFit.cover). [turns] quarter turns clockwise stand the frame upright; the frame and the preview are both
/// centre crops of the sensor.
Offset frameToView(Offset p, Size frame, int turns, Size previewAspect, Size view) {
  final (q, f) = switch (turns % 4) {
    1 => (Offset(frame.height - p.dy, p.dx), frame.flipped),
    2 => (Offset(frame.width - p.dx, frame.height - p.dy), frame),
    3 => (Offset(p.dy, frame.width - p.dx), frame.flipped),
    _ => (p, frame),
  };
  final aspect = previewAspect.aspectRatio;
  final crop = f.aspectRatio > aspect ? Size(f.height * aspect, f.height) : Size(f.width, f.width / aspect);
  final k = math.max(view.width / crop.width, view.height / crop.height);
  return (q - Offset((f.width - crop.width) / 2, (f.height - crop.height) / 2)) * k +
      Offset((view.width - crop.width * k) / 2, (view.height - crop.height * k) / 2);
}

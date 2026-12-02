import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../sheet/pdf.dart' show SheetInfo, sheetPdf;
import '../sheet/template.dart';
import '../theme.dart';

/// The page that will print: page 1 of the bytes [sheetPdf] makes, the same call printing uses.
/// [specKey] names the sheet (anything that changes it changes the key); [template] is only called when a render starts,
/// and may return null when the sheet cannot be printed yet: what is shown stays as it is.
/// Changes render after a short pause; the last image stays up meanwhile.
class SheetPreview extends ConsumerStatefulWidget {
  const SheetPreview({super.key, required this.specKey, required this.template, this.info = const SheetInfo()});

  final String specKey;
  final Template? Function() template;
  final SheetInfo info;

  @override
  ConsumerState<SheetPreview> createState() => _SheetPreviewState();
}

/// Rendered pages by what they show, newest last, so a rebuild or a step back does not render again.
final _cache = <String, (Uint8List, int, double)>{}; // a map literal keeps insertion order

@visibleForTesting
void clearSheetPreviewCache() => _cache.clear();

class _SheetPreviewState extends ConsumerState<SheetPreview> {
  static const _debounce = Duration(milliseconds: 300);
  Uint8List? _png;
  bool _failed = false;
  int _perPage = 1;
  double _aspect = 210 / 297; // A4 until the first page arrives
  Timer? _timer;
  var _seq = 0;

  String get _key {
    final i = widget.info;
    return [widget.specKey, i.date, i.classes, i.instructions].join('\u0000');
  }

  @override
  void initState() {
    super.initState();
    _render();
  }

  @override
  void didUpdateWidget(SheetPreview old) {
    super.didUpdateWidget(old);
    if (_key != _lastKey) {
      _timer?.cancel();
      _timer = Timer(_debounce, _render);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String? _lastKey;

  Future<void> _render() async {
    final key = _lastKey = _key;
    final seq = ++_seq;
    final cached = _cache.remove(key);
    if (cached != null) {
      _cache[key] = cached;
      return _show(cached.$1, cached.$2, cached.$3);
    }
    try {
      final t = widget.template();
      if (t == null) return;
      final png = await ref.read(sheetRasterProvider)(await sheetPdf(t, info: widget.info));
      // 2 per page prints on a whole A4; 1 per page on the template's own paper (A4 or Letter)
      final aspect = t.perPage > 1 ? 210 / 297 : t.widthMm / t.heightMm;
      _cache[key] = (png, t.perPage, aspect);
      if (_cache.length > 8) _cache.remove(_cache.keys.first);
      if (mounted && seq == _seq) _show(png, t.perPage, aspect);
    } catch (_) {
      if (mounted && seq == _seq) setState(() => _failed = true);
    }
  }

  void _show(Uint8List png, int perPage, double aspect) => setState(() {
        _aspect = aspect;
        _png = png;
        _perPage = perPage;
        _failed = false;
      });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final png = _png;
    return Semantics(
      label: _perPage > 1 ? 'Preview of the sheet, $_perPage sheets per A4 page, cut in half' : 'Preview of the sheet',
      image: true,
      // A tone step behind the page, so the white sheet has an edge in both themes without an outline.
      child: DecoratedBox(
        decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(8)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: _failed
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: Text("Can't show the preview", style: sheetText(13, color: p.muted))),
                )
              : AspectRatio(
                  aspectRatio: _aspect,
                  // Still a white page in dark mode, but dimmed: at this size it would glare.
                  child: Opacity(
                    opacity: Theme.of(context).brightness == Brightness.dark ? .8 : 1,
                    child: ColoredBox(
                      color: Palette.light.paper,
                      child: png == null ? null : Image.memory(png, fit: BoxFit.fill, gaplessPlayback: true, excludeFromSemantics: true),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

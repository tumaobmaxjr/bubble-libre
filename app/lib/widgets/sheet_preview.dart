import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../sheet/pdf.dart' show SheetInfo, sheetPdf;
import '../sheet/template.dart';
import '../theme.dart';
import 'zoom_screen.dart';

/// The page that will print: page 1 of the bytes [sheetPdf] makes, the same call printing uses.
/// [specKey] names the sheet (anything that changes it changes the key); [template] is only called when a render starts,
/// and may return null when the sheet cannot be printed yet: what is shown stays as it is.
/// Changes render after a short pause; the last image stays up meanwhile. It is small; a tap opens it full screen.
class SheetPreview extends ConsumerStatefulWidget {
  const SheetPreview({super.key, required this.specKey, required this.template, this.info = const SheetInfo()});

  final String specKey;
  final Template? Function() template;
  final SheetInfo info;

  @override
  ConsumerState<SheetPreview> createState() => _SheetPreviewState();
}

/// A rendered page 1, the PDF it came from, its sheets per page and its shape.
typedef _Page = ({Uint8List png, Uint8List pdf, int perPage, double aspect});

/// Rendered pages by what they show, newest last, so a rebuild or a step back does not render again.
final _cache = <String, _Page>{}; // a map literal keeps insertion order

@visibleForTesting
void clearSheetPreviewCache() => _cache.clear();

class _SheetPreviewState extends ConsumerState<SheetPreview> {
  static const _debounce = Duration(milliseconds: 300);
  _Page? _page;
  bool _failed = false;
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
      return _show(cached);
    }
    try {
      final t = widget.template();
      if (t == null) return;
      final pdf = await sheetPdf(t, info: widget.info);
      final png = await ref.read(sheetRasterProvider)(pdf);
      // 2 per page prints on a whole A4; 1 per page on the template's own paper (A4 or Letter)
      final aspect = t.perPage > 1 ? 210 / 297 : t.widthMm / t.heightMm;
      final page = _cache[key] = (png: png, pdf: pdf, perPage: t.perPage, aspect: aspect);
      if (_cache.length > 8) _cache.remove(_cache.keys.first);
      if (mounted && seq == _seq) _show(page);
    } catch (_) {
      if (mounted && seq == _seq) setState(() => _failed = true);
    }
  }

  void _show(_Page page) => setState(() {
        _page = page;
        _failed = false;
      });

  /// The same page full screen, rendered again sharp enough to read when zoomed; the small one stands in until then.
  void _enlarge(_Page page) {
    final sharp = ref.read(sheetRasterProvider)(page.pdf, dpi: 220).then<Uint8List?>((png) => png, onError: (_) => null);
    Navigator.push(context, MaterialPageRoute(builder: (_) => ZoomScreen(
      title: 'Preview',
      image: Semantics(
        label: 'Preview of the sheet',
        image: true,
        child: Center(child: FutureBuilder(future: sharp, builder: (context, s) => _paper(context, s.data ?? page.png, page.aspect))),
      ),
    )));
  }

  /// Still a white page in dark mode, but dimmed: it would glare.
  static Widget _paper(BuildContext context, Uint8List? png, double aspect) => AspectRatio(
        aspectRatio: aspect,
        child: Opacity(
          opacity: Theme.of(context).brightness == Brightness.dark ? .8 : 1,
          child: ColoredBox(
            color: Palette.light.paper,
            child: png == null ? null : Image.memory(png, fit: BoxFit.fill, gaplessPlayback: true, excludeFromSemantics: true),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final page = _page;
    final two = (page?.perPage ?? 1) > 1;
    final open = page == null || _failed ? null : () => _enlarge(page);
    return Semantics(
      label: two ? 'Preview of the sheet, ${page!.perPage} sheets per A4 page, cut in half' : 'Preview of the sheet',
      hint: open == null ? null : 'Opens it full screen',
      image: true,
      button: open != null,
      onTap: open,
      excludeSemantics: !_failed,
      // A tone step behind the page, so the white sheet has an edge in both themes without an outline.
      child: Material(
        color: p.soft,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: open,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: _failed
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Center(child: Text("Can't show the preview", style: sheetText(13, color: p.muted))),
                  )
                : Row(spacing: 14, children: [
                    SizedBox(width: 92, child: _paper(context, page?.png, page?.aspect ?? 210 / 297)), // A4 until the first page arrives
                    Expanded(
                      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
                        Text('Preview', style: sheetText(15, weight: FontWeight.w700, color: p.ink)),
                        if (open != null) Text('Tap to enlarge', style: sheetText(13, color: p.muted)),
                        if (two) Text('${page!.perPage} sheets per page', style: sheetText(13, color: p.muted)),
                      ]),
                    ),
                  ]),
          ),
        ),
      ),
    );
  }
}

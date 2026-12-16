import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../widgets/progress.dart';
import '../app_state.dart';
import '../data/import_csv.dart';
import '../data/read_xlsx.dart';
import '../theme.dart';
import 'import_check_screen.dart';

/// Opens the import guide. Returns the students the teacher confirmed on the check screen, else null; nothing is saved here.
/// [removedIdKeys] are the class's removed students, who come back; [existingIdKeys] those already on it; [idDigits] is the ID length quizzes of the class use.
/// [otherClasses] maps the name of every other class to its IDs (by `studentIdKey`), so the check can say which IDs are also there.
Future<ParsedList?> importExcel(BuildContext context,
        {Set<String> removedIdKeys = const {}, Set<String> existingIdKeys = const {}, int idDigits = 6, Map<String, Set<String>> otherClasses = const {}}) =>
    Navigator.push<ParsedList>(
        context,
        MaterialPageRoute(
            builder: (_) => ImportGuideScreen(removedIdKeys: removedIdKeys, existingIdKeys: existingIdKeys, idDigits: idDigits, otherClasses: otherClasses)));

/// What a class list needs, before the teacher chooses a file.
class ImportGuideScreen extends ConsumerStatefulWidget {
  const ImportGuideScreen({super.key, this.removedIdKeys = const {}, this.existingIdKeys = const {}, this.idDigits = 6, this.otherClasses = const {}});

  final Set<String> removedIdKeys, existingIdKeys;
  final int idDigits;
  final Map<String, Set<String>> otherClasses;

  @override
  ConsumerState<ImportGuideScreen> createState() => _ImportGuideScreenState();
}

class _ImportGuideScreenState extends ConsumerState<ImportGuideScreen> {
  String? _problem;
  var _busy = false;

  Future<void> _choose() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final picked = await ref.read(pickListProvider)();
      if (picked == null || !mounted) return;
      final Map<String, List<List<String>>> tabs;
      try {
        tabs = await withProgress(Navigator.of(context), 'Reading the class list…', () => readListFile(picked.bytes));
      } on ImportFileProblem catch (e) {
        if (mounted) setState(() => _problem = e.message);
        return;
      }
      if (!mounted) return;
      setState(() => _problem = null);
      final result = await Navigator.push<ParsedList>(
          context,
          MaterialPageRoute(
              builder: (_) => ImportCheckScreen(fileName: picked.name, tabs: tabs, removedIdKeys: widget.removedIdKeys, existingIdKeys: widget.existingIdKeys, idDigits: widget.idDigits, otherClasses: widget.otherClasses)));
      if (result != null && mounted) Navigator.pop(context, result);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _template() => ref.read(shareTemplateProvider)(templateXlsx(), 'class-list-template.xlsx');

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget cell(String t, {bool head = false}) =>
        Padding(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7), child: Text(t, style: sheetText(14, weight: head ? FontWeight.w800 : FontWeight.w400)));
    TableRow row(List<String> cells, {bool head = false}) =>
        TableRow(decoration: head ? BoxDecoration(color: p.soft) : null, children: [for (final c in cells) cell(c, head: head)]);
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 2, 20, 16), children: [
              Semantics(header: true, child: Text('Import your class list', style: pageTitle(p.ink).copyWith(fontSize: 28))),
              const SizedBox(height: 8),
              Text('Use the Excel file you already have. Each student needs an ID and a name.', style: sheetText(16).copyWith(height: 1.4)),
              if (_problem != null) ...[
                const SizedBox(height: 12),
                Semantics(liveRegion: true, child: Text(_problem!, style: sheetText(15, weight: FontWeight.w700, color: p.red))),
              ],
              const SizedBox(height: 16),
              for (final (i, step) in [
                'Put each student on one row.',
                'Keep a column for the student ID, using numbers only. School-wide IDs or numbers that restart in each class both work.',
                'Keep one column for the full name, or one each for last and first name.',
              ].indexed)
                Padding(padding: const EdgeInsets.only(bottom: 9),
                  // the number hangs left of the text, which starts at 40
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(width: 16, child: Text('${i + 1}.', textAlign: TextAlign.end, style: sheetText(16).copyWith(height: 1.4))),
                    const SizedBox(width: 4),
                    Expanded(child: Text(step, style: sheetText(16).copyWith(height: 1.4))),
                  ]),
                ),
              const SizedBox(height: 7),
              Text('For example', style: sheetText(14, weight: FontWeight.w700, color: p.muted)),
              const SizedBox(height: 8),
              ExcludeSemantics(
                child: Table(border: TableBorder.all(color: p.outline), columnWidths: const {0: IntrinsicColumnWidth()}, children: [
                  row(['ID No.', 'Surname', 'Given name'], head: true),
                  row(['260107', 'Cruz', 'Ben']),
                  row(['260112', 'Dela Cruz', 'Juan']),
                ]),
              ),
              const SizedBox(height: 10),
              Text("Your columns can have any order or heading. You'll check them on the next screen before anything is saved.",
                  style: sheetText(14, color: p.muted).copyWith(height: 1.4)),
            ]),
          ),
          Container(
            decoration: BoxDecoration(color: p.paper, border: Border(top: BorderSide(color: p.hairline))),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              FilledButton(onPressed: _busy ? null : _choose, style: FilledButton.styleFrom(minimumSize: const Size(48, 54), textStyle: sheetText(17, weight: FontWeight.w800)), child: const Text('Choose Excel file')),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: TextButton(
                  style: TextButton.styleFrom(textStyle: sheetText(15, weight: FontWeight.w700).copyWith(decoration: TextDecoration.underline)),
                  onPressed: _template,
                  child: const Text('Get a blank template'),
                ),
              ),
              Text('CSV works too. For an old .xls file, save it as .xlsx first.', textAlign: TextAlign.center, style: sheetText(13, color: p.muted).copyWith(height: 1.4)),
            ]),
          ),
        ]),
      ),
    );
  }
}

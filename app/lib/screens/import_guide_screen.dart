import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/import_csv.dart';
import '../data/read_xlsx.dart';
import '../theme.dart';
import '../widgets/backup_sheet.dart' show withProgress;
import 'import_check_screen.dart';

var _choosing = false; // two quick taps on Import Excel open one file picker

/// Asks for a class list file and shows what it has. Returns the students the teacher confirmed on the check screen, else null;
/// nothing is saved here. A file that can't be read opens the guide with the reason, where another can be chosen.
/// [removedIdKeys] are the class's removed students, who come back; [existingIdKeys] those already on it; [idDigits] is the ID length quizzes of the class use.
/// [otherClasses] maps the name of every other class to its IDs (by `studentIdKey`), so the check can say which IDs are also there.
Future<ParsedList?> importExcel(BuildContext context,
    {Set<String> removedIdKeys = const {}, Set<String> existingIdKeys = const {}, int idDigits = 6, Map<String, Set<String>> otherClasses = const {}}) async {
  final pick = ProviderScope.containerOf(context, listen: false).read(pickListProvider);
  final navigator = Navigator.of(context, rootNavigator: true);
  while (!_choosing) {
    String name = '', problem = '';
    Map<String, List<List<String>>>? tabs;
    _choosing = true;
    try {
      // under the phone's picker; seen while a slow file, as one in Drive, is copied and read
      final read = await withProgress(navigator, 'Opening file…', () async {
        final picked = await pick();
        return picked == null ? null : (picked.name, await readListFile(picked.bytes));
      });
      if (read == null) return null;
      (name, tabs) = read;
    } on ImportFileProblem catch (e) {
      problem = e.message;
    } catch (_) {
      // the picker can't copy the file: usually one that is only in Drive, with no signal
      problem = "This file can't be opened. If it is in Google Drive, download it to the phone first, then try again.";
    } finally {
      _choosing = false;
    }
    if (!context.mounted) return null;
    if (tabs case final tabs?) {
      return Navigator.push<ParsedList>(
          context,
          MaterialPageRoute(
              builder: (_) => ImportCheckScreen(fileName: name, tabs: tabs, removedIdKeys: removedIdKeys, existingIdKeys: existingIdKeys, idDigits: idDigits, otherClasses: otherClasses)));
    }
    if (!await _showGuide(context, problem: problem) || !context.mounted) return null;
  }
  return null;
}

/// True when the teacher tapped Choose Excel file there.
Future<bool> _showGuide(BuildContext context, {String? problem}) async =>
    await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => ImportGuideScreen(problem: problem))) ?? false;

/// The link under an Import Excel button to the guide. [onChoose] does what that button does.
class ImportGuideLink extends StatelessWidget {
  const ImportGuideLink({super.key, required this.onChoose});

  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) => TextButton(
        style: TextButton.styleFrom(
            minimumSize: const Size(48, 48), textStyle: sheetText(14, weight: FontWeight.w700).copyWith(decoration: TextDecoration.underline)),
        onPressed: () async {
          if (await _showGuide(context) && context.mounted) onChoose();
        },
        child: const Text('What should the file look like?', textAlign: TextAlign.center),
      );
}

/// What a class list file needs. Pops true when the teacher wants to choose a file; [problem] says why the last one can't be read.
class ImportGuideScreen extends ConsumerWidget {
  const ImportGuideScreen({super.key, this.problem});

  final String? problem;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
              if (problem != null) ...[
                const SizedBox(height: 12),
                Semantics(liveRegion: true, child: Text(problem!, style: sheetText(15, weight: FontWeight.w700, color: p.red))),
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
              FilledButton(onPressed: () => Navigator.pop(context, true), style: FilledButton.styleFrom(minimumSize: const Size(48, 54), textStyle: sheetText(17, weight: FontWeight.w800)), child: const Text('Choose Excel file')),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: TextButton(
                  style: TextButton.styleFrom(textStyle: sheetText(15, weight: FontWeight.w700).copyWith(decoration: TextDecoration.underline)),
                  onPressed: () => ref.read(shareTemplateProvider)(templateXlsx(), 'class-list-template.xlsx'),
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

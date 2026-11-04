import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/dates.dart';
import '../data/quiz_data.dart';
import '../theme.dart';
import '../widgets/page.dart';
import '../widgets/ruled.dart';
import 'quiz_screen.dart';
import 'sections_editor_screen.dart';

const readyMadeSheets = ['assets/sheets/20-abcd.json', 'assets/sheets/50-abcd.json', 'assets/sheets/10tf-20abcd.json'];

Future<List<Map<String, dynamic>>> _loadSheets() async => [
      for (final path in readyMadeSheets) jsonDecode(await rootBundle.loadString(path, cache: false)) as Map<String, dynamic>
    ];

/// Step 1: pick a ready-made sheet, or build your own.
class NewQuizScreen extends ConsumerStatefulWidget {
  const NewQuizScreen({super.key, @visibleForTesting this.today});

  final DateTime? today;

  @override
  ConsumerState<NewQuizScreen> createState() => _NewQuizScreenState();
}

class _NewQuizScreenState extends ConsumerState<NewQuizScreen> {
  final _name = TextEditingController();
  late final _sheets = _loadSheets();
  late DateTime _date = _day(widget.today ?? DateTime.now());

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  Future<void> _pickDate() async {
    final d = await showDatePicker(
        context: context, initialDate: _date, firstDate: DateTime(2000), lastDate: DateTime(2100));
    if (d != null) setState(() => _date = _day(d));
  }

  /// The size chosen in Settings, else the region's.
  Future<String> _paper() async {
    final region = defaultPaper(View.of(context).platformDispatcher.locale);
    return await ref.read(dbProvider).getPref('paper') ?? region;
  }

  Future<void> _pick(Map<String, dynamic> sheet) async {
    final name = _name.text.trim().isEmpty ? sheet['name'] as String : _name.text.trim();
    final id = await createQuiz(ref.read(dbProvider), {
      'name': name,
      'paper': await _paper(),
      'student_id_digits': 6,
      'sections': sheet['sections'],
    }, quizDate: _date);
    if (mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => QuizScreen(quizId: id)));
  }

  @override
  Widget build(BuildContext context) {
    return TitledPage(
      title: 'New quiz',
      subtitle: 'Pick a sheet',
      body: FutureBuilder(
        future: _sheets,
        builder: (context, snap) => ListView(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 16),
              child: TextField(
                controller: _name,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Quiz name', hintText: 'For example, Math Quiz 3'),
              ),
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 18),
              minTileHeight: 48,
              leading: Icon(Icons.calendar_today_outlined, color: context.palette.ink),
              title: Text('Quiz date', style: sheetText(15)),
              trailing: Text(dayLabel(_date),
                  style: sheetText(15, weight: FontWeight.w700)),
              onTap: _pickDate,
            ),
            RuledList(rows: [
              for (final sheet in snap.data ?? const <Map<String, dynamic>>[])
                RuledRow(
                  title: Text(sheet['name'] as String),
                  onTap: () => _pick(sheet),
                ),
              RuledRow(
                title: const Text('Build your own'),
                subtitle: const Text('Choose the sections yourself'),
                onTap: () async {
                  final paper = await _paper();
                  if (!context.mounted) return;
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(builder: (_) => SectionsEditorScreen(paper: paper, name: _name.text.trim(), quizDate: _date)),
                  );
                },
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

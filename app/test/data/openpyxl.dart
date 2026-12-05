import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// BL_PYTHON, else python3, if it can import openpyxl.
final String? _python = () {
  final python = Platform.environment['BL_PYTHON'] ?? 'python3';
  try {
    return Process.runSync(python, ['-c', 'import openpyxl']).exitCode == 0 ? python : null;
  } on ProcessException {
    return null;
  }
}();

/// In CI (CI=true) these tests must run, so a missing openpyxl fails there rather than skipping.
final String? skipOpenpyxl = _python == null && Platform.environment['CI'] == null
    ? 'openpyxl not found: set BL_PYTHON to a Python that has it (python3 -m pip install openpyxl)'
    : null;

/// What [script] prints, with `wb` the workbook at [path] and `json` imported.
Future<String> openpyxl(String path, String script) async {
  final out = await Process.run(_python!, ['-c', 'import json, sys, openpyxl\nwb = openpyxl.load_workbook(sys.argv[1])\n$script', path],
      stdoutEncoding: utf8);
  expect(out.exitCode, 0, reason: '${out.stderr}');
  return out.stdout as String;
}

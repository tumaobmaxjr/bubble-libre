import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// tool/version_code.sh: the versionCode every build uses (issue #20).
void main() {
  Future<ProcessResult> code(String v) => Process.run('bash', ['tool/version_code.sh', v]);

  test('codes follow the version: betas below their stable, a hotfix above, the next minor above that', () async {
    for (final (v, c) in [('1.0.0-beta.2', '1000002'), ('1.0.0-beta.98', '1000098'), ('1.0.0', '1000099'), ('1.0.1', '1000199'), ('1.1.0-beta.1', '1010001'), ('2.0.0', '2000099')]) {
      expect((await code(v)).stdout.toString().trim(), c, reason: v);
    }
  });

  test('versions the scheme cannot hold are refused', () async {
    for (final v in ['1.0.0-beta.0', '1.0.0-beta.99', '1.100.0', '1.0.100', '1.0', 'x']) {
      expect((await code(v)).exitCode, isNot(0), reason: v);
    }
  });
}

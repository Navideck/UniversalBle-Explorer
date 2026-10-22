import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

/// Host-side driver for `integration_test/screenshot.dart`.
///
/// The app itself is sandboxed on macOS, so it cannot write into the repository.
/// Screenshots are collected in `binding.reportData` and written here instead.
Future<void> main() {
  return integrationDriver(
    writeResponseOnFailure: true,
    responseDataCallback: (data) async {
      final screenshots = data?['screenshots'];
      if (screenshots is! List) return;

      for (final entry in screenshots) {
        if (entry is! Map) continue;

        final path = entry['screenshotName'];
        final bytes = entry['bytes'];
        if (path is! String || bytes is! List) continue;

        final file = File(path);
        await file.parent.create(recursive: true);
        await file.writeAsBytes(bytes.cast<int>());
        stdout.writeln('Wrote $path (${bytes.length} bytes)');
      }
    },
  );
}

import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver(
  writeResponseOnFailure: true,
  responseDataCallback: (data) async {
    final steps = data?['stepLog'];
    if (steps is List) {
      for (final entry in steps.whereType<Map<String, dynamic>>()) {
        if (entry['status'] == 'start') {
          stdout.writeln('Designer step: ${entry['step']}');
        }
      }
    }
    await writeResponseData(data);
  },
);

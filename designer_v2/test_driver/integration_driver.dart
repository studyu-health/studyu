import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver(
  writeResponseOnFailure: true,
  responseDataCallback: (data) async {
    final steps = data?['stepLog'];
    if (steps is List) {
      for (final entry in steps.whereType<Map<String, dynamic>>()) {
        if (entry['status'] == 'failure' ||
            entry['status'] == 'test-framework-error') {
          final message = entry['error'].toString().split('\n').first;
          stderr.writeln('Designer failure at ${entry['step']}: $message');
        } else if (entry['status'] == 'start') {
          stdout.writeln('Designer step: ${entry['step']}');
        }
      }
    }
    await writeResponseData(data);
  },
);

import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver(
  writeResponseOnFailure: true,
  responseDataCallback: (data) async {
    await writeResponseData(data);
    if (data?['lastStatus'] != 'completed') {
      throw StateError(
        'The Designer integration flow did not finish. '
        'Last reported step: ${data?['lastStep'] ?? 'none'}.',
      );
    }
  },
);

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:studyu_core/core.dart';
import 'package:studyu_flutter_common/src/utils/date_time_format.dart';
import 'package:studyu_flutter_common/src/utils/user.dart';

void main() {
  test('infers date format from locale', () {
    expect(
      DateTimeFormat.defaultDateFormat(const Locale('de', 'DE')),
      DateFormatPreference.german,
    );
    expect(
      DateTimeFormat.defaultDateFormat(const Locale('en', 'US')),
      DateFormatPreference.us,
    );
    expect(
      DateTimeFormat.defaultDateFormat(const Locale('en', 'GB')),
      DateFormatPreference.european,
    );
    expect(
      DateTimeFormat.defaultDateFormat(const Locale('en', 'AU')),
      DateFormatPreference.european,
    );
    expect(
      DateTimeFormat.defaultDateFormat(const Locale('en', 'IE')),
      DateFormatPreference.european,
    );
    expect(
      DateTimeFormat.defaultDateFormat(const Locale('fr', 'FR')),
      DateFormatPreference.iso,
    );
  });

  test('infers time format from locale', () {
    expect(
      DateTimeFormat.defaultTimeFormatForLocale(const Locale('en', 'US')),
      TimeFormatPreference.h12,
    );
    expect(
      DateTimeFormat.defaultTimeFormatForLocale(const Locale('en', 'GB')),
      TimeFormatPreference.h24,
    );
    expect(
      DateTimeFormat.defaultTimeFormatForLocale(const Locale('de', 'DE')),
      TimeFormatPreference.h24,
    );
  });

  test('uses the supplied locale for default formatting', () async {
    await initializeDateFormatting('de_DE');
    expect(
      DateTimeFormat.formatDateForLocale(
        const Locale('de', 'DE'),
        DateTime(2024, 12, 31),
      ),
      '31.12.2024',
    );
    expect(
      DateTimeFormat.formatTimeForLocale(
        const Locale('en', 'US'),
        const TimeOfDay(hour: 14, minute: 30),
      ),
      '2:30 PM',
    );
  });

  test('formats time with the selected preference', () {
    const time = TimeOfDay(hour: 14, minute: 30);

    expect(
      DateTimeFormat.formatTimeForLocale(
        const Locale('en', 'US'),
        time,
        preference: TimeFormatPreference.h12,
      ),
      '2:30 PM',
    );
    expect(
      DateTimeFormat.formatTimeForLocale(
        const Locale('en', 'US'),
        time,
        preference: TimeFormatPreference.h24,
      ),
      '14:30',
    );
  });

  test('formats dates and date-times with explicit preferences', () {
    final dateTime = DateTime(2024, 12, 31, 14, 30);

    expect(
      DateTimeFormat.formatDateForLocale(
        const Locale('en', 'US'),
        dateTime,
        preference: DateFormatPreference.iso,
      ),
      '2024-12-31',
    );
    expect(
      DateTimeFormat.formatDateTimeForLocale(
        const Locale('en', 'US'),
        dateTime,
        datePreference: DateFormatPreference.european,
        timePreference: TimeFormatPreference.h24,
      ),
      '31/12/2024 14:30',
    );
  });

  testWidgets('uses MediaQuery preferences with a BuildContext', (
    tester,
  ) async {
    Future<void> verify(
      bool? alwaysUse24HourFormat,
      String expectedTime,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en', 'US'),
          home: MediaQuery(
            data: MediaQueryData(
              alwaysUse24HourFormat: alwaysUse24HourFormat ?? false,
            ),
            child: Builder(
              builder: (context) {
                if (alwaysUse24HourFormat == null) {
                  expect(
                    DateTimeFormat.defaultTimeFormatForLocale(
                      const Locale('en', 'US'),
                    ),
                    TimeFormatPreference.h12,
                  );
                } else {
                  expect(
                    DateTimeFormat.defaultTimeFormat(context),
                    alwaysUse24HourFormat
                        ? TimeFormatPreference.h24
                        : TimeFormatPreference.h12,
                  );
                }
                expect(
                  DateTimeFormat.formatDate(
                    context,
                    DateTime(2024, 12, 31),
                    preference: DateFormatPreference.iso,
                  ),
                  '2024-12-31',
                );
                expect(
                  DateTimeFormat.formatTime(
                    context,
                    const TimeOfDay(hour: 14, minute: 30),
                  ),
                  expectedTime,
                );
                expect(
                  DateTimeFormat.formatDateTime(
                    context,
                    DateTime(2024, 12, 31, 14, 30),
                  ),
                  '${DateTimeFormat.formatDateForLocale(const Locale('en', 'US'), DateTime(2024, 12, 31))} $expectedTime',
                );
                return const SizedBox();
              },
            ),
          ),
        ),
      );
    }

    await verify(false, '2:30 PM');
    await verify(true, '14:30');
  });

  testWidgets('uses platform defaults without MediaQuery', (tester) async {
    tester.platformDispatcher.localeTestValue = const Locale('en', 'US');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);

    await tester.pumpWidget(
      Builder(
        builder: (context) {
          expect(DateTimeFormat.defaultDateFormat(), DateFormatPreference.us);
          expect(
            DateTimeFormat.defaultTimeFormat(context),
            TimeFormatPreference.h12,
          );
          return const SizedBox();
        },
      ),
    );
  });

  test(
    'concurrent participant requests share one signup and allow retries',
    () async {
      final pending = Completer<bool>();
      var attempts = 0;
      Future<bool> authenticate() => ensureParticipantSignedIn(
        isSignedIn: () => false,
        signIn: () async => false,
        signUp: () {
          attempts++;
          return pending.future;
        },
      );

      final first = authenticate();
      final second = authenticate();
      expect(second, same(first));
      pending.complete(false);
      expect(await first, isFalse);
      expect(attempts, 1);
      await authenticate();
      expect(attempts, 2);
    },
  );

  test('ensureParticipantSignedIn returns true for existing session', () async {
    var signInCalls = 0;
    var signUpCalls = 0;

    final success = await ensureParticipantSignedIn(
      isSignedIn: () => true,
      signIn: () async {
        signInCalls++;
        return false;
      },
      signUp: () async {
        signUpCalls++;
        return false;
      },
    );

    expect(success, isTrue);
    expect(signInCalls, 0);
    expect(signUpCalls, 0);
  });

  test(
    'ensureParticipantSignedIn reuses stored participant credentials',
    () async {
      var signUpCalls = 0;

      final success = await ensureParticipantSignedIn(
        isSignedIn: () => false,
        signIn: () async => true,
        signUp: () async {
          signUpCalls++;
          return true;
        },
      );

      expect(success, isTrue);
      expect(signUpCalls, 0);
    },
  );

  test(
    'ensureParticipantSignedIn signs up when no session can be restored',
    () async {
      var signUpCalls = 0;

      final success = await ensureParticipantSignedIn(
        isSignedIn: () => false,
        signIn: () async => false,
        signUp: () async {
          signUpCalls++;
          return true;
        },
      );

      expect(success, isTrue);
      expect(signUpCalls, 1);
    },
  );

  group('shared participant sign-in', () {
    tearDown(resetParticipantSignInForTesting);

    test(
      'a throwing signUp reaches both callers, clears state, allows retry',
      () async {
        final gate = Completer<void>();
        var signUpCalls = 0;
        Future<bool> failing() async {
          signUpCalls++;
          await gate.future;
          throw StateError('signup failed');
        }

        final first = ensureParticipantSignedIn(
          isSignedIn: () => false,
          signIn: () async => false,
          signUp: failing,
        );
        final second = ensureParticipantSignedIn(
          isSignedIn: () => false,
          signIn: () async => false,
          signUp: failing,
        );
        final expectFirst = expectLater(first, throwsStateError);
        final expectSecond = expectLater(second, throwsStateError);
        gate.complete();
        await expectFirst;
        await expectSecond;
        expect(signUpCalls, 1);

        final retry = await ensureParticipantSignedIn(
          isSignedIn: () => false,
          signIn: () async => false,
          signUp: () async => true,
        );
        expect(retry, isTrue);
      },
    );
  });
}

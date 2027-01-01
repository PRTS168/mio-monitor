import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mio_ui/ui/mio_haptic_binding.dart';
import 'package:mio_ui/ui/mio_haptics.dart';
import 'package:prism_ui/prism_ui.dart';

/// Mirrors production's messenger decoration while preserving test transport.
class _RoutedBinding extends AutomatedTestWidgetsFlutterBinding {
  late TestDefaultBinaryMessenger platform;

  @override
  TestDefaultBinaryMessenger createBinaryMessenger() {
    platform = super.createBinaryMessenger();
    return TestDefaultBinaryMessenger(MioHapticBinaryMessenger(platform));
  }
}

void main() {
  final binding = _RoutedBinding();
  final calls = <MethodCall>[];
  final nativeCalls = <MethodCall>[];
  List<MethodCall> pulses() => nativeCalls;

  setUp(() {
    MioHaptics.resetForTest();
    calls.clear();
    nativeCalls.clear();
    binding.platform.setMockMethodCallHandler(MioHaptics.nativeChannel, (
      call,
    ) async {
      nativeCalls.add(call);
      return null;
    });
    binding.platform.setMockMethodCallHandler(SystemChannels.platform, (
      call,
    ) async {
      calls.add(call);
      return call.method == 'test.echo' ? call.arguments : null;
    });
  });

  tearDown(() {
    binding.platform.setMockMethodCallHandler(SystemChannels.platform, null);
    binding.platform.setMockMethodCallHandler(MioHaptics.nativeChannel, null);
    MioHaptics.resetForTest();
  });

  test('an existing test binding is never replaced', () {
    expect(MioHapticWidgetsBinding.ensureInitialized(), same(binding));
  });

  test(
    'disabled native and Mio feedback complete without platform vibration',
    () async {
      MioHaptics.enabled = false;
      await HapticFeedback.selectionClick();
      await HapticFeedback.heavyImpact();
      await MioHaptics.confirm();
      expect(pulses(), isEmpty);
    },
  );

  test(
    'native selection and explicit confirmation combine into one stronger pulse',
    () async {
      await Future.wait(<Future<void>>[
        HapticFeedback.selectionClick(),
        MioHaptics.confirm(),
      ]);
      expect(pulses(), hasLength(1));
      expect(pulses().single.arguments, <String, Object?>{
        'type': 'HapticFeedbackType.mediumImpact',
      });
    },
  );

  test(
    'click sound remains intact and its added vibration obeys the switch',
    () async {
      await SystemSound.play(SystemSoundType.click);
      await Future<void>.delayed(Duration.zero);
      expect(
        calls.where((call) => call.method == 'SystemSound.play'),
        hasLength(1),
      );
      expect(pulses(), hasLength(1));
      expect(pulses().single.arguments, <String, Object?>{
        'type': 'HapticFeedbackType.selectionClick',
      });
      MioHaptics.enabled = false;
      await SystemSound.play(SystemSoundType.click);
      expect(
        calls.where((call) => call.method == 'SystemSound.play'),
        hasLength(2),
      );
      expect(pulses(), hasLength(1));
    },
  );

  test('all sources share the monotonic debounce window', () async {
    var elapsed = Duration.zero;
    MioHaptics.resetForTest(elapsed: () => elapsed);
    await HapticFeedback.selectionClick();
    elapsed += const Duration(milliseconds: 35);
    await MioHaptics.warning();
    expect(pulses(), hasLength(1));
    elapsed += const Duration(milliseconds: 1);
    await MioHaptics.toggle();
    expect(pulses(), hasLength(2));
  });

  test(
    'unrelated platform methods and binary channels retain their replies',
    () async {
      expect(
        await SystemChannels.platform.invokeMethod<String>('test.echo', 'ok'),
        'ok',
      );
      final response = ByteData(2)..setInt16(0, 1234);
      binding.platform.setMockMessageHandler(
        'test/other',
        (_) async => response,
      );
      addTearDown(
        () => binding.platform.setMockMessageHandler('test/other', null),
      );
      expect(
        await binding.defaultBinaryMessenger.send('test/other', ByteData(1)),
        same(response),
      );
      expect(pulses(), isEmpty);
    },
  );

  test(
    'incoming messages retain their handler and response callback',
    () async {
      final response = ByteData(1)..setInt8(0, 42);
      binding.defaultBinaryMessenger.setMessageHandler(
        'test/incoming',
        (_) async => response,
      );
      addTearDown(
        () => binding.defaultBinaryMessenger.setMessageHandler(
          'test/incoming',
          null,
        ),
      );
      ByteData? reply;
      await binding.platform.handlePlatformMessage(
        'test/incoming',
        ByteData(1),
        (data) => reply = data,
      );
      expect(reply?.getInt8(0), 42);
      expect(pulses(), isEmpty);
    },
  );

  test('missing haptic support never fails the calling interaction', () async {
    binding.platform.setMockMethodCallHandler(
      MioHaptics.nativeChannel,
      (_) async => throw MissingPluginException(),
    );
    binding.platform.setMockMethodCallHandler(
      SystemChannels.platform,
      (_) async => throw MissingPluginException(),
    );
    await HapticFeedback.heavyImpact();
    MioHaptics.resetForTest();
    await MioHaptics.success();
    await Future<void>.delayed(Duration.zero);
  });

  test(
    'Android uses the dedicated native channel without decor-view messages',
    () async {
      await MioHaptics.tap();
      expect(nativeCalls.single.method, 'pulse');
      expect(
        calls.where((call) => call.method == 'HapticFeedback.vibrate'),
        isEmpty,
      );
    },
  );

  test(
    'a queued pulse is dropped if the app switch is disabled before flush',
    () async {
      final queued = MioHaptics.confirm();
      MioHaptics.enabled = false;
      await queued;
      expect(nativeCalls, isEmpty);
    },
  );

  test(
    'interactions and later feedback never wait for a stuck native reply',
    () async {
      final reply = Completer<void>();
      var elapsed = Duration.zero;
      MioHaptics.resetForTest(elapsed: () => elapsed);
      binding.platform.setMockMethodCallHandler(MioHaptics.nativeChannel, (
        call,
      ) async {
        nativeCalls.add(call);
        await reply.future;
        return null;
      });
      await MioHaptics.confirm().timeout(const Duration(seconds: 1));
      expect(nativeCalls, hasLength(1));
      elapsed += MioHaptics.minGap;
      await HapticFeedback.selectionClick().timeout(const Duration(seconds: 1));
      expect(nativeCalls, hasLength(2));
      reply.complete();
      await Future<void>.delayed(Duration.zero);
    },
  );

  test('Flutter-only hosts fall back without recursively rerouting', () async {
    binding.platform.setMockMethodCallHandler(
      MioHaptics.nativeChannel,
      (_) async => throw MissingPluginException(),
    );
    await MioHaptics.tap();
    await Future<void>.delayed(Duration.zero);
    expect(
      calls.where((call) => call.method == 'HapticFeedback.vibrate'),
      hasLength(1),
    );
    expect(nativeCalls, isEmpty);
  });

  test(
    'late missing-plugin errors cannot replay a tap after disabling',
    () async {
      final reply = Completer<void>();
      binding.platform.setMockMethodCallHandler(MioHaptics.nativeChannel, (
        call,
      ) async {
        await reply.future;
        throw MissingPluginException();
      });
      await MioHaptics.tap();
      MioHaptics.enabled = false;
      reply.complete();
      await Future<void>.delayed(Duration.zero);
      expect(
        calls.where((call) => call.method == 'HapticFeedback.vibrate'),
        isEmpty,
      );
    },
  );

  testWidgets(
    'an unmodified Prism press has one gated pulse and no rebuild pulse',
    (tester) async {
      await tester.pumpWidget(
        PrismApp(
          debugShowCheckedModeBanner: false,
          home: Center(
            child: PressSurface(
              fill: const Color(0xFFFFFFFF),
              shape: AppShape.all(12),
              onPressed: MioHaptics.confirm,
              child: const Padding(
                padding: EdgeInsets.all(20),
                child: Text('确认'),
              ),
            ),
          ),
        ),
      );
      expect(pulses(), isEmpty);
      await tester.tap(find.text('确认'));
      await tester.pump();
      expect(pulses(), hasLength(1));
      expect(pulses().single.arguments, <String, Object?>{
        'type': 'HapticFeedbackType.mediumImpact',
      });
      MioHaptics.enabled = false;
      await tester.tap(find.text('确认'));
      await tester.pump();
      expect(pulses(), hasLength(1));
      await tester.pump(const Duration(seconds: 1));
      expect(pulses(), hasLength(1));
    },
  );
}

import 'package:darmalton_pharmacy/src/app.dart';
import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'language_settings_test.dart' show MemorySettingsCache;

void main() {
  testWidgets(
    'thumbnail skeleton stops and resumes on either app or OS reduced motion without remounting',
    (tester) async {
      final cache = MemorySettingsCache()..settings = {'reduce_motion': true};
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(
              body: Center(child: SkeletonBox(width: 86, height: 52)),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      final container = ProviderContainer(
        overrides: [
          localCacheProvider.overrideWithValue(cache),
          routerProvider.overrideWithValue(router),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await container.read(appSettingsProvider.future);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const PharmacyApp(),
        ),
      );
      await tester.pump();
      final skeleton = find.byType(SkeletonBox);
      final animated = find.descendant(
        of: skeleton,
        matching: find.byType(AnimatedBuilder),
      );
      final element = tester.element(skeleton);
      Color color() =>
          (tester
                      .widget<Container>(
                        find.descendant(
                          of: skeleton,
                          matching: find.byType(Container),
                        ),
                      )
                      .decoration
                  as BoxDecoration)
              .color!;
      Future<void> preference(bool enabled) async {
        await container
            .read(appSettingsProvider.notifier)
            .save(AppSettings(reduceMotion: enabled));
        await tester.pump();
      }

      Future<void> checkStatic() async {
        expect(animated, findsNothing);
        final rest = color();
        await tester.pump(const Duration(seconds: 1));
        expect(color(), rest);
        expect(tester.getSize(skeleton), const Size(86, 52));
        expect(tester.element(skeleton), same(element));
        expect(tester.binding.transientCallbackCount, 0);
      }

      await checkStatic();
      await preference(false);
      expect(animated, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 200));
      final moving = color();
      await tester.pump(const Duration(milliseconds: 200));
      expect(color(), isNot(moving));
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      await tester.pump();
      await checkStatic();
      await preference(true);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: false);
      await tester.pump();
      await checkStatic();
      await preference(false);
      expect(animated, findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );
}

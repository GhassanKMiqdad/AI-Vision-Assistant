// Layout contracts of the redesign that goldens don't prove.
import 'package:ai_vision_assistant/core/widgets/annotations.dart';
import 'package:ai_vision_assistant/features/session/session_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app.dart';
import '../support/fixtures.dart';
import '../support/harness.dart';

Finder key(String k) => find.byKey(ValueKey(k));

void main() {
  setUpAll(loadAvaFonts);

  for (final size in const [Size(360, 800), Size(390, 844)]) {
    for (final lang in const ['ar', 'en']) {
      testWidgets('all three upload actions are on screen · $lang · ${size.width.toInt()}×${size.height.toInt()}', (t) async {
        // Basic mode: the tallest banner that can sit above the actions.
        await pumpApp(t, size: size, lang: lang, adapter: appBackend(visionMode: 'basic'));
        final navTop = t.getRect(key('nav-home')).top;
        for (final action in ['action-capture', 'action-library', 'action-document']) {
          final r = t.getRect(key(action));
          expect(r.top, greaterThanOrEqualTo(0), reason: action);
          expect(r.bottom, lessThanOrEqualTo(navTop), reason: '$action must not need scrolling');
          expect(r.height, greaterThanOrEqualTo(48), reason: '$action touch target');
        }
        expect(size.height - navTop, lessThanOrEqualTo(80), reason: 'the navigation is a bar, not a page');
        for (final nav in ['nav-home', 'nav-history', 'nav-settings']) {
          expect(t.getRect(key(nav)).bottom, lessThanOrEqualTo(size.height));
        }
      });
    }
  }

  for (final lang in const ['ar', 'en']) {
    testWidgets('the composer stays above the open keyboard · $lang', (t) async {
          await pumpHarness(
        t,
        const SessionScreen(sessionId: sessionId),
        options: HarnessOptions(language: lang),
        adapter: appBackend(),
      );
      await pumpFrames(t, 600);
      await t.tap(key('composer'));
      const keyboard = 336.0;
      t.view.viewInsets = const FakeViewPadding(bottom: keyboard * 2);
      await pumpFrames(t, 600);
      final visible = 844 - keyboard;
      expect(t.getRect(key('composer')).bottom, lessThanOrEqualTo(visible));
      expect(t.getRect(key('composer-send')).bottom, lessThanOrEqualTo(visible));
      expect(t.getRect(key('composer')).top, greaterThan(0));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('document pages: choosing page 2 loads page 2 and drops page 1 boxes', (t) async {
      final adapter = appBackend(session: pdfSessionJson());
    await pumpHarness(
      t,
      const SessionScreen(sessionId: sessionId),
      options: const HarnessOptions(language: 'en', size: Size(390, 1200)),
      adapter: adapter,
    );
    await pumpFrames(t, 600);
    List<PlateAnnotation> boxes() => t.widget<RegionOverlay>(find.byType(RegionOverlay)).annotations;
    expect(key('page-strip'), findsOneWidget);
    expect(boxes().map((a) => a.label), contains('Coffee mug'));

    await t.tap(key('page-thumb-2'));
    await pumpFrames(t, 600);
    expect(adapter.requests.map((r) => r.path), contains('/sessions/$sessionId/pages/2/image'));
    expect(boxes().map((a) => a.label), ['Line on page 2']);
  });

  testWidgets('"Read text" opens on the text', (t) async {
    final session = pdfSessionJson();
    session['analyses'] = [
      {...(session['analyses'] as List).first as Map<String, dynamic>, 'kind': 'ocr'},
    ];
    await pumpHarness(
      t,
      const SessionScreen(sessionId: sessionId),
      options: const HarnessOptions(language: 'en', size: Size(390, 1600)),
      adapter: appBackend(session: session),
    );
    await pumpFrames(t, 600);
    expect(key('section-text'), findsOneWidget);
    expect(find.textContaining('Line on page 1'), findsWidgets);
  });

  testWidgets('a live result without a page list never says "no model looked"', (t) async {
    for (final (pages, shown) in [
      (const [1], findsOneWidget),
      (const <int>[], findsNothing),
    ]) {
      await pumpHarness(
        t,
        SessionScreen(key: ValueKey(pages.length), sessionId: sessionId),
        options: const HarnessOptions(language: 'en', size: Size(390, 1600)),
        adapter: appBackend(session: pdfSessionJson(visualPages: pages)),
      );
      await pumpFrames(t, 600);
      expect(key('scope-text'), findsOneWidget);
      expect(key('scope-visual'), shown);
    }
  });

  testWidgets('inspect: boxes stay glued to the image at any zoom, unmirrored in RTL', (t) async {
      await pumpHarness(t, const SessionScreen(sessionId: sessionId), adapter: appBackend());
    await pumpFrames(t, 600);
    await t.tap(key('source-inspect'));
    await pumpFrames(t, 600);
    final image = find.descendant(of: key('inspect-frame'), matching: find.byType(Image));
    final overlay = find.descendant(of: key('inspect-frame'), matching: key('region-overlay'));
    await settleImages(t);

    void aligned() {
      final i = t.getRect(image);
      final o = t.getRect(overlay);
      for (final (a, b) in [(i.left, o.left), (i.top, o.top), (i.right, o.right), (i.bottom, o.bottom)]) {
        expect(a, closeTo(b, 0.01));
      }
    }

    aligned();
    final before = t.getRect(image).width;
    t.widget<InteractiveViewer>(key('inspect-viewer')).transformationController!.value = Matrix4.identity()
      ..translateByDouble(-120, -80, 0, 1)
      ..scaleByDouble(3, 3, 1, 1);
    await t.pump();
    expect(t.getRect(image).width, closeTo(before * 3, 0.5));
    aligned();
    expect(Directionality.of(t.element(overlay)), TextDirection.ltr);
    await t.tap(key('inspect-close'));
    await pumpFrames(t, 600);
    expect(key('inspect-view'), findsNothing);
  });
}

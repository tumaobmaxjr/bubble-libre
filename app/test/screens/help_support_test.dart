import 'dart:io';

import 'package:bubblelibre/app_version.dart';
import 'package:bubblelibre/screens/help_screen.dart';
import 'package:bubblelibre/screens/settings_screen.dart';
import 'package:bubblelibre/open_link.dart';
import 'package:bubblelibre/screens/support_screen.dart';
import 'package:bubblelibre/theme.dart';
import 'package:bubblelibre/widgets/ruled.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'harness.dart';

/// Records what the app asks the phone to open; [answer] is what the phone says: true, false or an error to throw.
class FakeLauncher extends UrlLauncherPlatform {
  final opened = <(String, PreferredLaunchMode)>[];
  Object answer = true;

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    opened.add((url, options.mode));
    return answer is bool ? answer as bool : throw answer;
  }
}

const warning = 'Don\'t send student names or photos of real sheets.';
const messageSaid = 'Message the developer, Max, on Messenger. $warning';
const noBrowser = 'No browser could open it. Visit bubblelibre.vercel.app on any device.';
const noMessenger = 'Nothing could open Messenger. Message Max at m.me/tumaobmaxjr from any device.';
const intro = 'BubbleLibre is free, has no ads, and never will. It\'s made by one developer, Max. If it saves you time, buy him a coffee.';
const qrSaid = 'MariBank QR Ph code for Max. Scan it with GCash, Maya or a bank app.';

/// Each row of Settings that leaves the app: title, what a screen reader says, the URL, the snack bar.
const rows = [
  ('Report a problem', 'Report a problem, opens the website\'s form in your browser. $warning',
      'https://bubblelibre.vercel.app/contact?v=1.2.0%2B14', noBrowser),
  ('Message the developer', messageSaid, 'https://m.me/tumaobmaxjr', noMessenger),
  ('How to use', 'How to use, opens in your browser', 'https://bubblelibre.vercel.app/guide', noBrowser),
  ('About BubbleLibre', 'About BubbleLibre, opens in your browser', 'https://bubblelibre.vercel.app/about', noBrowser),
  ('Privacy', 'Privacy, opens in your browser', 'https://bubblelibre.vercel.app/privacy', noBrowser),
  ('Website', 'Website, opens in your browser', 'https://bubblelibre.vercel.app/', noBrowser),
];

void main() {
  setUpAll(loadBundledFont);

  late FakeLauncher launcher;
  setUp(() => UrlLauncherPlatform.instance = launcher = FakeLauncher());

  final faked = <Override>[appVersionProvider.overrideWith((ref) async => '1.2.0 (14)')];

  Future<void> pumpSettings(WidgetTester tester, {List<Override>? overrides, double height = 2000, Brightness brightness = Brightness.light}) =>
      pumpScreen(tester, testDb(tester), const SettingsScreen(), height: height, overrides: overrides ?? faked, brightness: brightness, version: null);

  Future<void> pumpHelp(WidgetTester tester, {List<Override>? overrides, double height = 1400}) =>
      pumpScreen(tester, testDb(tester), const HelpScreen(), height: height, overrides: overrides ?? faked, version: null);

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await settle(tester);
  }

  /// The Settings row, not the About eyebrow or the Privacy one above it.
  Finder row(String said) => find.bySemanticsLabel(said);

  /// The texts of [order] are on the screen, each under the one before.
  void expectOrder(WidgetTester tester, List<String> order) {
    var above = 0.0;
    for (final text in order) {
      final found = find.text(text);
      expect(found, findsWidgets, reason: text);
      final y = tester.getTopLeft(found.last).dy;
      expect(y, greaterThan(above), reason: text);
      above = y;
    }
  }

  testWidgets('the foot of Settings: Save your data, More ways, Help, and no row that moved', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpSettings(tester, height: 2200);
    expectOrder(tester, ['Support BubbleLibre', 'Buy me a coffee', 'APPEARANCE']); // first, where people see it
    expectOrder(tester, [
      'SAVE YOUR DATA',
      'On this phone',
      'Not set. Tap to pick a folder.',
      'In the cloud',
      'Not set. Tap to pick a folder in Google Drive.',
      "The app keeps a copy there by itself. The files are for reading and copying; changes in them don't come back to the app.",
      'Restore',
      'MORE WAYS',
      'Share a backup file',
      'To restore on a new phone. Includes sheet photos.',
      'Export gradebook',
      'Exports show names and IDs. Staff only.',
      'HELP',
      'Help and about',
      "How to use, report a problem, what's new",
    ]);
    expect(row('Support BubbleLibre, opens a screen'), findsOneWidget);
    for (final (_, said, _, _) in rows) {
      expect(row(said), findsNothing, reason: said);
    }
    await tap(tester, find.text('Help and about'));
    expect(find.byType(HelpScreen), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
    handle.dispose();
  });

  testWidgets('Help and about: help first, then the app and its links', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpHelp(tester);
    expectOrder(tester, [
      'Help and about',
      'How to use',
      'Make, print, scan and check a quiz',
      'Report a problem',
      'Message the developer',
      'ABOUT',
      'BubbleLibre',
      'Version 1.2.0 (14)',
      "What's new",
      'What changed in each version',
      'About BubbleLibre',
      'What it does and who makes it',
      'What the app keeps, and where',
      'Website',
      'bubblelibre.vercel.app',
      'These open in your browser. The app itself never goes online.',
    ]);
    expect(find.text(warning), findsNWidgets(2));
    expect(find.text('Version 1.0'), findsNothing);
    for (final (_, said, _, _) in rows) {
      expect(row(said), findsOneWidget, reason: said);
    }
    handle.dispose();
  });

  for (final b in Brightness.values) {
    testWidgets('golden: Help and about, ${b.name}', (tester) async {
      await pumpScreen(tester, testDb(tester), const HelpScreen(), height: 1000, width: 390, overrides: faked, version: null, brightness: b);
      await expectGuidelines(tester);
      await expectLater(find.byType(HelpScreen), matchesGoldenFile('goldens/help_screen${b == Brightness.dark ? '_dark' : ''}.png'));
    });
  }

  testWidgets('Help and about at large text on a small phone does not overflow', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpScreen(tester, testDb(tester), const HelpScreen(), height: 3000, width: 320, overrides: faked, version: null);
    expect(tester.takeException(), isNull);
  });

  testWidgets("What's new opens the whole changelog in the app, newest first", (tester) async {
    final handle = tester.ensureSemantics();
    await pumpHelp(tester);
    launcher.opened.clear();
    await tap(tester, row("What's new, what changed in each version"));
    expect(launcher.opened, isEmpty);
    expect(find.text("What's new"), findsNWidgets(2)); // the row and the sheet's title
    expect(find.text('1.0.0-beta.1'), findsOneWidget);
    expect(find.text('The first build for testers.'), findsOneWidget);
    await tap(tester, find.text('Got it'));
    expect(find.text('1.0.0-beta.1'), findsNothing);
    handle.dispose();
  });

  testWidgets('each row opens exactly its URL, outside the app', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpHelp(tester);
    for (final (title, said, url, _) in rows) {
      launcher.opened.clear();
      await tap(tester, row(said));
      expect(launcher.opened, [(url, PreferredLaunchMode.externalApplication)], reason: title);
      expect(find.byType(SnackBar), findsNothing);
    }
    handle.dispose();
  });

  for (final (name, answer) in [('returns false', false as Object), ('throws', PlatformException(code: 'no') as Object)]) {
    testWidgets('a launch that $name shows the row\'s snack bar', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpHelp(tester);
      launcher.answer = answer;
      for (final (title, said, _, failed) in rows) {
        await tap(tester, row(said));
        expect(find.text(failed), findsOneWidget, reason: title);
        expect(tester.takeException(), isNull);
        ScaffoldMessenger.of(tester.element(find.byType(HelpScreen))).removeCurrentSnackBar();
        await tester.pump();
      }
      handle.dispose();
    });

    testWidgets('on the Support screen, a launch that $name keeps the screen open', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpScreen(tester, testDb(tester), const SupportScreen(), height: 1600, width: 390);
      launcher.answer = answer;
      await tap(tester, row(messageSaid));
      expect(find.text(noMessenger), findsOneWidget);
      expect(find.byType(SupportScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      handle.dispose();
    });
  }

  testWidgets('Report a problem sends the pubspec version while the real one loads, and nothing else', (tester) async {
    await pumpHelp(tester, overrides: [appVersionProvider.overrideWith((ref) => Future<String>.delayed(const Duration(days: 1), () => ''))]);
    await tap(tester, find.text('Report a problem'));
    final url = Uri.parse(launcher.opened.single.$1);
    final pubspec = RegExp(r'^version: (.+)$', multiLine: true).firstMatch(File('pubspec.yaml').readAsStringSync())![1]!;
    expect(url.queryParametersAll, {'v': [pubspec]});
    expect(find.text('Version ${pubspec.replaceFirst('+', ' (')})'), findsOneWidget);
    await tester.pump(const Duration(days: 2));
  });

  testWidgets('the version comes from the phone, else from pubspec', (tester) async {
    const channel = MethodChannel('bubblelibre/app');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async => call.method == 'version' ? '3.4.5 (67)' : null);
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await pumpHelp(tester, overrides: []);
    expect(find.text('Version 3.4.5 (67)'), findsOneWidget);
    await tap(tester, find.text('Report a problem'));
    expect(launcher.opened.single.$1, 'https://bubblelibre.vercel.app/contact?v=3.4.5%2B67');

    await tester.pumpWidget(const SizedBox());
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async => throw PlatformException(code: 'none'));
    await pumpHelp(tester, overrides: []);
    expect(find.text('Version $pubspecVersion'), findsOneWidget);
  });

  testWidgets('Support BubbleLibre pushes the Support screen with the owner\'s copy', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpSettings(tester);
    await tap(tester, row('Support BubbleLibre, opens a screen'));
    expect(find.byType(SupportScreen), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
    for (final text in [
      'Support BubbleLibre',
      intro,
      'Scan with GCash, Maya or any bank app. Every coffee counts.',
      "The only official QR is in the BubbleLibre app and on the website's Support page. We never send it by chat. Before you pay, check that the receiver's name starts with Max and the bank is MariBank.",
      'WHERE YOUR SUPPORT GOES',
      'Maintenance',
      'Fixing bugs',
      'New features',
      'Coffee',
      'Supporters',
      'To see our supporters, or to be named as one, message the developer. You\'re welcome whether you gave or not.',
      'Message the developer',
      warning,
      'The app stays free whether you give or not. Thank you for trusting it with your class.',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.textContaining('See our supporters'), findsNothing);
    expect(row(qrSaid), findsOneWidget);
    for (final item in ['Maintenance', 'Fixing bugs', 'New features', 'Coffee']) {
      final ruled = find.ancestor(of: find.text(item), matching: find.byType(RuledRow));
      expect(tester.widget<RuledRow>(ruled).subtitle, isNull, reason: item);
      expect(tester.widget<RuledRow>(ruled).onTap, isNull, reason: item);
    }
    // The warning is ink, not muted, after the shield.
    expect(tester.widget<Text>(find.text(warning)).style!.color, Theme.of(tester.element(find.text(warning))).extension<Palette>()!.ink);
    await tap(tester, row(messageSaid));
    expect(launcher.opened, [('https://m.me/tumaobmaxjr', PreferredLaunchMode.externalApplication)]);
    handle.dispose();
  });

  test('no URL the app can launch is a /support page', () {
    for (final url in [guideUrl, aboutUrl, privacyUrl, websiteUrl, messengerUrl, reportUrl('1.0.0+1')]) {
      expect('$url', isNot(contains('/support')));
    }
  });

  testWidgets('the QR sits on white in dark theme and stays big on a small phone at large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpScreen(tester, testDb(tester), const SupportScreen(), height: 2600, width: 320, brightness: Brightness.dark);
    final card = find.byType(Image);
    expect(tester.getSize(card).width, greaterThanOrEqualTo(225));
    expect(tester.getSize(card).width, 248);
    expect(tester.getSize(card).height, closeTo(248 * 781 / 558, 0.01));
    final panel = tester.widget<Container>(find.ancestor(of: card, matching: find.byType(Container)).first);
    expect((panel.decoration! as BoxDecoration).color, const Color(0xFFFFFFFF));
    expect(tester.takeException(), isNull);
  });

  testWidgets('on a 320-wide phone the pushed title wraps whole, never cut', (tester) async {
    await pumpScreen(tester, testDb(tester), const SettingsScreen(), height: 2000, width: 320, overrides: faked, version: null);
    await tap(tester, find.text('Support BubbleLibre'));
    final title = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.byType(SupportScreen), matching: find.text('Support BubbleLibre')).first);
    expect(title.didExceedMaxLines, isFalse);
    expect(title.size.height, greaterThan(40)); // two lines of 30/1.15
    expect(tester.takeException(), isNull);
  });

  testWidgets('on a 320-wide phone at 2x text, no word of the Support row in Settings is split', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpScreen(tester, testDb(tester), const SettingsScreen(), width: 320, overrides: faked, version: null);
    final title = tester.renderObject<RenderParagraph>(find.descendant(of: find.text('Support BubbleLibre'), matching: find.byType(RichText)));
    expect(title.size.width, greaterThanOrEqualTo(title.getMinIntrinsicWidth(double.infinity))); // the longest word fits
    expect(tester.takeException(), isNull);
  });

  testWidgets('the card is at most 320 wide', (tester) async {
    await pumpScreen(tester, testDb(tester), const SupportScreen(), height: 1600, width: 600);
    expect(tester.getSize(find.byType(Image)).width, 320);
  });

  for (final dark in [false, true]) {
    testWidgets('Support screen golden${dark ? ', dark' : ''}', (tester) async {
      // pushed from Settings, so the golden has the back arrow
      await pumpScreen(tester, testDb(tester), const SettingsScreen(), height: 1340, width: 390, overrides: faked, version: null, brightness: dark ? Brightness.dark : Brightness.light);
      await tap(tester, find.text('Support BubbleLibre'));
      await settleImages(tester);
      await expectGuidelines(tester);
      await expectLater(find.byType(SupportScreen), matchesGoldenFile('goldens/support_screen${dark ? '_dark' : ''}.png'));
    });
  }
}

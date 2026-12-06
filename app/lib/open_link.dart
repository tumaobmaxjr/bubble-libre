import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

const _host = 'bubblelibre.vercel.app';
final guideUrl = Uri.https(_host, '/guide');
final aboutUrl = Uri.https(_host, '/about');
final privacyUrl = Uri.https(_host, '/privacy');
final websiteUrl = Uri.https(_host, '/');
final messengerUrl = Uri.https('m.me', '/tumaobmaxjr');

/// The website's contact form. Only the version goes with it: nothing about the teacher, a class or the phone.
Uri reportUrl(String version) => Uri.https(_host, '/contact', {'v': version});

const noBrowser = 'No browser could open it. Visit bubblelibre.vercel.app on any device.';
const noMessenger = 'Nothing could open Messenger. Message Max at m.me/tumaobmaxjr from any device.';

/// Opens [url] in another app (the app itself never goes online), and says [failed] when nothing can.
Future<void> openLink(BuildContext context, Uri url, String failed) async {
  final messenger = ScaffoldMessenger.of(context);
  var opened = false;
  try {
    opened = await launchUrl(url, mode: LaunchMode.externalApplication);
  } catch (_) {} // said below, as for false
  if (!opened) messenger.showSnackBar(SnackBar(content: Text(failed)));
}

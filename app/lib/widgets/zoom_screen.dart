import 'package:flutter/material.dart';

import 'page.dart';

/// A sheet full screen: pinch to zoom in. A scanned sheet's photo and the preview of one to print open here.
class ZoomScreen extends StatelessWidget {
  const ZoomScreen({super.key, required this.title, required this.image});

  final String title;
  final Widget image;

  @override
  Widget build(BuildContext context) => TitledPage(title: title, body: InteractiveViewer(maxScale: 6, child: image));
}

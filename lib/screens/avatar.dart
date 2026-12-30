import 'package:material_ui/material_ui.dart';

import '../yard/ink.dart';

/// A picture, or the first letter of the name while there is none.
class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.url, required this.name, required this.size});

  final String? url;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: ink,
      child: Center(
        child: Text(
          name.isEmpty ? '?' : name.characters.first.toUpperCase(),
          textScaler: TextScaler.noScaling,
          style: TextStyle(fontSize: size * 0.45, fontWeight: FontWeight.w500, color: paper),
        ),
      ),
    );
    return ExcludeSemantics(
      child: ClipOval(
        child: SizedBox.square(
          dimension: size,
          child: url == null || url!.isEmpty
              ? fallback
              : Image.network(
                  url!,
                  fit: BoxFit.cover,
                  // Falls back to an <img> element if the CDN sends no CORS headers.
                  webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                  errorBuilder: (_, _, _) => fallback,
                ),
        ),
      ),
    );
  }
}

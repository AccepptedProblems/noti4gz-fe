/// The few things that differ between the web app and the mobile app.
library;

export 'alerts.dart';
export 'platform_io.dart' if (dart.library.js_interop) 'platform_web.dart';

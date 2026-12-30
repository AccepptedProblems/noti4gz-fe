import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'app_state.dart';
import 'platform/platform.dart' as platform;
import 'screens/home_screen.dart';
import 'screens/message_screen.dart';
import 'theme.dart';
import 'yard/ink.dart';

/// Set with --dart-define-from-file=env/dev.json. The web app defaults to the
/// address it was loaded from.
const _apiUrl = String.fromEnvironment('API_URL');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const [
      'Roboto',
    ], await rootBundle.loadString('assets/fonts/Roboto_LICENSE.txt'));
  });
  final state = AppState(Api(_apiUrl.isEmpty ? platform.defaultApiUrl : _apiUrl));
  AppLifecycleListener(onResume: state.resumed);
  state.start();
  runApp(NotiApp(state));
}

class NotiApp extends StatelessWidget {
  const NotiApp(this.state, {super.key});

  static const _name = 'w4gz-noti';

  final AppState state;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: _name,
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    locale: const Locale('vi'),
    supportedLocales: const [Locale('vi')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: ListenableBuilder(
      listenable: state,
      builder: (context, _) => Title(
        // Seen from other tabs too.
        title: switch (state.unread) {
          0 => _name,
          > 99 => '(99+) $_name',
          final unread => '($unread) $_name',
        },
        color: ink,
        child: switch (state.phase) {
          Phase.loading => const Scaffold(body: Center(child: CircularProgressIndicator())),
          Phase.signedOut => MessageScreen.signIn(state),
          Phase.unreachable => MessageScreen.unreachable(state),
          Phase.notMember => MessageScreen.notMember(state),
          Phase.ready => HomeScreen(state),
        },
      ),
    ),
  );
}

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import 'account_tab.dart';
import 'sources_tab.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen(this.state, {super.key, required this.onClose});

  final AppState state;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: onClose),
        titleSpacing: 0,
        title: const Text('Cài đặt'),
        bottom: const TabBar(
          tabs: [
            Tab(height: 42, text: 'Nơi nhận thông báo'),
            Tab(height: 42, text: 'Tài khoản'),
          ],
        ),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: TabBarView(
              children: [
                Padding(padding: const EdgeInsets.only(top: 12), child: SourcesTab(state)),
                AccountTab(state),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

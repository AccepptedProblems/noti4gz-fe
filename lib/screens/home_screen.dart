import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../models.dart';
import '../yard/yard.dart';
import 'notices.dart';
import 'photo_composer.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen(this.state, {super.key});

  final AppState state;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _settings = false;

  /// What a photo is being shared of.
  Activity? _sharing;

  void _openSettings() {
    setState(() => _settings = true);
    // Channels come and go on Discord, so look again whenever the list is opened.
    widget.state.loadSources();
  }

  void _closeSettings() => setState(() => _settings = false);

  void _stopSharing() => setState(() => _sharing = null);

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return PopScope(
      canPop: !_settings && _sharing == null,
      onPopInvokedWithResult: (popped, _) {
        if (popped) return;
        _settings ? _closeSettings() : _stopSharing();
      },
      child: Stack(
        children: [
          Visibility(
            visible: !_settings,
            maintainState: true,
            child: ExcludeFocus(
              excluding: _sharing != null,
              child: Scaffold(
                // The keyboard is only for what is in front of the room.
                resizeToAvoidBottomInset: false,
                body: Yard(
                  onActivity: (activity) => setState(() => _sharing = activity),
                  busy: _sharing != null,
                  batterySaver: state.batterySaver,
                  newest: state.notifications?.firstOrNull,
                  unread: state.unread,
                  notices: (close) =>
                      Notices(state, onChooseSources: _openSettings, onClose: close),
                  onCorner: _openSettings,
                  corner: IconButton(
                    // A new button each time: a tooltip still showing on the old one would
                    // stay, as nothing can fade while the room is hidden.
                    key: ValueKey(_settings),
                    onPressed: _openSettings,
                    tooltip: 'Cài đặt',
                    icon: const Icon(Icons.settings_outlined),
                  ),
                ),
              ),
            ),
          ),
          if (_sharing case final activity? when !_settings)
            PhotoComposer(state, activity, key: ValueKey(activity), onClose: _stopSharing),
          if (_settings)
            CallbackShortcuts(
              bindings: {const SingleActivator(LogicalKeyboardKey.escape): _closeSettings},
              child: Focus(autofocus: true, child: SettingsScreen(state, onClose: _closeSettings)),
            ),
        ],
      ),
    );
  }
}

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../models.dart';
import '../yard/life.dart' show Word;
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

  /// What was entered for each, kept while its window is closed.
  final _drafts = {for (final activity in Activity.values) activity: PhotoDraft()};

  /// The user will choose channels some other time.
  bool _choosesLater = false;

  void _openSettings() {
    setState(() => _settings = true);
    // Channels come and go on Discord, so look again whenever the list is opened.
    widget.state.loadSources();
  }

  void _closeSettings() => setState(() => _settings = false);

  void _stopSharing() => setState(() => _sharing = null);

  /// What the cat has to tell now, the most pressing first.
  Word? get _word {
    final state = widget.state;
    if (state.offline) {
      return const Word('Mất kết nối rồi… Tôi đang thử nối lại, có tin mới sẽ mang tới sau nhé.');
    }
    if (state.follows == false && !_choosesLater) {
      return Word(
        'Bạn chưa chọn kênh nào. Chọn đi để tôi mang tin về nhé!',
        yes: 'Chọn kênh',
        onYes: _openSettings,
        onLater: () => setState(() => _choosesLater = true),
      );
    }
    if (state.offersAlerts) {
      return Word(
        'Lúc bạn ở cửa sổ khác mà có tin mới, tôi gọi bạn nhé?',
        yes: 'Gọi tôi nhé',
        onYes: () => state.answerOffer(yes: true),
        onLater: () => state.answerOffer(yes: false),
      );
    }
    return null;
  }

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
                  word: _word,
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
            PhotoComposer(
              state,
              activity,
              _drafts[activity]!,
              key: ValueKey(activity),
              onClose: _stopSharing,
            ),
          if (_settings)
            CallbackShortcuts(
              bindings: {const SingleActivator(LogicalKeyboardKey.escape): _closeSettings},
              // A scope keeps the focus when a field in it loses that, so Esc still works.
              child: FocusScope(
                autofocus: true,
                child: SettingsScreen(state, onClose: _closeSettings),
              ),
            ),
        ],
      ),
    );
  }
}

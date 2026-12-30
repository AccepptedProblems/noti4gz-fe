import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../models.dart';
import '../photo.dart' show maxPhotos;
import '../yard/ink.dart';
import 'sheet.dart';

/// What was entered for a photo message. It outlives the window, so closing that
/// in any way loses nothing.
class PhotoDraft extends ChangeNotifier {
  final caption = TextEditingController();
  final photos = <Uint8List>[];
  bool _sending = false;

  /// Photos are being read, which takes a moment for some.
  bool _opening = false;
  bool get _busy => _sending || _opening;
  String? _problem;

  void _change(VoidCallback change) {
    change();
    notifyListeners();
  }

  Future<void> _pick(AppState state) async {
    var picked = const <Uint8List>[];
    String? problem;
    try {
      picked = await state.pickPhotos();
    } catch (e) {
      debugPrint('Could not pick a photo: $e');
      problem = 'Không mở được ảnh. Hãy thử ảnh khác.';
    }
    final room = maxPhotos - photos.length;
    if (picked.length > room) problem = 'Mỗi lần gửi được tối đa $maxPhotos ảnh.';
    _change(() {
      _opening = true;
      _problem = problem;
    });
    var unread = 0;
    for (final photo in picked.take(room)) {
      final readable = await state.readable(photo);
      readable == null ? unread++ : _change(() => photos.add(readable));
    }
    _change(() {
      _opening = false;
      if (unread > 0) _problem = 'Có $unread ảnh không mở được. Hãy thử lại hoặc chọn ảnh khác.';
    });
  }

  void _drop(int i) => _change(() {
    photos.removeAt(i);
    _problem = null;
  });

  /// Returns what went wrong, or null once it is sent.
  Future<String?> _send(AppState state, Activity activity) async {
    _change(() {
      _sending = true;
      _problem = null;
    });
    final problem = await state.share(activity, [...photos], caption.text.trim());
    _change(() {
      _sending = false;
      _problem = problem;
      if (problem != null) return;
      photos.clear();
      caption.clear();
    });
    return problem;
  }
}

/// A small window over the room for sending photos with a caption to the
/// channel of an [activity].
class PhotoComposer extends StatefulWidget {
  const PhotoComposer(this.state, this.activity, this.draft, {super.key, required this.onClose});

  final AppState state;
  final Activity activity;
  final PhotoDraft draft;
  final VoidCallback onClose;

  @override
  State<PhotoComposer> createState() => _PhotoComposerState();
}

class _PhotoComposerState extends State<PhotoComposer> {
  static const _maxCaption = 1000;

  /// Takes the focus from the room, so that Esc closes this window.
  final _focus = FocusNode(skipTraversal: true);

  PhotoDraft get _draft => widget.draft;
  List<Uint8List> get _photos => _draft.photos;

  @override
  void initState() {
    super.initState();
    _focus.requestFocus();
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Future<void> _send(String channel) async {
    final messenger = ScaffoldMessenger.of(context);
    void say(String text) => messenger.showSnackBar(SnackBar(content: Text(text)));
    final problem = await _draft._send(widget.state, widget.activity);
    // Closing the window does not stop what is being sent, so still say how it went.
    if (problem == null) say('Đã gửi vào #$channel');
    if (!mounted) {
      if (problem != null) say(problem);
    } else if (problem == null) {
      widget.onClose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final channel = widget.state.me?.posts[widget.activity];
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): widget.onClose},
      // The scope keeps the focus here when the caption loses it.
      child: FocusScope(
        child: Focus(
          focusNode: _focus,
          child: Stack(
            children: [
              ModalBarrier(
                color: paper.withValues(alpha: 0.7),
                onDismiss: widget.onClose,
                semanticsLabel: 'Đóng',
              ),
              Padding(
                padding: MediaQuery.viewInsetsOf(context),
                child: SafeArea(
                  minimum: const EdgeInsets.all(16),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 340),
                      child: InFront(
                        child: Sheet(
                          seed: 800 + widget.activity.index * 10,
                          width: 1.8,
                          child: Material(
                            color: paper,
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                              child: ListenableBuilder(
                                listenable: _draft,
                                builder: (context, _) => _content(channel),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _content(String? channel) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              widget.activity.label,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            onPressed: widget.onClose,
            tooltip: 'Đóng',
            icon: const Icon(Icons.close, size: 20),
          ),
        ],
      ),
      if (channel == null)
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Text('Chưa có kênh để gửi, hoặc bạn không có quyền gửi ảnh vào kênh đó.'),
        )
      else ...[
        Text('Gửi vào #$channel', style: const TextStyle(fontSize: 13)),
        const SizedBox(height: 12),
        _photoBox(),
        const SizedBox(height: 12),
        TextField(
          controller: _draft.caption,
          enabled: !_draft._sending,
          minLines: 1,
          maxLines: 4,
          maxLength: _maxCaption,
          // The count matters only near the end.
          buildCounter: (_, {required currentLength, required isFocused, required maxLength}) =>
              currentLength > _maxCaption - 100 ? Text('$currentLength/$maxLength') : null,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Viết chú thích…', isDense: true),
        ),
        if (_draft._problem case final problem?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(problem, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _photos.isEmpty || _draft._busy ? null : () => _send(channel),
          child: Text(
            _draft._sending
                ? 'Đang gửi…'
                : _photos.length > 1
                ? 'Gửi ${_photos.length} ảnh'
                : 'Gửi',
          ),
        ),
      ],
    ],
  );

  void _pick() => _draft._pick(widget.state);

  /// One large box to begin with, then the photos and a box for more.
  Widget _photoBox() {
    if (_photos.isEmpty) {
      return SizedBox(
        height: 180,
        child: _pickBox(
          'Chọn ảnh',
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.add_photo_alternate_outlined, size: 32),
              const SizedBox(height: 6),
              Text(_draft._opening ? 'Đang mở ảnh…' : 'Chọn ảnh'),
            ],
          ),
        ),
      );
    }
    return GridView.count(
      crossAxisCount: 3,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (final (i, photo) in _photos.indexed) _thumbnail(i, photo),
        if (_photos.length < maxPhotos)
          _pickBox(
            'Thêm ảnh',
            _draft._opening ? const Text('Đang mở…') : const Icon(Icons.add, size: 28),
          ),
      ],
    );
  }

  Widget _pickBox(String label, Widget child) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    onTap: _draft._busy ? null : _pick,
    // Set apart by a tint: a frame here would be one more within the window's.
    child: Material(
      color: ink.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _draft._busy ? null : _pick,
        child: Center(child: child),
      ),
    ),
  );

  Widget _thumbnail(int i, Uint8List photo) => Stack(
    fit: StackFit.expand,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Image.memory(
          photo,
          fit: BoxFit.cover,
          // Ten photos at full size would take a lot of memory.
          cacheWidth: 320,
          gaplessPlayback: true,
          semanticLabel: 'Ảnh ${i + 1}',
          errorBuilder: (_, _, _) => const Center(
            child: Icon(Icons.broken_image_outlined, semanticLabel: 'Không xem trước được'),
          ),
        ),
      ),
      if (!_draft._busy)
        Align(
          alignment: Alignment.topRight,
          child: IconButton.filled(
            onPressed: () => _draft._drop(i),
            tooltip: 'Bỏ ảnh ${i + 1}',
            constraints: const BoxConstraints.tightFor(width: 28, height: 28),
            padding: EdgeInsets.zero,
            style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
            icon: const Icon(Icons.close, size: 16),
          ),
        ),
    ],
  );
}

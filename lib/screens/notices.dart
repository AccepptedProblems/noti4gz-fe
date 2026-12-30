import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../models.dart';
import '../yard/ink.dart';
import '../yard/things.dart' show apple;
import 'avatar.dart';

/// What is in the window that the apple in the room opens. The window itself is
/// the only frame: notices are set apart by room and a thin line.
class Notices extends StatefulWidget {
  const Notices(this.state, {super.key, required this.onChooseSources, required this.onClose});

  final AppState state;
  final VoidCallback onChooseSources, onClose;

  @override
  State<Notices> createState() => _NoticesState();
}

class _NoticesState extends State<Notices> {
  final _scroll = ScrollController();

  /// The newest notice in the list. What comes later waits for a touch, so that
  /// nothing moves under the reader's eyes or finger.
  int? _newest;

  AppState get state => widget.state;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _showNew() {
    setState(() => _newest = null);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _remove(Noti noti) {
    final state = this.state;
    state.remove(noti);
    final messenger = ScaffoldMessenger.of(context)..removeCurrentSnackBar();
    final said = messenger.showSnackBar(
      SnackBar(
        content: const Text('Đã xóa thông báo'),
        duration: const Duration(seconds: 5),
        persist: false,
        action: SnackBarAction(label: 'Hoàn tác', onPressed: () => state.putBack(noti)),
      ),
    );
    said.closed.then((_) => state.delete(noti));
  }

  @override
  Widget build(BuildContext context) {
    final all = state.notifications;
    var shown = [...?all?.where((n) => n.id <= (_newest ?? n.id))];
    if (shown.isEmpty) {
      shown = [...?all];
      _newest = null;
    }
    _newest ??= shown.firstOrNull?.id;
    final waiting = [...?all?.where((n) => n.id > _newest!)];
    return Column(
      children: [
        _Header(
          state,
          onReadAll: shown.isNotEmpty && state.unread > waiting.where((n) => !n.read).length
              ? () => state.markReadUpTo(shown.first)
              : null,
          onClose: widget.onClose,
        ),
        Expanded(
          child: ClipRect(
            child: Stack(
              children: [
                Positioned.fill(child: _list(all == null ? null : shown)),
                if (waiting.isNotEmpty)
                  Align(
                    alignment: Alignment.topCenter,
                    child: Semantics(
                      liveRegion: true,
                      child: FilledButton.icon(
                        onPressed: _showNew,
                        icon: const Icon(Icons.arrow_upward, size: 16),
                        label: Text('${waiting.length} tin mới'),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _list(List<Noti>? items) {
    if (items == null) return const Center(child: CircularProgressIndicator());
    if (items.isEmpty) return _Empty(state, onChooseSources: widget.onChooseSources);

    return NotificationListener<ScrollNotification>(
      onNotification: (scroll) {
        if (scroll.metrics.extentAfter < 600) state.loadMore();
        return false;
      },
      child: RefreshIndicator(
        onRefresh: () async {
          await state.refresh();
          if (mounted) _showNew();
        },
        child: ListView.builder(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(12, 0, 0, 8),
          physics: const AlwaysScrollableScrollPhysics(),
          itemCount: items.length,
          itemBuilder: (context, i) {
            final noti = items[i];
            bool dayStarts(int i) =>
                i == 0 || !_sameDay(items[i - 1].createdAt, items[i].createdAt);
            final ruled = i + 1 < items.length && !dayStarts(i + 1);
            return Column(
              key: ValueKey(noti.id),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (dayStarts(i)) _DayHeader(noti.createdAt, first: i == 0),
                _Notice(noti, onOpen: () => state.open(noti), onRemove: () => _remove(noti)),
                if (ruled) _Rule(seed: noti.id * 13),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.state, {required this.onReadAll, required this.onClose});

  final AppState state;
  final VoidCallback? onReadAll;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final unread = state.unread;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Padding(
        padding: const EdgeInsets.only(left: 12, right: 4),
        child: Row(
          children: [
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(child: _name(unread)),
                  if (!state.connected)
                    Flexible(
                      child: Semantics(
                        liveRegion: true,
                        child: const Text(
                          'Đang kết nối lại…',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    )
                  else if (onReadAll != null)
                    Flexible(
                      child: TextButton(
                        onPressed: onReadAll,
                        child: const Text('Đọc hết', maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              onPressed: onClose,
              tooltip: 'Đóng thông báo',
              icon: const Icon(Icons.close, size: 20),
            ),
          ],
        ),
      ),
    );
  }

  Widget _name(int unread) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Flexible(
        child: Semantics(
          header: true,
          child: Text(
            state.me?.guildName ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
      ),
      if (unread > 0) ...[
        const SizedBox(width: 8),
        Semantics(
          label: '$unread chưa đọc',
          excludeSemantics: true,
          child: Badge(
            backgroundColor: ink,
            textColor: paper,
            label: Text(unread > 99 ? '99+' : '$unread'),
          ),
        ),
      ],
    ],
  );
}

bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

String dayLabel(DateTime day, DateTime now) {
  if (_sameDay(day, now)) return 'Hôm nay';
  if (_sameDay(day, DateTime(now.year, now.month, now.day - 1))) return 'Hôm qua';
  final date = '${day.day} tháng ${day.month}';
  return day.year == now.year ? date : '$date, ${day.year}';
}

class _DayHeader extends StatelessWidget {
  const _DayHeader(this.day, {required this.first});

  final DateTime day;
  final bool first;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Padding(
      padding: EdgeInsets.only(top: first ? 4 : 18),
      child: Text(
        dayLabel(day, DateTime.now()),
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
      ),
    ),
  );
}

class _Notice extends StatelessWidget {
  const _Notice(this.noti, {required this.onOpen, required this.onRemove});

  final Noti noti;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    const small = TextStyle(fontSize: 12);
    final time = TimeOfDay.fromDateTime(noti.createdAt);
    final clock =
        '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

    return Dismissible(
      key: ValueKey(noti.id),
      onDismissed: (_) => onRemove(),
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Avatar(url: noti.authorAvatar, name: noti.authorName, size: 32),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            noti.authorName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: noti.read ? FontWeight.w500 : FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(clock, style: small),
                        if (!noti.read) ...[
                          const SizedBox(width: 8),
                          Semantics(
                            label: 'Chưa đọc',
                            child: const Icon(Icons.circle, size: 9, color: apple),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      noti.content.isEmpty ? 'Tin nhắn không có nội dung chữ' : noti.content,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.35,
                        fontStyle: noti.content.isEmpty ? FontStyle.italic : null,
                      ),
                    ),
                    if (noti.images.isNotEmpty) _Pictures(noti.images),
                    const SizedBox(height: 4),
                    Text.rich(
                      TextSpan(
                        children: [
                          if (noti.mentioned)
                            const TextSpan(
                              text: 'Nhắc bạn',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          TextSpan(text: noti.mentioned ? ' trong ${noti.place}' : noti.place),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: small,
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onRemove,
                tooltip: 'Xóa thông báo',
                icon: const Icon(Icons.close, size: 18),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A thin line by hand below a notice, as wide as its words.
class _Rule extends StatelessWidget {
  const _Rule({required this.seed});

  final int seed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 44, right: 12),
    child: CustomPaint(size: const Size.fromHeight(4), painter: _RulePainter(seed)),
  );
}

class _RulePainter extends CustomPainter {
  const _RulePainter(this.seed);

  final int seed;

  @override
  void paint(Canvas canvas, Size size) => Pen(canvas, width: 1).line(
    [Offset(1, size.height / 2), Offset(size.width - 1, size.height / 2)],
    seed: seed % 9973,
    weight: 0.7,
  );

  @override
  bool shouldRepaint(_RulePainter old) => old.seed != seed;
}

/// The pictures of a message, side by side. The first few stand for the rest.
class _Pictures extends StatelessWidget {
  const _Pictures(this.images);

  final List<String> images;

  static const _shown = 3;

  @override
  Widget build(BuildContext context) {
    final more = images.length - _shown;
    return Semantics(
      label: '${images.length} ảnh',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 4),
        child: SizedBox(
          height: images.length == 1 ? 150 : 88,
          child: Row(
            spacing: 4,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, url) in images.take(_shown).indexed)
                Expanded(child: _picture(url, i == _shown - 1 ? more : 0)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _picture(String url, int more) => ClipRRect(
    borderRadius: BorderRadius.circular(4),
    child: ColoredBox(
      color: ink.withValues(alpha: 0.08),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.network(
            url,
            fit: BoxFit.cover,
            // Falls back to an <img> element if the CDN sends no CORS headers.
            webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
            errorBuilder: (_, _, _) =>
                const Center(child: Icon(Icons.image_not_supported_outlined, size: 20)),
          ),
          if (more > 0)
            ColoredBox(
              color: ink.withValues(alpha: 0.6),
              child: Center(
                child: Text(
                  '+$more',
                  style: const TextStyle(fontWeight: FontWeight.w700, color: paper),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty(this.state, {required this.onChooseSources});

  final AppState state;
  final VoidCallback onChooseSources;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final following = state.follows ?? false;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
        child: Column(
          children: [
            Text(
              following ? 'Chưa có thông báo' : 'Bạn chưa theo dõi kênh nào',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              following
                  ? 'Tin nhắn mới từ những nơi bạn theo dõi sẽ hiện ở đây.'
                  : 'Chọn kênh, forum hoặc thread để bắt đầu nhận thông báo.',
              textAlign: TextAlign.center,
            ),
            if (!following) ...[
              const SizedBox(height: 16),
              FilledButton(onPressed: onChooseSources, child: const Text('Chọn kênh')),
            ],
          ],
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../models.dart';
import '../source_tree.dart';

const _labels = {Mode.all: 'Tất cả', Mode.mentions: 'Nhắc tên', Mode.mute: 'Tắt'};

class SourcesTab extends StatefulWidget {
  const SourcesTab(this.state, {super.key});

  final AppState state;

  @override
  State<SourcesTab> createState() => _SourcesTabState();
}

class _SourcesTabState extends State<SourcesTab> {
  String _query = '';

  Future<void> _edit(Source source) async {
    final messenger = ScaffoldMessenger.of(context);
    final choice = await showModalBottomSheet<_Choice>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 600),
      builder: (_) => _ModeSheet(source, widget.state.sources ?? const []),
    );
    if (choice == null || choice.mode == source.mode) return;
    if (!await widget.state.setMode(source, choice.mode)) {
      messenger.showSnackBar(
        SnackBar(content: Text('Chưa lưu được cài đặt cho ${source.name}. Hãy thử lại.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final sources = state.sources;
    if (sources == null) {
      return Center(
        child: state.sourcesFailed
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Không tải được danh sách kênh.'),
                  const SizedBox(height: 8),
                  FilledButton.tonal(onPressed: state.loadSources, child: const Text('Thử lại')),
                ],
              )
            : const CircularProgressIndicator(),
      );
    }

    final rows = buildRows(sources, _query);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: 'Tìm kênh, forum hoặc thread',
              prefixIcon: const Icon(Icons.search, size: 20),
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ),
        Expanded(
          child: rows.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    _query.isEmpty ? 'Server chưa có kênh nào bạn xem được.' : 'Không tìm thấy.',
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 16),
                  itemCount: rows.length,
                  itemBuilder: (_, i) => _SourceTile(rows[i], onTap: () => _edit(rows[i].source)),
                ),
        ),
      ],
    );
  }
}

class _SourceTile extends StatelessWidget {
  const _SourceTile(this.row, {required this.onTap});

  final SourceRow row;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final source = row.source;
    final isCategory = source.type == SourceType.category;
    final on = source.effective != Mode.mute;
    final own = source.mode != null;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16 + (row.depth > 1 ? 24 : 0), isCategory ? 14 : 0, 16, 0),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: isCategory ? 36 : 44),
          child: Row(
            children: [
              if (!isCategory) ...[
                Icon(
                  switch (source.type) {
                    SourceType.forum => Icons.forum_outlined,
                    SourceType.thread => Icons.subdirectory_arrow_right,
                    _ => Icons.tag,
                  },
                  size: 18,
                  color: on ? scheme.primary : scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Text(
                  source.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: isCategory ? 13 : 15,
                    fontWeight: isCategory ? FontWeight.w700 : FontWeight.w400,
                    color: isCategory ? scheme.onSurfaceVariant : scheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // Settings made here are bold; inherited ones are quiet.
              Text(
                _labels[source.effective]!,
                semanticsLabel: '${_labels[source.effective]}${own ? '' : ', theo mục chứa nó'}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: own ? FontWeight.w700 : FontWeight.w400,
                  color: own && on ? scheme.primary : scheme.onSurfaceVariant,
                ),
              ),
              Icon(Icons.chevron_right, size: 18, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

/// Wraps the picked mode, since null is itself a choice.
class _Choice {
  const _Choice(this.mode);

  final Mode? mode;
}

class _ModeSheet extends StatelessWidget {
  const _ModeSheet(this.source, this.sources);

  final Source source;
  final List<Source> sources;

  @override
  Widget build(BuildContext context) {
    final parent = sources.where((s) => s.id == source.parentId).firstOrNull;
    final scope = switch (source.type) {
      SourceType.category => 'Áp dụng cho mọi kênh và forum trong danh mục này.',
      SourceType.channel => 'Áp dụng cho kênh này và các thread trong đó.',
      SourceType.forum => 'Áp dụng cho mọi bài đăng trong forum này.',
      SourceType.thread => 'Chỉ áp dụng cho thread này.',
    };

    Widget option(Mode? mode, String title, [String? subtitle]) => ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      visualDensity: VisualDensity.compact,
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle),
      selected: mode == source.mode,
      trailing: mode == source.mode ? const Icon(Icons.check, size: 20) : null,
      onTap: () => Navigator.pop(context, _Choice(mode)),
    );

    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    source.name,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    scope,
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            option(Mode.all, 'Tất cả tin nhắn'),
            option(Mode.mentions, 'Chỉ khi nhắc tên', 'Nhắc bạn, vai trò của bạn, @everyone'),
            option(Mode.mute, 'Tắt'),
            if (parent != null)
              option(null, 'Theo ${parent.name}', 'Hiện là: ${_labels[parent.effective]}')
            else
              option(null, 'Chưa thiết lập', 'Không nhận thông báo'),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

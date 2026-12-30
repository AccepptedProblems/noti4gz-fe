import 'package:material_ui/material_ui.dart';

import '../app_state.dart';

/// A full-screen message with one main action: signing in, or what went wrong.
class MessageScreen extends StatelessWidget {
  const MessageScreen({
    super.key,
    required this.title,
    required this.body,
    required this.action,
    required this.onAction,
    this.error,
    this.onSignOut,
  });

  factory MessageScreen.signIn(AppState state) => MessageScreen(
    title: 'w4gz-noti',
    body: 'Chọn kênh và thread bạn quan tâm, và chỉ nhận thông báo từ những nơi đó.',
    action: 'Đăng nhập bằng Discord',
    onAction: state.signingIn ? null : state.signIn,
    error: state.loginError,
  );

  factory MessageScreen.unreachable(AppState state) => MessageScreen(
    title: 'Không kết nối được',
    body: 'Máy chủ thông báo chưa phản hồi. Kiểm tra mạng rồi thử lại.',
    action: 'Thử lại',
    onAction: state.start,
  );

  factory MessageScreen.notMember(AppState state) => MessageScreen(
    title: 'Bạn chưa ở trong server',
    body:
        'Tài khoản Discord này không phải thành viên của ${state.me?.guildName ?? 'server'}, '
        'nên không có thông báo nào. Hãy tham gia server rồi kiểm tra lại.',
    action: 'Kiểm tra lại',
    onAction: state.start,
    onSignOut: state.signOut,
  );

  final String title;
  final String body;
  final String action;
  final VoidCallback? onAction;
  final String? error;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    body,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 16),
                    Semantics(
                      liveRegion: true,
                      child: Text(error!, style: TextStyle(color: theme.colorScheme.error)),
                    ),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: onAction,
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    child: Text(action),
                  ),
                  if (onSignOut != null) ...[
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: onSignOut,
                      style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                      child: const Text('Đăng xuất'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

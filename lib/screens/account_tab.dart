import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../platform/platform.dart' as platform;
import 'avatar.dart';

class AccountTab extends StatelessWidget {
  const AccountTab(this.state, {super.key});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final member = state.me?.member;
    if (member == null) return const SizedBox.shrink();
    final alerts = state.alertSupport();

    return ListView(
      children: [
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          leading: Avatar(url: member.avatarUrl, name: member.name, size: 44),
          title: Text(member.name, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('Thành viên của ${state.me!.guildName}'),
        ),
        const Divider(),
        if (alerts == platform.AlertSupport.denied)
          // Only the switch is off: a disabled tile would fade how to fix it.
          const ListTile(
            title: Text('Thông báo của trình duyệt'),
            subtitle: Text('Trình duyệt đang chặn. Hãy cho phép trong cài đặt của trang.'),
            trailing: Switch(value: false, onChanged: null),
          )
        else if (alerts != platform.AlertSupport.unsupported)
          SwitchListTile(
            title: const Text('Thông báo của trình duyệt'),
            subtitle: Text(
              state.alertsOn && !state.pushOn
                  ? 'Hiện khi bạn đang ở cửa sổ khác. Cần giữ app mở.'
                  : 'Hiện cả khi đã đóng app. Cần giữ trình duyệt chạy.',
            ),
            value: state.alertsOn,
            onChanged: state.setAlerts,
          ),
        SwitchListTile(
          title: const Text('Tiết kiệm pin'),
          subtitle: const Text('Mèo chuyển động kém mượt hơn một chút, máy đỡ nóng.'),
          value: state.batterySaver,
          onChanged: state.setBatterySaver,
        ),
        if (platform.canOpenMiniWindow)
          const ListTile(
            title: Text('Mở trong cửa sổ nhỏ'),
            trailing: Icon(Icons.open_in_new, size: 20),
            onTap: platform.openMiniWindow,
          ),
        ListTile(title: const Text('Đăng xuất'), onTap: state.signOut),
      ],
    );
  }
}

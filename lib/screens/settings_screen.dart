import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config.dart';
import '../data/providers.dart';
import '../data/reminders.dart';
import '../data/text_size.dart';
import '../models/models.dart';
import 'my_info_screen.dart';
import 'state_preview_screen.dart';
import '../widgets/state_views.dart';

/// 설정: 내 정보 · 글자 크게 보기 · 복용 알림 · 데이터 출처 · 이용 안내 · 실행 모드 · 로그아웃
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('로그아웃할까요?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('로그아웃')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final auth = ref.read(authTokenProvider.notifier);
    await Reminders.instance.cancelAll(); // 로그아웃하면 이 폰의 복용 알림도 지움 (설정 값은 남김)
    if (!context.mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst); // 설정 화면 닫기
    auth.state = null; // → AuthGate 가 로그인 화면으로 전환
  }

  Future<void> _toggleReminders(BuildContext context, WidgetRef ref, bool on) async {
    final n = ref.read(remindersProvider.notifier);
    if (!on) {
      await n.turnOff();
      return;
    }
    try {
      final items = await ref.read(schedulesProvider.future);
      final ok = await n.turnOn(items);
      if (!context.mounted) return;
      if (!ok) {
        showSnack(context, '알림 권한이 꺼져 있어요. 폰 설정 → 애플리케이션 → 필플로우 → 알림에서 허용해 주세요.');
      } else if (items.isEmpty) {
        showSnack(context, '알림을 켰어요. 시간표에 시간을 추가하면 그때부터 알려 드려요.');
      } else {
        showSnack(context, '알림을 켰어요. 하루 ${reminderSlots(items).length}번 알려 드려요.');
      }
    } catch (e) {
      if (context.mounted) showSnack(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider).valueOrNull;
    final t = Theme.of(context).textTheme;

    Widget header(String s) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
          child: Text(s, style: t.titleSmall?.copyWith(color: Theme.of(context).colorScheme.primary)),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('설정')),
      body: ListView(children: [
        header('내 정보'),
        ListTile(
          leading: const Icon(Icons.badge_outlined),
          title: const Text('내 정보'),
          // 한눈에: 본인 · 1958.03.15 · 여성 · 임신 아님
          subtitle: Text(_summary(profile)),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyInfoScreen())),
        ),
        header('보기'),
        SwitchListTile(
          secondary: const Icon(Icons.text_increase),
          title: const Text('글자 크게 보기'),
          subtitle: const Text('앱의 모든 글자를 크게 보여 줘요.'),
          value: ref.watch(largeTextProvider),
          onChanged: (v) => ref.read(largeTextProvider.notifier).set(v),
        ),
        header('알림'),
        SwitchListTile(
          secondary: const Icon(Icons.notifications_active_outlined),
          title: const Text('복용 알림'),
          subtitle: const Text('시간표에 정한 시간마다 폰으로 알려 줘요. 같은 시간 약은 한 번에 알려요.'),
          value: ref.watch(remindersProvider),
          onChanged: (v) => _toggleReminders(context, ref, v),
        ),
        header('데이터 출처'),
        const ListTile(
          leading: Icon(Icons.menu_book_outlined),
          title: Text('의약품 정보'),
          subtitle: Text('식품의약품안전처 의약품개요정보(e약은요)'),
        ),
        const ListTile(
          leading: Icon(Icons.fact_check_outlined),
          title: Text('병용금기 · 연령금기'),
          subtitle: Text('식품의약품안전처 DUR 품목리스트 (게시 2609)'),
        ),
        header('이용 안내'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Text(
            '필플로우는 공공데이터를 안내하는 앱이며 진단이나 처방을 대신하지 않아요. '
            '공공데이터에 없는 약은 "판정 불가"로 표시되고, 이는 안전하다는 뜻이 아니에요. '
            '약을 바꾸거나 멈추기 전에 반드시 의사나 약사와 상담해 주세요.',
            style: t.bodyMedium,
          ),
        ),
        header('개발 정보'),
        ListTile(
          leading: const Icon(Icons.developer_mode_outlined),
          title: Text(AppConfig.useMock ? '목업 데이터 모드' : '서버 연결 모드'),
          subtitle: Text(AppConfig.useMock ? '서버 없이 assets/mock 데이터로 동작' : AppConfig.apiBase),
        ),
        ListTile(
          leading: const Icon(Icons.preview_outlined),
          title: const Text('화면 상태 미리보기'),
          subtitle: const Text('로딩·빈 결과·오류·DUR 3단계·긴 약품명 (UI 검수용)'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StatePreviewScreen())),
        ),
        const Divider(height: 32),
        ListTile(
          leading: const Icon(Icons.logout),
          title: const Text('로그아웃'),
          onTap: () => _logout(context, ref),
        ),
        const SizedBox(height: 24),
      ]),
    );
  }
}

/// 설정 목록에 보여 줄 내 정보 요약. 입력한 것만 이어 붙임
String _summary(Profile? p) {
  if (p == null) return '불러오는 중이에요';
  final parts = <String>[
    if (p.subject != Subject.unknown) p.subject == Subject.self ? '본인' : '다른 사람의 약',
    if (p.display != null) p.display!,
    if (p.sex != Sex.unknown) p.sex.label,
    if (p.asksPregnancy && p.pregnancy != Pregnancy.unknown) p.pregnancy.label,
  ];
  return parts.isEmpty ? '아직 입력한 정보가 없어요' : parts.join(' · ');
}

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../models/models.dart';

/// 복용 알림 (12/3)
/// 시간표에 정한 시각마다 폰 안에서 매일 반복 알림을 건다. 서버는 바꾸지 않음.
/// - 같은 시각 약은 알림 하나로 묶음 ('오늘' 화면 카드와 같은 규칙)
/// - 시간표가 바뀌면 전부 지우고 다시 건다 (오늘 화면이 시간표를 새로 받을 때마다)
/// - 정확한 시각 알람 권한(SCHEDULE_EXACT_ALARM)은 쓰지 않음 → 폰 절전 상태에 따라 몇 분 늦을 수 있음
/// - 알림 문구는 '먹을 시간'만 알리고, 먹어도 되는지 판단은 하지 않음

class ReminderSlot {
  final String time; // HH:mm
  final List<String> names;
  const ReminderSlot(this.time, this.names);
}

/// '타이레놀정500밀리그람(아세트아미노펜)' → '타이레놀정500밀리그람' (알림 한 줄에 맞게)
String reminderName(String itemName) {
  final i = itemName.indexOf('(');
  return (i > 0 ? itemName.substring(0, i) : itemName).trim();
}

/// 시간표 → 시각별 묶음 (시각 순, 같은 약 이름은 한 번만)
List<ReminderSlot> reminderSlots(List<ScheduleItem> items) {
  final byTime = <String, List<String>>{};
  for (final s in items) {
    final names = byTime.putIfAbsent(s.time, () => []);
    final n = reminderName(s.itemName);
    if (!names.contains(n)) names.add(n);
  }
  final times = byTime.keys.toList()..sort();
  return [for (final t in times) ReminderSlot(t, byTime[t]!)];
}

/// 알림 본문: 약이 많으면 3개까지 쓰고 "외 N개"
String reminderBody(List<String> names) =>
    names.length <= 3 ? names.join(', ') : '${names.take(3).join(', ')} 외 ${names.length - 3}개';

/// 시각마다 고정 id (08:30 → 830). 같은 시각은 덮어쓰기
int reminderId(String hhmm) {
  final p = hhmm.split(':');
  return int.parse(p[0]) * 100 + int.parse(p[1]);
}

/// [now] 이후 처음 오는 HH:mm (지났으면 내일)
DateTime nextReminderTime(DateTime now, String hhmm) {
  final p = hhmm.split(':');
  var at = DateTime(now.year, now.month, now.day, int.parse(p[0]), int.parse(p[1]));
  if (!at.isAfter(now)) at = at.add(const Duration(days: 1));
  return at;
}

/// 폰 알림 기능 감싸기 (플러그인은 앱 전체에서 하나)
class Reminders {
  Reminders._();
  static final instance = Reminders._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'intake_reminder',
      '복용 알림',
      channelDescription: '시간표에 정한 시간에 약 먹을 시간을 알려 줘요.',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  Future<void> _init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Seoul')); // 국내 사용자 기준
    await _plugin.initialize(
      const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher_foreground')),
    );
    _ready = true;
  }

  /// 안드로이드 13 이상은 알림 권한을 물어봄. 거절하면 false
  Future<bool> requestPermission() async {
    await _init();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    return await android?.requestNotificationsPermission() ?? true;
  }

  Future<void> scheduleAll(List<ReminderSlot> slots) async {
    await _init();
    await _plugin.cancelAll();
    final now = DateTime.now();
    for (final s in slots) {
      final at = nextReminderTime(now, s.time);
      await _plugin.zonedSchedule(
        reminderId(s.time),
        '약 먹을 시간이에요 · ${s.time}',
        reminderBody(s.names),
        tz.TZDateTime(tz.local, at.year, at.month, at.day, at.hour, at.minute),
        _details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time, // 매일 같은 시각
      );
    }
  }

  Future<void> cancelAll() async {
    await _init();
    await _plugin.cancelAll();
  }
}

const _prefKey = 'intake_reminders_on';

/// 설정 → 복용 알림 켜기/끄기 (이 폰에 저장, 기본은 꺼짐: 켤 때 권한을 물어봄)
class RemindersNotifier extends StateNotifier<bool> {
  RemindersNotifier() : super(false) {
    _loading = _load();
  }

  late final Future<void> _loading;

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (mounted) state = p.getBool(_prefKey) ?? false;
    } catch (_) {}
  }

  Future<void> _save(bool on) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_prefKey, on);
    } catch (_) {}
  }

  /// 켜기: 권한을 받으면 지금 시간표로 알림을 건다. 권한을 못 받으면 false
  Future<bool> turnOn(List<ScheduleItem> items) async {
    if (!await Reminders.instance.requestPermission()) return false;
    state = true;
    await _save(true);
    await Reminders.instance.scheduleAll(reminderSlots(items));
    return true;
  }

  Future<void> turnOff() async {
    state = false;
    await _save(false);
    await Reminders.instance.cancelAll();
  }

  /// 시간표가 바뀌었을 때 (켜져 있을 때만)
  Future<void> sync(List<ScheduleItem> items) async {
    await _loading; // 앱을 막 켰을 때 저장된 설정을 읽기 전에 오는 경우
    if (!mounted || !state) return;
    try {
      await Reminders.instance.scheduleAll(reminderSlots(items));
    } catch (_) {
      // 알림을 못 걸어도 앱 사용은 그대로
    }
  }
}

final remindersProvider = StateNotifierProvider<RemindersNotifier, bool>((ref) => RemindersNotifier());

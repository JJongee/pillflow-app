import 'package:flutter_test/flutter_test.dart';
import 'package:pillflow/data/reminders.dart';
import 'package:pillflow/models/models.dart';

ScheduleItem _s(int id, String name, String time) => ScheduleItem(
      id: id,
      userDrugId: id,
      itemName: name,
      time: time,
      mealRelation: MealRelation.values.first,
    );

void main() {
  test('복용 알림: 같은 시각 약은 알림 하나로, 시각 순으로', () {
    final slots = reminderSlots([
      _s(1, '베아제정', '19:00'),
      _s(2, '타이레놀정500밀리그람(아세트아미노펜)', '08:00'),
      _s(3, '베아제정', '08:00'),
      _s(4, '타이레놀정500밀리그람(아세트아미노펜)', '08:00'), // 같은 약이 두 번 → 이름은 한 번
    ]);
    expect(slots.map((s) => s.time), ['08:00', '19:00']);
    expect(slots.first.names, ['타이레놀정500밀리그람', '베아제정']);
  });

  test('복용 알림: 본문은 약 3개까지, 나머지는 "외 N개"', () {
    expect(reminderBody(['가정', '나정']), '가정, 나정');
    expect(reminderBody(['가정', '나정', '다정', '라정', '마정']), '가정, 나정, 다정 외 2개');
  });

  test('복용 알림: 시각마다 고정 id, 지난 시각은 내일로', () {
    expect(reminderId('08:30'), 830);
    expect(reminderId('19:05'), 1905);
    final now = DateTime(2026, 12, 3, 20, 0);
    expect(nextReminderTime(now, '21:00'), DateTime(2026, 12, 3, 21, 0));
    expect(nextReminderTime(now, '08:00'), DateTime(2026, 12, 4, 8, 0));
    expect(nextReminderTime(now, '20:00'), DateTime(2026, 12, 4, 20, 0)); // 지금 이 순간은 내일로
  });
}

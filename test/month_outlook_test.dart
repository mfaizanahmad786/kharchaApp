import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha/data/models/month_outlook.dart';
import 'package:kharcha/features/transaction/add_transaction_sheet.dart';

void main() {
  /// A 31-day month seen from the 19th, so 13 days are left. In rupees.
  MonthOutlook on19th({
    int? budget,
    int before = 0,
    int today = 0,
    int later = 0,
  }) {
    final days = List.filled(31, 0);
    days[0] = before * 100;
    days[18] = today * 100;
    days[24] = later * 100;
    return MonthOutlook(
      today: DateTime(2026, 1, 19),
      spentByDay: days,
      budget: budget == null ? null : budget * 100,
    );
  }

  test('today gets an even share of what is left, less today’s spending', () {
    final o = on19th(budget: 100000, before: 61000, today: 1000);
    expect(o.daysLeft, 13);
    expect(o.left, 3800000);
    // (38,000 + 1,000) / 13 = 3,000 a day, 1,000 of it gone.
    expect(o.safeToday, 200000);
  });

  test('money dated ahead is set aside already', () {
    final o = on19th(budget: 100000, before: 61000, later: 13000);
    expect(o.safeToday, 200000);
  });

  test('unpaid bills are kept out, and paying one changes nothing', () {
    MonthOutlook at({required int due, required int paid}) => MonthOutlook(
      today: DateTime(2026, 1, 19),
      spentByDay: List.filled(31, 0)
        ..[0] = 4800000
        ..[18] = 100000 + paid,
      budget: 10000000,
      billsDue: due,
      billsPaidToday: paid,
    );
    // (1,00,000 - 48,000 - 13,000) / 13 = 3,000 a day, 1,000 of it gone.
    expect(at(due: 1300000, paid: 0).safeToday, 200000);
    expect(at(due: 0, paid: 1300000).safeToday, 200000);
  });

  test('goes negative once today has run past its share', () {
    final o = on19th(budget: 100000, before: 61000, today: 5000);
    expect(o.left, greaterThan(0));
    expect(o.safeToday, lessThan(0));
  });

  test('on the last day everything left is for today', () {
    final o = MonthOutlook(
      today: DateTime(2026, 2, 28),
      spentByDay: List.filled(28, 0),
      budget: 50000,
    );
    expect(o.daysLeft, 1);
    expect(o.safeToday, 50000);
  });

  test('judges a price against today, then against the month', () {
    final o = on19th(budget: 100000, before: 61000);
    expect(o.safeToday, 300000);
    expect(o.verdictFor(300000), Verdict.easy);
    expect(o.verdictFor(300001), Verdict.tight);
    expect(o.verdictFor(3900000), Verdict.tight);
    expect(o.verdictFor(3900001), Verdict.no);
    expect(o.perDayAfter(1300000), 200000);
    expect(o.perDayAfter(9900000), 0);
  });

  test('has no opinion without a budget', () {
    final o = on19th(before: 1000);
    expect(o.safeToday, isNull);
    expect(o.verdictFor(100), isNull);
  });

  test('tags are pulled out of the note', () {
    final r = parseNote('Dinner  #family at Kolachi #work #family');
    expect(r.note, 'Dinner at Kolachi');
    expect(r.tags, ['family', 'work']);
    expect(parseNote('#solo').note, '');
    expect(parseNote('plain').tags, isEmpty);
  });
}

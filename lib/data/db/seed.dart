import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../../core/theme/app_colors.dart';

/// What the app starts with: the usual categories and a cash account for a new
/// phone, or a whole made-up history to look around in.
///
/// The history comes from a fixed seed, so it is the same on every device.
abstract final class Seed {
  static const accounts = <Map<String, Object?>>[
    {
      'id': 'acc_cash',
      'name': 'Cash',
      'icon_name': 'cash',
      'color_value': 0xFF8B5CF6,
      'opening_balance': 4500000,
      'sort_order': 0,
    },
    {
      'id': 'acc_card',
      'name': 'Red Card',
      'icon_name': 'card',
      'color_value': 0xFFF0384F,
      'opening_balance': 3200000,
      'sort_order': 1,
    },
    {
      'id': 'acc_bank',
      'name': 'Meezan Bank',
      'icon_name': 'bank',
      'color_value': 0xFF4A9BF0,
      'opening_balance': 11000000,
      'sort_order': 2,
    },
  ];

  /// name, icon, colour, weight (relative frequency), min/max in rupees
  static const _expenseSpec = <List<Object>>[
    ['Groceries', 'groceries', 0xFF4A9BF0, 22, 1500, 11000],
    ['Clothing & Shoes', 'clothing', 0xFFE8743B, 6, 2500, 18000],
    ['Cafes', 'cafe', 0xFF4CBF7F, 18, 350, 2600],
    ['Restaurants', 'restaurant', 0xFFEC6A9C, 10, 900, 7500],
    ['Transport', 'transport', 0xFF5B6CF0, 16, 150, 2200],
    ['Fuel', 'fuel', 0xFF2CBFBF, 7, 3000, 9000],
    ['Rent', 'rent', 0xFF8B5CF6, 2, 55000, 55000],
    ['Bills & Utilities', 'bills', 0xFFF0B429, 6, 1800, 14000],
    ['Health', 'health', 0xFFF0384F, 4, 800, 12000],
    ['Education', 'education', 0xFF7C4DEF, 3, 5000, 25000],
    ['Entertainment', 'entertainment', 0xFFEC6A9C, 7, 600, 4500],
    ['Shopping', 'shopping', 0xFF4CBF7F, 8, 1200, 16000],
    ['Travel', 'travel', 'skip', 2, 8000, 45000],
    ['Gifts', 'gift', 0xFFF0B429, 3, 1000, 9000],
  ];

  static const _incomeSpec = <List<Object>>[
    ['Salary', 'salary', 0xFF2FB573, 1, 285000, 285000],
    ['Freelance', 'freelance', 0xFF4A9BF0, 4, 15000, 90000],
    ['Business', 'business', 0xFF8B5CF6, 2, 20000, 120000],
    ['Investment', 'investment', 0xFF2CBFBF, 2, 5000, 40000],
    ['Bonus', 'bonus', 0xFFF0B429, 1, 25000, 75000],
    ['Refund', 'refund', 0xFF5B6CF0, 2, 500, 6000],
  ];

  static const _tagPool = <String>[
    'Vacation',
    'Family',
    'Work',
    'Monthly',
    'Urgent',
    'Planned',
    'Gift',
  ];

  /// Categories, and one empty account: without one there is nowhere for
  /// money to come out of.
  static Future<void> starter(DatabaseExecutor d) async {
    final batch = d.batch();
    for (final c in _categories()) {
      batch.insert('categories', c);
    }
    batch.insert('accounts', {...accounts.first, 'opening_balance': 0});
    await batch.commit(noResult: true);
  }

  static List<Map<String, Object?>> _categories() => [
    for (final (type, specs) in [
      ('expense', _expenseSpec),
      ('income', _incomeSpec),
    ])
      for (final (i, spec) in specs.indexed)
        {
          'id': 'cat_${spec[1]}',
          'name': spec[0],
          'icon_name': spec[1],
          'color_value': spec[2] is int
              ? spec[2]
              : AppColors.chartPalette[i % AppColors.chartPalette.length]
                    .toARGB32(),
          'type': type,
          'sort_order': i,
        },
  ];

  static Future<void> sample(DatabaseExecutor d) async {
    final rng = Random(20260112);
    final batch = d.batch();

    for (final a in accounts) {
      batch.insert('accounts', a);
    }

    for (final c in _categories()) {
      batch.insert('categories', c);
    }

    List<String> ids(List<List<Object>> specs) => [
      for (final s in specs) 'cat_${s[1]}',
    ];
    List<int> weights(List<List<Object>> specs) => [
      for (final s in specs) s[3] as int,
    ];
    List<List<int>> ranges(List<List<Object>> specs) => [
      for (final s in specs) [s[4] as int, s[5] as int],
    ];
    final expenseCats = ids(_expenseSpec);
    final expenseWeights = weights(_expenseSpec);
    final expenseRanges = ranges(_expenseSpec);
    final incomeCats = ids(_incomeSpec);
    final incomeWeights = weights(_incomeSpec);
    final incomeRanges = ranges(_incomeSpec);

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    for (final (id, name, rupees, category, day) in const [
      ('bill_rent', 'Apartment rent', 55000, 'cat_rent', 3),
      ('bill_electricity', 'Electricity', 14200, 'cat_bills', 22),
      ('bill_internet', 'Internet', 4500, 'cat_bills', 25),
      ('bill_phone', 'Phone', 1500, 'cat_bills', 27),
    ]) {
      // Already paid once its day has come round this month.
      final paid = today.day >= day;
      batch.insert('bills', {
        'id': id,
        'name': name,
        'amount': rupees * 100,
        'category_id': category,
        'account_id': 'acc_bank',
        'next_due': DateTime(
          today.year,
          today.month + (paid ? 1 : 0),
          day,
        ).millisecondsSinceEpoch,
        'due_day': day,
        'every_months': 1,
      });
    }

    final accountIds = accounts.map((a) => a['id']! as String).toList();
    var txIndex = 0;

    // Six months of history, ending today.
    for (var monthsBack = 5; monthsBack >= 0; monthsBack--) {
      final anchor = DateTime(now.year, now.month - monthsBack);
      final isCurrentMonth = monthsBack == 0;
      final lastDay = isCurrentMonth
          ? now.day
          : DateTime(anchor.year, anchor.month + 1, 0).day;

      // Salary on the 1st and rent on the 3rd — but never dated after today,
      // or the current month opens on an entry that has not happened yet.
      final salaryOn = DateTime(anchor.year, anchor.month, 1, 9, 30);
      if (!salaryOn.isAfter(now)) {
        batch.insert('txns', {
          'id': 'tx_${txIndex++}',
          'amount': 28500000,
          'type': 'income',
          'category_id': 'cat_salary',
          'account_id': 'acc_bank',
          'date': salaryOn.millisecondsSinceEpoch,
          'note': 'Monthly salary',
          'tags': 'Work|Monthly',
        });
      }

      final rentOn = DateTime(anchor.year, anchor.month, 3, 11);
      if (!rentOn.isAfter(now)) {
        batch.insert('txns', {
          'id': 'tx_${txIndex++}',
          'amount': 5500000,
          'type': 'expense',
          'category_id': 'cat_rent',
          'account_id': 'acc_bank',
          'date': rentOn.millisecondsSinceEpoch,
          'note': 'Apartment rent',
          'tags': 'Monthly',
          'bill_id': 'bill_rent',
          'bill_due': DateTime(
            anchor.year,
            anchor.month,
            3,
          ).millisecondsSinceEpoch,
        });
      }

      // Topping up cash and paying the card from the bank, as people do.
      // Without these the two everyday accounts only ever go down.
      final topUpOn = DateTime(anchor.year, anchor.month, 2, 10);
      if (!topUpOn.isAfter(now)) {
        for (final (account, rupees, note) in const [
          ('acc_cash', 60000, 'Cash withdrawal'),
          ('acc_card', 45000, 'Card payment'),
        ]) {
          batch.insert('transfers', {
            'id': 'mv_${account}_$monthsBack',
            'amount': rupees * 100,
            'from_account_id': 'acc_bank',
            'to_account_id': account,
            'date': topUpOn.millisecondsSinceEpoch,
            'note': note,
          });
        }
      }

      // A couple of extra income events.
      final extraIncome = 1 + rng.nextInt(3);
      for (var i = 0; i < extraIncome; i++) {
        final ci = _weighted(rng, incomeWeights);
        if (incomeCats[ci] == 'cat_salary') continue;
        final r = incomeRanges[ci];
        batch.insert('txns', {
          'id': 'tx_${txIndex++}',
          'amount': _amount(rng, r[0], r[1]),
          'type': 'income',
          'category_id': incomeCats[ci],
          'account_id': accountIds[rng.nextInt(accountIds.length)],
          'date': DateTime(
            anchor.year,
            anchor.month,
            1 + rng.nextInt(lastDay),
            10 + rng.nextInt(9),
          ).millisecondsSinceEpoch,
          'note': '',
          'tags': rng.nextBool() ? _tagPool[rng.nextInt(_tagPool.length)] : '',
        });
      }

      // Day-to-day spending.
      final spendCount = isCurrentMonth
          ? (lastDay * 1.4).round()
          : 38 + rng.nextInt(14);
      for (var i = 0; i < spendCount; i++) {
        final ci = _weighted(rng, expenseWeights);
        if (expenseCats[ci] == 'cat_rent') continue;
        final r = expenseRanges[ci];
        final day = 1 + rng.nextInt(lastDay);
        final tagCount = rng.nextInt(10) < 3 ? 1 + rng.nextInt(2) : 0;
        final tags = <String>{};
        for (var t = 0; t < tagCount; t++) {
          tags.add(_tagPool[rng.nextInt(_tagPool.length)]);
        }
        batch.insert('txns', {
          'id': 'tx_${txIndex++}',
          'amount': _amount(rng, r[0], r[1]),
          'type': 'expense',
          'category_id': expenseCats[ci],
          'account_id': accountIds[rng.nextInt(accountIds.length)],
          'date': DateTime(
            anchor.year,
            anchor.month,
            day,
            8 + rng.nextInt(13),
            rng.nextInt(60),
          ).millisecondsSinceEpoch,
          'note': '',
          'tags': tags.join('|'),
        });
      }
    }

    const budgets = <Map<String, Object?>>[
      {
        'id': 'bud_groceries',
        'name': 'Groceries',
        'icon_name': 'groceries',
        'color_value': 0xFF4A9BF0,
        'limit_amount': 6500000,
        'category_id': 'cat_groceries',
        'alerts_enabled': 1,
        'alert_threshold': 0.8,
        'sort_order': 0,
      },
      {
        'id': 'bud_cafe',
        'name': 'Cafes & Dining',
        'icon_name': 'cafe',
        'color_value': 0xFF4CBF7F,
        'limit_amount': 2500000,
        'category_id': 'cat_cafe',
        'alerts_enabled': 1,
        'alert_threshold': 0.75,
        'sort_order': 1,
      },
      {
        'id': 'bud_transport',
        'name': 'Transport',
        'icon_name': 'transport',
        'color_value': 0xFF5B6CF0,
        'limit_amount': 1800000,
        'category_id': 'cat_transport',
        'alerts_enabled': 1,
        'alert_threshold': 0.8,
        'sort_order': 2,
      },
      {
        'id': 'bud_shopping',
        'name': 'Shopping',
        'icon_name': 'shopping',
        'color_value': 0xFFE8743B,
        'limit_amount': 3500000,
        'category_id': 'cat_shopping',
        'alerts_enabled': 1,
        'alert_threshold': 0.8,
        'sort_order': 3,
      },
      {
        'id': 'bud_all',
        'name': 'Everything this month',
        'icon_name': 'wallet',
        'color_value': 0xFF8B5CF6,
        'limit_amount': 22000000,
        'category_id': null,
        'alerts_enabled': 1,
        'alert_threshold': 0.9,
        'sort_order': 4,
      },
    ];
    for (final b in budgets) {
      batch.insert('budgets', b);
    }

    for (final (id, name, rupees, daysAgo) in const [
      ('person_bilal', 'Bilal', 5000, 11),
      ('person_sana', 'Sana', 2000, 7),
      ('person_hamza', 'Hamza', -3500, 4),
    ]) {
      final date = DateTime(
        today.year,
        today.month,
        today.day - daysAgo,
        18,
      ).millisecondsSinceEpoch;
      batch.insert('people', {'id': id, 'name': name, 'created_at': date});
      batch.insert('loans', {
        'id': 'loan_$id',
        'person_id': id,
        'account_id': 'acc_cash',
        'amount': rupees * 100,
        'date': date,
      });
    }

    final goalBase = DateTime(
      now.year,
      now.month - 7,
      1,
    ).millisecondsSinceEpoch;
    final goals = <Map<String, Object?>>[
      {
        'id': 'goal_house',
        'name': 'House by the Sea',
        'icon_name': 'home',
        'color_value': 0xFFE8743B,
        'target_amount': 250000000,
        'saved_amount': 87500000,
        'created_at': goalBase,
        'pinned': 1,
        // Deliberately behind schedule, so the Plan screen shows the
        // off-target warning rather than only the happy path.
        'deadline': DateTime(now.year, now.month + 4, 1).millisecondsSinceEpoch,
      },
      {
        'id': 'goal_car',
        'name': 'Save for a Car',
        'icon_name': 'car',
        'color_value': 0xFFF0384F,
        'target_amount': 75000000,
        'saved_amount': 41250000,
        'created_at': goalBase,
        'deadline': DateTime(now.year + 1, now.month, 1).millisecondsSinceEpoch,
      },
      {
        'id': 'goal_education',
        'name': 'Save for Education',
        'icon_name': 'education',
        'color_value': 0xFF8B5CF6,
        'target_amount': 25000000,
        'saved_amount': 6250000,
        'created_at': goalBase,
        'deadline': DateTime(now.year + 2, now.month, 1).millisecondsSinceEpoch,
      },
      {
        'id': 'goal_vacation',
        'name': 'Vacation fund',
        'icon_name': 'vacation',
        'color_value': 0xFF4A9BF0,
        'target_amount': 50000000,
        'saved_amount': 32500000,
        'created_at': goalBase,
        'deadline': DateTime(now.year, now.month + 5, 1).millisecondsSinceEpoch,
      },
      {
        'id': 'goal_health',
        'name': 'Health Savings',
        'icon_name': 'health',
        'color_value': 0xFF4CBF7F,
        'target_amount': 30000000,
        'saved_amount': 13500000,
        'created_at': goalBase,
        'deadline': DateTime(
          now.year + 1,
          now.month + 6,
          1,
        ).millisecondsSinceEpoch,
      },
    ];
    for (final g in goals) {
      batch.insert('goals', g);
    }

    await batch.commit(noResult: true);
  }

  /// Rupees -> paisa, rounded to a believable 50-rupee-ish granularity.
  static int _amount(Random rng, int minRupees, int maxRupees) {
    final span = maxRupees - minRupees;
    final rupees = minRupees + (span == 0 ? 0 : rng.nextInt(span + 1));
    final cents = rng.nextInt(10) < 6 ? 0 : rng.nextInt(100);
    return rupees * 100 + cents;
  }

  static int _weighted(Random rng, List<int> weights) {
    final total = weights.fold<int>(0, (a, b) => a + b);
    var roll = rng.nextInt(total);
    for (var i = 0; i < weights.length; i++) {
      roll -= weights[i];
      if (roll < 0) return i;
    }
    return weights.length - 1;
  }
}

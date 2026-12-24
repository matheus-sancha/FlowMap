import 'package:flowmap/src/features/flow/application/takt_balance.dart';
import 'package:flutter_test/flutter_test.dart';

/// The rebalancing rule on its own (DESIGN.md §7.4) — no database, no view and
/// no engine, because the map and the run both have to get the same answer out
/// of it and the arithmetic is the thing worth pinning.
void main() {
  const takt = Duration(minutes: 40);

  BalanceStep step(
    String? type, {
    int? measured,
    Duration? cap = takt,
    double rework = 0,
    bool pinned = false,
  }) => (
    typeName: type,
    measured: measured == null ? null : Duration(minutes: measured),
    takt: cap,
    rework: rework,
    pinned: pinned,
  );

  // Orders of one piece, which is what the rule was written for. What a batch
  // does to it is a group of its own below.
  List<BalanceGroup> groupsOf(List<BalanceStep> steps) =>
      balanceFlow(steps, batchSize: 1);
  Map<int, Duration> sharesOf(List<BalanceStep> steps) =>
      balancedOrderWork(steps, batchSize: 1);

  group('what makes a group', () {
    test('adjacent steps of one type are one group', () {
      final groups = groupsOf([
        step('Cladding', measured: 30),
        step('Cladding', measured: 30),
        step('Cladding', measured: 30),
      ]);

      expect(groups, hasLength(1));
      expect(groups.single.typeName, 'Cladding');
      expect(groups.single.indices, [0, 1, 2]);
    });

    test('a furnace between two claddings makes two groups', () {
      // Adjacency is what makes the rule physical: work cannot move across an
      // intervening operation, so cladding again after heat treat is a
      // different operation rather than more of the same one.
      final groups = groupsOf([
        step('Cladding', measured: 30),
        step('Cladding', measured: 30),
        step('Heat treat', measured: 60),
        step('Cladding', measured: 20),
        step('Cladding', measured: 20),
      ]);

      expect(groups, hasLength(2));
      expect(groups.first.indices, [0, 1]);
      expect(groups.last.indices, [3, 4]);
    });

    test('a lone workcenter is not a group and keeps what was measured', () {
      // The case that has to stay exactly as it was: a flow of unlike machines
      // must behave as it did before this rule existed.
      final groups = groupsOf([
        step('Cladding', measured: 30),
        step('Heat treat', measured: 60),
        step('Test', measured: 10),
      ]);

      expect(groups, isEmpty);
      expect(sharesOf([
        step('Cladding', measured: 30),
        step('Heat treat', measured: 60),
      ]), isEmpty);
    });

    test('a step with no type joins nothing, and breaks the run', () {
      // An unbound step, or one whose workcenter was never typed. It cannot be
      // balanced against anything, and it separates what is on either side of
      // it for the same reason a furnace does.
      final groups = groupsOf([
        step('Cladding', measured: 30),
        step(null, measured: 30),
        step('Cladding', measured: 30),
      ]);

      expect(groups, isEmpty);
    });
  });

  group('the split', () {
    test('each fills to takt and the last takes the remainder', () {
      // 90 minutes of work across three 40-minute workcenters: 40, 40, and 10 left
      // over on the last.
      final groups = groupsOf([
        step('Cladding', measured: 30),
        step('Cladding', measured: 30),
        step('Cladding', measured: 30),
      ]);

      expect(groups.single.derived, {
        0: const Duration(minutes: 40),
        1: const Duration(minutes: 40),
        2: const Duration(minutes: 10),
      });
    });

    test('the last workcenter may be over takt, and that is the finding', () {
      // 150 minutes across three: the group is the bottleneck and the overflow
      // shows at the end of the run rather than being smeared across it.
      final groups = groupsOf([
        step('Cladding', measured: 50),
        step('Cladding', measured: 50),
        step('Cladding', measured: 50),
      ]);

      expect(groups.single.derived[2], const Duration(minutes: 70));
    });

    test('a group with slack leaves later workcenters empty', () {
      // 30 minutes across three 40-minute workcenters: the first swallows it and
      // the two behind it have nothing left to do.
      final groups = groupsOf([
        step('Cladding', measured: 25),
        step('Cladding', measured: 4),
        step('Cladding', measured: 1),
      ]);

      expect(groups.single.derived, {
        0: const Duration(minutes: 30),
        1: Duration.zero,
        2: Duration.zero,
      });
    });

    test('the split always sums to what was measured', () {
      // The invariant that makes this a redistribution rather than a rewrite:
      // no work is created or lost, whatever the takt is.
      for (final cap in [1, 7, 40, 500]) {
        final group = groupsOf([
          step('Cladding', measured: 30, cap: Duration(minutes: cap)),
          step('Cladding', measured: 45, cap: Duration(minutes: cap)),
          step('Cladding', measured: 15, cap: Duration(minutes: cap)),
        ]).single;

        expect(
          group.derived.values.fold(Duration.zero, (a, b) => a + b),
          const Duration(minutes: 90),
          reason: 'at a $cap-minute takt',
        );
        expect(group.measuredTotal, const Duration(minutes: 90));
      }
    });

    test('changing the takt moves the balance with no other edit', () {
      // The whole ask, stated as a test: the same measurements, two takts.
      List<BalanceStep> flow(int cap) => [
        step('Cladding', measured: 30, cap: Duration(minutes: cap)),
        step('Cladding', measured: 30, cap: Duration(minutes: cap)),
        step('Cladding', measured: 30, cap: Duration(minutes: cap)),
      ];

      expect(sharesOf(flow(40)), {
        0: const Duration(minutes: 40),
        1: const Duration(minutes: 40),
        2: const Duration(minutes: 10),
      });
      expect(sharesOf(flow(25)), {
        0: const Duration(minutes: 25),
        1: const Duration(minutes: 25),
        2: const Duration(minutes: 40),
      });
    });

    test('each workcenter fills to its own takt, not to a shared one', () {
      // A three-shift workcenter and a one-shift one of the same type: one takt is
      // worth more clock at the first, so it takes more of the work.
      final group = groupsOf([
        step('Cladding', measured: 60, cap: const Duration(minutes: 60)),
        step('Cladding', measured: 60, cap: const Duration(minutes: 20)),
        step('Cladding', measured: 60, cap: const Duration(minutes: 20)),
      ]).single;

      expect(group.derived[0], const Duration(minutes: 60));
      expect(group.derived[1], const Duration(minutes: 20));
      expect(group.derived[2], const Duration(minutes: 100));
    });
  });

  /// A zero is how the plant says a part does not route through a workcenter
  /// (§7.7.1). Giving one a share puts work on a machine the part never visits.
  group('a workcenter this part does not run on', () {
    test('a zero keeps its zero and is not a member', () {
      // The defect, as data. `PN-1043` stores 0 h at HBM-09 and 146 h at
      // HBM-12; §7.4 gave HBM-09 94.3 h of HBM-12's work.
      final groups = groupsOf([
        step('Machining', measured: 0),
        step('Machining', measured: 146),
      ]);

      // One member is not a group, so HBM-12 keeps every minute of it.
      expect(groups, isEmpty);
      expect(sharesOf([
        step('Machining', measured: 0),
        step('Machining', measured: 146),
      ]), isEmpty);
    });

    test('a null is not a member either', () {
      // A blank cell is a different statement from a zero — it blocks the run
      // (§6.2) rather than saying the part skips the workcenter — but neither is
      // positive work, so neither takes a share.
      expect(
        groupsOf([step('Machining'), step('Machining', measured: 146)]),
        isEmpty,
      );
    });

    test('a workcenter sitting out does not wall off its neighbours', () {
      // Transparent, not a wall: it is the same operation, it simply has no
      // work of this part. Walling here would stop two machines sharing for a
      // reason nobody asked for and nothing on screen would say.
      final group = groupsOf([
        step('Machining', measured: 60),
        step('Machining', measured: 0),
        step('Machining', measured: 60),
      ]).single;

      expect(group.indices, [0, 2]);
      expect(group.measuredTotal, const Duration(minutes: 120));
      expect(group.derived, {
        0: const Duration(minutes: 40),
        2: const Duration(minutes: 80),
      });
      // And the workcenter sitting out is untouched — no share, no entry.
      expect(group.derived.containsKey(1), isFalse);
    });

    test('a member sitting out takes its missing takt with it', () {
      // A workcenter with no schedule would stop the group (see below) — but only
      // if it is a member. One this part does not run on has no cap to fill and
      // its missing schedule is not this group's problem.
      final group = groupsOf([
        step('Machining', measured: 60),
        step('Machining', measured: 0, cap: null),
        step('Machining', measured: 60),
      ]).single;

      expect(group.indices, [0, 2]);
    });
  });

  /// Pinning a workcenter out of its group (§7.7.4). On by default, so a pin is
  /// always something someone chose.
  group('a workcenter pinned by the user', () {
    test('keeps its measurement and takes no share', () {
      final group = groupsOf([
        step('Cladding', measured: 30),
        step('Cladding', measured: 30, pinned: true),
        step('Cladding', measured: 30),
      ]).single;

      expect(group.indices, [0, 2]);
      // Only the two that share are in the pot — the pinned one's 30 stays its
      // own, which is what "leave this workcenter alone" has to mean.
      expect(group.measuredTotal, const Duration(minutes: 60));
      expect(group.derived, {
        0: const Duration(minutes: 40),
        2: const Duration(minutes: 20),
      });
    });

    test('is transparent, not a wall', () {
      // The decision that only bites at three members or more: pinning the
      // middle workcenter must not stop the outer two sharing, because it is the
      // same operation and only its content is fixed.
      final group = groupsOf([
        step('Cladding', measured: 50),
        step('Cladding', measured: 50, pinned: true),
        step('Cladding', measured: 50),
      ]).single;

      expect(group.indices, [0, 2]);
      expect(group.derived[0], const Duration(minutes: 40));
      expect(group.derived[2], const Duration(minutes: 60));
    });

    test('pinning one of a pair leaves the other whole', () {
      // Every group on the real plant is exactly two workcenters, so this is the
      // case the field will actually see: nothing moves at all.
      expect(
        groupsOf([
          step('Cladding', measured: 30, pinned: true),
          step('Cladding', measured: 30),
        ]),
        isEmpty,
      );
    });

    test('pinning every member balances nothing', () {
      expect(
        groupsOf([
          step('Cladding', measured: 30, pinned: true),
          step('Cladding', measured: 30, pinned: true),
        ]),
        isEmpty,
      );
    });
  });

  /// What a surface says about why a step is or is not sharing work (§7.7.4).
  group('the standing a step reports', () {
    test('names each reason, from the same walk as the split', () {
      final standings = balanceStandings([
        step('Cladding', measured: 30),
        step('Cladding', measured: 30),
        step('Cladding', measured: 30, pinned: true),
        step('Cladding', measured: 0),
        step(null, measured: 30),
        step('Heat treat', measured: 30),
      ]);

      expect(standings[0], BalanceStanding.balanced);
      // The last member that takes a share holds the remainder rather than a
      // fill, and says so — the two earn different sentences (§9.5).
      expect(standings[1], BalanceStanding.balancedRemainder);
      expect(standings[2], BalanceStanding.pinned);
      expect(standings[3], BalanceStanding.noWorkHere);
      expect(standings[4], BalanceStanding.noType);
      expect(standings[5], BalanceStanding.noLikeNeighbour);
    });

    test('only the last member of a group holds the remainder', () {
      // Three that all take a share: two fill to their own takt and the third
      // takes what is left. The caption written for a fill is false of the
      // third — on HBM-12 it claimed 165.2 h of content used one takt of
      // 90.7 h — so the standing has to tell them apart (§9.5).
      final standings = balanceStandings([
        step('Cladding', measured: 30),
        step('Cladding', measured: 30),
        step('Cladding', measured: 30),
      ]);

      expect(standings[0], BalanceStanding.balanced);
      expect(standings[1], BalanceStanding.balanced);
      expect(standings[2], BalanceStanding.balancedRemainder);
    });

    test('a workcenter sitting out does not become the remainder taker', () {
      // The last *member*, not the last step of the type-run. A zero is out of
      // the pot entirely (§7.7.1), so the remainder falls on the last workcenter
      // that actually has work.
      final standings = balanceStandings([
        step('Cladding', measured: 30),
        step('Cladding', measured: 30),
        step('Cladding', measured: 0),
      ]);

      expect(standings[0], BalanceStanding.balanced);
      expect(standings[1], BalanceStanding.balancedRemainder);
      expect(standings[2], BalanceStanding.noWorkHere);
    });

    test('a lone workcenter of its type says so', () {
      // The sentence that would have answered this round's opening question in
      // one click.
      expect(
        balanceStandings([step('Cladding', measured: 30)])[0],
        BalanceStanding.noLikeNeighbour,
      );
    });

    test('an untyped workcenter says that first, before anything else', () {
      // CLD-04 on the real plant: it sits beside CLD-13 and would be a group,
      // and the reason it is not is the missing type rather than the
      // neighbour.
      final standings = balanceStandings([
        step(null, measured: 30),
        step('Cladding', measured: 30),
      ]);

      expect(standings[0], BalanceStanding.noType);
    });
  });

  group('when the rule refuses to answer', () {
    test('a group nothing was measured in is left alone', () {
      // Zero split three ways is three zeroes, and a zero is a number someone
      // will add up. The step's own readiness problem is what should speak.
      expect(
        groupsOf([step('Cladding'), step('Cladding'), step('Cladding')]),
        isEmpty,
      );
    });

    test('one member with no takt stops the whole group', () {
      // No cap to fill to, so the split would be an invention. The measured
      // figures stand and the missing schedule is what gets reported.
      expect(
        groupsOf([
          step('Cladding', measured: 30),
          step('Cladding', measured: 30, cap: null),
          step('Cladding', measured: 30),
        ]),
        isEmpty,
      );
    });

    test('an empty flow balances nothing', () {
      expect(groupsOf(const []), isEmpty);
      expect(sharesOf(const []), isEmpty);
    });
  });

  group('the cap allows for rework (§9.8)', () {
    // **The defect the field found by reading a Gantt**: the balance filled
    // each workcenter to one takt of its capacity using *measured* work, and the
    // engine then charged `measured × (1 + rework) ÷ availability`. Availability
    // cancels; rework does not — so a balanced workcenter was over its takt by
    // exactly `(1 + rework)`, every time, on every workcenter with any.
    //
    // Measured on the live plant at two availabilities, 1.00 and 0.83, and the
    // overshoot was 1.037 in both.

    /// What the engine charges for [measured] at a workcenter, in its open clock.
    Duration charged(Duration measured, double rework, double availability) =>
        Duration(
          seconds: (measured.inSeconds * (1 + rework) / availability).round(),
        );

    test('a workcenter filled to the cap is charged exactly one takt', () {
      // CLD-04 as it stands: 22.78 h open a day, availability 1.00, rework
      // 3.7 %, a four-day takt.
      const openPerDay = Duration(minutes: 1367); // 22.78 h
      const taktDays = 4;
      const rework = 0.037;
      const availability = 1.0;

      final capacity = openPerDay * taktDays * availability;
      final cap = contentThatFitsInOneTakt(capacity, rework);

      // The whole claim, in one line: fill to the cap, pay the rework, and the
      // workcenter has used one takt of its open time and no more.
      final used = charged(cap, rework, availability);
      expect(used.inMinutes, closeTo((openPerDay * taktDays).inMinutes, 1));
    });

    test('and it holds at an availability that is not 1', () {
      // HBM-06 and HBM-05 run at 0.83. If availability did not cancel, this
      // would come out somewhere else entirely — which is why the fix divides
      // by rework alone.
      const openPerDay = Duration(minutes: 1367);
      const taktDays = 4;
      const rework = 0.037;
      const availability = 0.83;

      final capacity = Duration(
        seconds: ((openPerDay * taktDays).inSeconds * availability).round(),
      );
      final cap = contentThatFitsInOneTakt(capacity, rework);

      final used = charged(cap, rework, availability);
      expect(used.inMinutes, closeTo((openPerDay * taktDays).inMinutes, 2));
    });

    test('the old cap was over by exactly the rework, and this shows it', () {
      const capacity = Duration(hours: 100);
      const rework = 0.037;

      // What the balance used to fill to, charged:
      final before = charged(capacity, rework, 1);
      expect(before.inMinutes, closeTo(103.7 * 60, 1));

      // And what it fills to now:
      final after = charged(contentThatFitsInOneTakt(capacity, rework), rework, 1);
      expect(after.inMinutes, closeTo(100 * 60, 1));
    });

    test('no rework leaves the cap exactly as it was', () {
      // Every workcenter without rework must balance byte for byte as before, or
      // this round would move figures it has no business moving.
      const capacity = Duration(hours: 100);
      expect(contentThatFitsInOneTakt(capacity, 0), capacity);
      expect(contentThatFitsInOneTakt(capacity, -1), capacity);
    });

    test('the group still fills the first and leaves the rest on the last', () {
      // The rule itself is untouched — only the cap it fills to. Two cladding
      // machines, 113 h measured between them, 91.1 h of capacity in a takt.
      const capacity = Duration(minutes: 5466); // 91.1 h
      final derived = groupsOf([
        step('Cladding', measured: 4620, cap: capacity, rework: 0.037), // 77 h
        step('Cladding', measured: 2160, cap: capacity, rework: 0.037), // 36 h
      ]).single.derived;

      expect(
        derived[0],
        contentThatFitsInOneTakt(capacity, 0.037),
        reason: 'the first fills to the cap',
      );
      expect(
        derived[0]! + derived[1]!,
        const Duration(minutes: 4620 + 2160),
        reason: 'and nothing is created or lost between them',
      );
      // The first is now charged exactly one takt rather than 3.7 % over it.
      expect(withRework(derived[0]!, 0.037), capacity);
    });
  });

  group('one takt covers the whole order (#69)', () {
    // Three like machines, 30 h a piece measured at each, one takt worth 40 h of
    // their capacity, 3.7 % rework. By hand:
    //
    //   one takt holds 40 ÷ 1.037        = 38.5728 h of measured work
    //   an order of 1 is 3 × 30          = 90 h:  38.5728, 38.5728, 12.8544
    //     and with the rework charged    =        40.00,   40.00,   13.33
    //   an order of 10 is 10 × 90        = 900 h: 38.5728, 38.5728, 822.8544
    //     and with the rework charged    =        40.00,   40.00,   853.30
    List<double> chargedHours(int batchSize, {double rework = 0.037}) {
      final shares = balancedOrderWork([
        for (var i = 0; i < 3; i++)
          step(
            'Cladding',
            measured: 30 * 60,
            cap: const Duration(hours: 40),
            rework: rework,
          ),
      ], batchSize: batchSize);
      return [
        for (var i = 0; i < 3; i++)
          withRework(shares[i]!, rework).inSeconds / 3600,
      ];
    }

    void expectHours(List<double> actual, List<double> byHand) => expect(
      actual,
      [for (final hours in byHand) closeTo(hours, 0.005)],
    );

    test('an order of one, with rework', () {
      expectHours(chargedHours(1), [40, 40, 13.33]);
    });

    test('an order of ten fills the first machine no further', () {
      expectHours(chargedHours(10), [40, 40, 853.30]);
    });

    test('and with no rework the measured hours are split as they are', () {
      expectHours(chargedHours(1, rework: 0), [40, 40, 10]);
      expectHours(chargedHours(10, rework: 0), [40, 40, 820]);
    });

    test('each member fills by its own rework, not by its neighbour\'s', () {
      // 40 ÷ 1.25 = 32 h of work at the first and 40 ÷ 1.6 = 25 h at the second,
      // each of them one whole takt once charged; the last is left 43 of 100.
      final shares = sharesOf([
        for (final (minutes, rework) in const [
          (40 * 60, 0.25),
          (30 * 60, 0.6),
          (30 * 60, 0.0),
        ])
          step(
            'Cladding',
            measured: minutes,
            cap: const Duration(hours: 40),
            rework: rework,
          ),
      ]);

      expect(shares, {
        0: const Duration(hours: 32),
        1: const Duration(hours: 25),
        2: const Duration(hours: 43),
      });
    });
  });

  group('days of stock (§5.5)', () {
    // One takt releases one order, and a takt here is 40 h.
    Duration stock(int pieces, {required double batchSize}) => stockDuration(
      pieces: pieces,
      batchSize: batchSize,
      takt: const Duration(hours: 40),
    );

    test('are pieces × takt when an order is one piece', () {
      expect(stock(10, batchSize: 1), const Duration(hours: 400));
    });

    test('are orders\' worth of pieces × takt when it is more', () {
      expect(stock(10, batchSize: 10), const Duration(hours: 40));
      // Half an order's worth is half a takt, not none and not a whole one.
      expect(stock(15, batchSize: 10), const Duration(hours: 60));
      expect(stock(0, batchSize: 10), Duration.zero);
    });

    test('do not jump when one order in a mixed study changes size', () {
      // Eleven orders of one and ten of ten, all of it standing in the pile: 21
      // orders, so 21 takts. One order more of ten is still 21 orders. The most
      // common batch would read 111 takts and then 12.
      double takts(List<int> batches) =>
          stock(
            batches.reduce((a, b) => a + b),
            batchSize: averageBatchSize(batches),
          ).inMinutes /
          (40 * 60);

      expect(takts([...List.filled(11, 1), ...List.filled(10, 10)]), 21);
      expect(takts([...List.filled(10, 1), ...List.filled(11, 10)]), 21);
    });

    test('read one piece an order where no order says', () {
      expect(averageBatchSize(const []), 1);
      expect(averageBatchSize([0, -3]), 1);
      // A batch nobody can order is not an order to divide by either.
      expect(averageBatchSize([0, 10, 4]), 7);
    });
  });
}

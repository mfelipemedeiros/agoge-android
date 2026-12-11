import 'dart:convert';
import 'dart:io';

import 'package:agoge/core/db/app_database.dart';
import 'package:agoge/features/launcher/domain/app_mode.dart';
import 'package:agoge/features/protection/domain/policy.dart';
import 'package:agoge/features/protection/domain/protection_config.dart';
import 'package:agoge/features/routine/domain/day_plan.dart';
import 'package:flutter_test/flutter_test.dart';

/// Casos compartilhados com o teste Kotlin (`PolicyEvaluatorTest`): mesma fixture,
/// mesmas respostas, para o espelho Dart não divergir do avaliador nativo.
void main() {
  final fixture = jsonDecode(File('test/fixtures/block_policy_cases.json').readAsStringSync())
      as Map<String, dynamic>;
  final snapshots = (fixture['snapshots'] as Map).cast<String, Map<String, dynamic>>();

  DayBlock block(Map<String, dynamic> b, int i) => DayBlock(
        id: '$i',
        updatedAt: DateTime(2026),
        deletedAt: null,
        areaId: 'area_treino',
        title: 't',
        weekday: b['weekday'] as int?,
        startMinute: b['start'] as int,
        endMinute: b['end'] as int,
        kind: b['kind'] as String,
        action: null,
        weekdays: (b['days'] as List?)?.join(','),
        lock: b['lock'] as String?,
      );

  List<Map<String, dynamic>> schedule(Map<String, dynamic> snap) =>
      (snap['schedule'] as List).cast<Map<String, dynamic>>();
  List<DayBlock> blocksOf(Map<String, dynamic> snap) =>
      [for (final (i, b) in schedule(snap).indexed) block(b, i)];
  DateTime at(int weekday, int minute) => DateTime(2026, 1, 4 + weekday, minute ~/ 60, minute % 60);

  /// Bloqueio em vigor, com os liberados do próprio bloco na fixture (o avaliador
  /// nativo lê `allow` do bloco; aqui o mesmo, sem passar pelo compilador).
  ActiveLock? lockFor(Map<String, dynamic> snap, int weekday, int minute) =>
      strongestLock(liveBlocks(blocksOf(snap), at(weekday, minute)), (b) {
        final j = schedule(snap)[int.parse(b.id)];
        return ((j['allow'] as List?) ?? const []).cast<String>().toSet();
      });

  AppMode modeFor(Map<String, dynamic> snap, int weekday, int minute) {
    // 5/1/2026 é uma segunda-feira.
    return effectiveMode(
        manual: AppMode.parse(snap['manualMode'] as String?),
        currentBlockKind: agoraBlocks(blocksOf(snap), at(weekday, minute)).current?.kind);
  }

  for (final c in (fixture['cases'] as List).cast<Map<String, dynamic>>()) {
    test(c['name'] as String, () {
      final snap = snapshots[c['snapshot']]!;
      final config = ProtectionConfig.fromSnapshotJson(jsonEncode(snap));
      final mode = modeFor(snap, c['weekday'] as int, c['minute'] as int);
      final pkg = c['pkg'] as String;
      if (c.containsKey('expect')) {
        final used = ((c['used'] as Map?) ?? const {}).cast<String, int>();
        final granted = ((c['granted'] as List?) ?? const []).cast<String>();
        final d = evaluatePolicy(
          config: config,
          protectionEnabled: true,
          pkg: pkg,
          mode: mode,
          vpnActive: c['vpnActive'] as bool? ?? true,
          usedMinutes: used[pkg] ?? 0,
          distractionMinutes: distractionMinutesToday(config, used),
          granted: granted.contains(pkg),
          lock: lockFor(snap, c['weekday'] as int, c['minute'] as int),
        );
        final names = {
          PolicyDecision.allow: 'ALLOW',
          PolicyDecision.pause: 'PAUSE',
          PolicyDecision.blockFocus: 'BLOCK_FOCUS',
          PolicyDecision.blockBudget: 'BLOCK_BUDGET',
          PolicyDecision.blockAdult: 'BLOCK_ADULT',
          PolicyDecision.blockAlways: 'BLOCK_ALWAYS',
          PolicyDecision.blockNoVpn: 'BLOCK_NO_VPN',
          PolicyDecision.blockSchedule: 'BLOCK_SCHEDULE',
        };
        expect(names[d], c['expect']);
      } else {
        expect(
          shortFormBlocked(
              setting: config.shortFormFor(pkg), mode: mode, usedMinutes: c['shortUsed'] as int),
          c['expectShort'],
        );
      }
    });
  }

  group('compilador do snapshot (horários)', () {
    DayBlock b(String id, {String? lock, String? days, String area = 'area_trabalho'}) => DayBlock(
          id: id,
          updatedAt: DateTime(2026),
          deletedAt: null,
          areaId: area,
          title: 'Bloco $id',
          weekday: null,
          startMinute: 540,
          endMinute: 720,
          kind: 'foco',
          action: null,
          weekdays: days,
          lock: lock,
        );

    test('liberados = gerais + apps da área do bloco; dias vão no snapshot', () {
      final json = jsonDecode(compileSnapshot(
        config: const ProtectionConfig(lockAllow: ['com.slack']),
        blocks: [b('1', lock: 'tudo', days: '1,2,3,4,5'), b('2')],
        manualMode: 'normal',
        detectors: const [],
        areaKeyById: const {'area_trabalho': 'trabalho'},
        areaApps: const {'trabalho': ['com.google.android.gm'], 'treino': ['com.strava']},
      )) as Map<String, dynamic>;
      final sched = (json['schedule'] as List).cast<Map<String, dynamic>>();
      expect(sched[0]['lock'], 'tudo');
      expect(sched[0]['days'], [1, 2, 3, 4, 5]);
      expect((sched[0]['allow'] as List).toSet(), {'com.slack', 'com.google.android.gm'});
      expect(sched[1].containsKey('lock'), isFalse);
      expect(sched[1]['days'], isNull);
      expect(json['lockAllow'], ['com.slack']);
      // E a configuração volta do snapshot.
      expect(ProtectionConfig.fromSnapshotJson(jsonEncode(json)).lockAllow, ['com.slack']);
    });

    test('dias: weekdays tem precedência e lista vazia = todos', () {
      expect(blockDays(b('x', days: '1,3')), {1, 3});
      expect(blockDays(b('x', days: '')), isNull);
      expect(encodeDays({1, 2, 3, 4, 5, 6, 7}), '');
      expect(encodeDays({5, 1}), '1,5');
    });
  });
}

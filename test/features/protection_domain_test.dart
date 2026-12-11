import 'dart:convert';

import 'package:agoge/core/db/app_database.dart';
import 'package:agoge/data/church/liturgy.dart';
import 'package:agoge/data/launcher/launcher_service.dart';
import 'package:agoge/data/launcher/widget_data.dart';
import 'package:agoge/features/launcher/domain/app_folders.dart';
import 'package:agoge/features/protection/domain/partner_report.dart';
import 'package:agoge/features/protection/domain/policy.dart';
import 'package:agoge/features/protection/domain/protection_config.dart';
import 'package:agoge/features/protection/domain/usage_trend.dart';
import 'package:flutter_test/flutter_test.dart';

DayBlock _block(String title, int start, int end, {String kind = 'foco', int? weekday}) => DayBlock(
      id: title,
      updatedAt: DateTime(2026),
      deletedAt: null,
      areaId: 'area_trabalho',
      title: title,
      weekday: weekday,
      startMinute: start,
      endMinute: end,
      kind: kind,
      action: null,
    );

Task _task(String title) => Task(
      id: title,
      updatedAt: DateTime(2026),
      deletedAt: null,
      areaId: 'area_trabalho',
      projectId: null,
      title: title,
      notes: '',
      dueDate: null,
      priority: 0,
      completedAt: null,
    );

void main() {
  group('snapshot', () {
    const detector = ShortFormDetectorDef(
        pkg: 'com.google.android.youtube', label: 'YouTube', viewIds: ['reel_recycler'], texts: ['shorts']);

    test('compila e lê de volta a configuração (ida e volta)', () {
      const config = ProtectionConfig(
        rules: [
          AppRule(pkg: 'com.instagram.android', label: 'Instagram', category: AppCategory.distracao, budgetMinutes: 20),
          AppRule(pkg: 'com.adult.app', label: 'X', category: AppCategory.adulto),
        ],
        shortForm: [
          ShortFormSetting(pkg: 'com.google.android.youtube', mode: ShortFormMode.block),
          ShortFormSetting(pkg: 'com.instagram.android', mode: ShortFormMode.limit, limitMinutes: 12),
          ShortFormSetting(pkg: 'com.kwai.video'), // off: não vai no snapshot
        ],
        unlocksPerDay: 5,
        vpnEnabled: true,
        blockBrowsersWithoutVpn: false,
        domains: ['bad.example'],
      );
      final json = compileSnapshot(
          config: config, blocks: [_block('Foco', 540, 720)], manualMode: 'foco', detectors: [detector]);
      final o = jsonDecode(json) as Map<String, dynamic>;
      expect(o['version'], 1);
      expect(o['manualMode'], 'foco');
      final entry = (o['schedule'] as List).single as Map<String, dynamic>;
      expect(entry, allOf(containsPair('weekday', null), containsPair('days', null),
          containsPair('start', 540), containsPair('end', 720), containsPair('kind', 'foco')));
      expect(entry.containsKey('lock'), isFalse); // bloco sem bloqueio de horário
      expect((o['shortForm'] as List).length, 2);
      expect((o['detectors'] as List).single['viewIds'], ['reel_recycler']);

      final back = ProtectionConfig.fromSnapshotJson(json);
      expect(back.rules.length, 2);
      expect(back.rule('com.instagram.android')!.budgetMinutes, 20);
      expect(back.rule('com.adult.app')!.category, AppCategory.adulto);
      expect(back.shortFormFor('com.instagram.android').limitMinutes, 12);
      expect(back.shortFormFor('com.kwai.video').mode, ShortFormMode.off);
      expect(back.unlocksPerDay, 5);
      expect(back.vpnEnabled, isTrue);
      expect(back.blockBrowsersWithoutVpn, isFalse);
      expect(back.domains, ['bad.example']);
    });

    test('blocos apagados não vão para o snapshot', () {
      final deleted = DayBlock(
          id: 'd', updatedAt: DateTime(2026), deletedAt: DateTime(2026), areaId: 'a', title: 'x',
          weekday: null, startMinute: 1, endMinute: 2, kind: 'foco', action: null);
      final json = compileSnapshot(
          config: const ProtectionConfig(), blocks: [deleted], manualMode: 'normal', detectors: const []);
      expect((jsonDecode(json) as Map)['schedule'], isEmpty);
    });

    test('bancos ficam fora da VPN; nenhum navegador entra nessa lista', () {
      final json = compileSnapshot(
          config: const ProtectionConfig(), blocks: const [], manualMode: 'normal', detectors: const []);
      final bypass = ((jsonDecode(json) as Map)['vpn']['bypassApps'] as List).cast<String>();
      expect(bypass, contains('com.nu.production'));
      for (final pkg in bypass) {
        expect(autoCategoryForNewApp(pkg), isNot(AppCategory.navegador), reason: pkg);
      }
    });

    test('JSON ausente ou inválido vira configuração vazia', () {
      expect(ProtectionConfig.fromSnapshotJson(null).rules, isEmpty);
      expect(ProtectionConfig.fromSnapshotJson('').rules, isEmpty);
      expect(ProtectionConfig.fromSnapshotJson('{não é json').rules, isEmpty);
    });

    test('categoria desconhecida é ignorada', () {
      final cfg = ProtectionConfig.fromSnapshotJson(jsonEncode({
        'version': 1,
        'rules': [
          {'pkg': 'a', 'category': 'inventada'},
          {'pkg': 'b', 'category': 'distracao'},
        ],
      }));
      expect(cfg.rules.map((r) => r.pkg), ['b']);
    });
  });

  group('pastas da gaveta', () {
    InstalledApp app(String pkg, {int cat = -1}) => InstalledApp(package: pkg, label: pkg, androidCategory: cat);

    test('precedência: manual > regra > favorito de área > pacote conhecido > categoria Android', () {
      const config = ProtectionConfig(rules: [
        AppRule(pkg: 'com.instagram.android', label: 'I', category: AppCategory.distracao),
        AppRule(pkg: 'com.x.adult', label: 'A', category: AppCategory.adulto),
      ]);
      expect(folderFor(app('com.instagram.android'), config: config), AppFolder.distracoes);
      expect(folderFor(app('com.instagram.android'), config: config, overrides: {'com.instagram.android': AppFolder.trabalho}),
          AppFolder.trabalho);
      expect(folderFor(app('com.x.adult'), config: config), AppFolder.bloqueados);
      expect(folderFor(app('com.nota'), areaApps: {'estudos': ['com.nota']}), AppFolder.estudos);
      expect(folderFor(app('com.android.chrome')), AppFolder.navegadores);
      expect(folderFor(app('com.reddit.frontpage')), AppFolder.distracoes);
    });

    test('categoria do Android', () {
      expect(folderFor(app('a', cat: 0)), AppFolder.jogos);
      expect(folderFor(app('a', cat: 1)), AppFolder.midia);
      expect(folderFor(app('a', cat: 2)), AppFolder.midia);
      expect(folderFor(app('a', cat: 4)), AppFolder.social);
      expect(folderFor(app('a', cat: 6)), AppFolder.mapas);
      expect(folderFor(app('a', cat: 7)), AppFolder.produtividade);
      expect(folderFor(app('a')), AppFolder.outros);
    });

    test('suspeitos e essenciais fixos', () {
      expect(folderFor(app('com.fun.xxx.player')), AppFolder.bloqueados);
      expect(folderFor(app('com.android.settings')), AppFolder.essenciais);
    });

    test('todo app cai em exatamente uma pasta e a ordem segue o enum', () {
      final apps = [for (var i = 0; i < 30; i++) app('pkg$i', cat: i % 9 - 1), app('com.android.chrome')];
      final groups = groupByFolder(apps);
      expect(groups.values.fold<int>(0, (a, l) => a + l.length), apps.length);
      final order = groups.keys.map((f) => f.index).toList();
      expect(order, [...order]..sort());
    });
  });

  group('widgets', () {
    final now = DateTime(2026, 12, 9, 10, 30); // quarta
    test('bloco atual com tempo restante e 3 tarefas', () {
      final d = buildWidgetData(
        now: now,
        blocks: [_block('Trabalho profundo', 540, 720)],
        openTasks: [_task('a'), _task('b'), _task('c'), _task('d')],
      );
      expect(d['agora_title'], 'Trabalho profundo');
      expect(d['agora_sub'], 'faltam 1 h 30 min');
      expect(d['tasks'], '• a\n• b\n• c');
      expect(d['church_title'], 'Quarta-feira da 2ª semana do Advento');
      expect(d['church_action'], contains('Gloriosos'));
    });
    test('sem bloco agora mostra o próximo', () {
      final d = buildWidgetData(now: now, blocks: [_block('Estudar', 840, 900)], openTasks: const []);
      expect(d['agora_title'], 'Depois: Estudar');
      expect(d['agora_sub'], 'às 14:00');
      expect(d['tasks'], '');
    });
    test('sem nada agendado', () {
      expect(buildWidgetData(now: now, blocks: const [], openTasks: const [])['agora_title'], 'Nada agendado agora');
    });
  });

  group('parceiro', () {
    test('relatório só com agregados', () {
      final r = buildPartnerReport(
          protectionOn: true, accessibilityOn: true, vpnOn: false, adminOn: true,
          tampered: false, focusMinutes: 120, tasksDone: 7);
      expect(r, contains('ligada'));
      expect(r, contains('2 de 3'));
      expect(r, contains('120 min'));
      expect(r, isNot(contains('Atenção')));
    });
    test('avisa quando algo foi desligado fora do app', () {
      final r = buildPartnerReport(
          protectionOn: false, accessibilityOn: false, vpnOn: false, adminOn: false,
          tampered: true, focusMinutes: 0, tasksDone: 0);
      expect(r, contains('DESLIGADA'));
      expect(r, contains('Atenção'));
    });
  });

  group('liturgia', () {
    test('lê leituras na ordem e as orações', () {
      final raw = '{"liturgia":"Dia","cor":"Roxo","oracoes":{"coleta":"C"},"leituras":{"evangelho":[{"referencia":"Mt","titulo":"E","texto":"t3"}],"primeiraLeitura":[{"referencia":"Is","titulo":"L","texto":"t1"}],"salmo":[{"referencia":"Sl","titulo":"S","texto":"t2"}]}}';
      final l = Liturgy.parse(raw)!;
      expect(l.readings.map((r) => r.kind), ['primeiraLeitura', 'salmo', 'evangelho']);
      expect(l.readings.first.kindLabel, '1ª Leitura');
      expect(l.prayers['coleta'], 'C');
      expect(l.color, 'Roxo');
    });
    test('JSON sem leituras ou inválido é nulo', () {
      expect(Liturgy.parse('{"liturgia":"x","leituras":{}}'), isNull);
      expect(Liturgy.parse('[]'), isNull);
      expect(Liturgy.parse('nope'), isNull);
    });
    test('tolera leitura como objeto único e ignora textos vazios', () {
      final l = Liturgy.parse(
          '{"leituras":{"evangelho":{"referencia":"Jo","titulo":"","texto":"ok"},"salmo":[{"texto":"  "}]}}')!;
      expect(l.readings.length, 1);
      expect(l.readings.single.text, 'ok');
    });
  });

  test('sites das distrações vão no snapshot só para apps marcados', () {
    final rules = const [
      AppRule(pkg: 'com.google.android.youtube', label: 'YouTube', category: AppCategory.distracao),
      AppRule(pkg: 'com.instagram.android', label: 'Instagram', category: AppCategory.essencial),
      AppRule(pkg: 'com.twitter.android', label: 'X', category: AppCategory.distracao),
    ];
    expect(distractionDomainsFor(rules), ['twitter.com', 'x.com', 'youtu.be', 'youtube.com']);
    expect(autoCategoryForNewApp('org.mozilla.focus'), AppCategory.navegador);
    expect(autoCategoryForNewApp('com.instagram.android'), AppCategory.distracao);
    expect(autoCategoryForNewApp('com.whatsapp'), isNull);
    expect(needsReview(4), isTrue);
    expect(needsReview(7), isFalse);
  });

  group('noite protegida', () {
    const on = ProtectionConfig(nightEnabled: true);
    test('bloqueio total 23h–6h atravessando a meia-noite', () {
      expect(activeLockFor(blocks: withNight(const [], on), now: DateTime(2026, 12, 11, 23, 30), config: on)?.lock, 'tudo');
      expect(activeLockFor(blocks: withNight(const [], on), now: DateTime(2026, 12, 12, 5, 59), config: on)?.title,
          kNightTitle);
      expect(activeLockFor(blocks: withNight(const [], on), now: DateTime(2026, 12, 12, 6), config: on), isNull);
      expect(withNight(const [], const ProtectionConfig()), isEmpty);
    });

    test('vai no snapshot como horário comum e volta na leitura', () {
      final json = compileSnapshot(config: on, blocks: const [], manualMode: 'normal', detectors: const []);
      final sched = (jsonDecode(json)['schedule'] as List).single as Map;
      expect((sched['title'], sched['lock'], sched['start'], sched['end'], sched['kind']),
          (kNightTitle, 'tudo', 23 * 60, 6 * 60, 'dormir'));
      final back = ProtectionConfig.fromSnapshotJson(json);
      expect((back.nightEnabled, back.nightStart, back.nightEnd), (true, 23 * 60, 6 * 60));
    });

    test('afrouxar pede autenticação; apertar é livre', () {
      expect(nightLoosens(const ProtectionConfig(), enabled: true, start: 22 * 60, end: 6 * 60), isFalse); // ligar
      expect(nightLoosens(on, enabled: false, start: 23 * 60, end: 6 * 60), isTrue); // desligar
      expect(nightLoosens(on, enabled: true, start: 22 * 60, end: 7 * 60), isFalse); // aumentar
      expect(nightLoosens(on, enabled: true, start: 0, end: 6 * 60), isTrue); // começa mais tarde
      expect(nightLoosens(on, enabled: true, start: 23 * 60, end: 5 * 60), isTrue); // termina mais cedo
      expect(nightLoosens(on, enabled: true, start: 21 * 60, end: 5 * 60), isTrue); // desloca
    });
  });

  test('desbloqueios: média da semana e comparação neutra', () {
    final today = DateTime(2026, 12, 15);
    final h = <String, int>{
      compactDay(today): 12,
      for (var i = 1; i <= 7; i++) compactDay(today.subtract(Duration(days: i))): 40,
      for (var i = 8; i <= 14; i++) compactDay(today.subtract(Duration(days: i))): 60,
    };
    final s = summarizeUnlocks(h, today);
    expect((s.today, s.week, s.previousWeek), (12, 40.0, 60.0));
    expect(unlockTrendLabel(s), contains('menos checagens'));
    expect(unlockTrendLabel(summarizeUnlocks(const {}, today)), isNull);
    expect(unlockTrendLabel(summarizeUnlocks({compactDay(DateTime(2026, 12, 14)): 30}, today)),
        'Média de 30 desbloqueios por dia nesta semana.');
  });
}

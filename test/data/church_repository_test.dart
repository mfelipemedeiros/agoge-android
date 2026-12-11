import 'dart:convert';
import 'dart:io';

import 'package:agoge/core/db/app_database.dart';
import 'package:agoge/data/repositories/church_repository.dart';
import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  final sample = File('test/fixtures/liturgia_sample.json').readAsStringSync();
  final day = DateTime(2026, 12, 9);

  setUp(() => db = AppDatabase(DatabaseConnection(NativeDatabase.memory())));
  tearDown(() => db.close());

  test('busca na rede, guarda no cache e depois funciona offline', () async {
    var calls = 0;
    Uri? last;
    final client = MockClient((req) async {
      calls++;
      last = req.url;
      return http.Response.bytes(utf8.encode(sample), 200);
    });
    final repo = ChurchRepository(db, client: client);
    final l = await repo.liturgy(day);
    expect(l!.title, 'Quarta-feira da 2ª Semana do Advento');
    expect(l.readings.length, 3);
    expect(last!.queryParameters, {'dia': '9', 'mes': '12', 'ano': '2026'});
    expect(calls, 1);

    // Sem rede: serve do cache.
    final offline = ChurchRepository(db, client: MockClient((_) async => throw const SocketException('off')));
    expect((await offline.liturgy(day))!.readings.length, 3);
    expect(calls, 1);
  });

  test('sem rede e sem cache devolve nulo', () async {
    final repo = ChurchRepository(db, client: MockClient((_) async => throw const SocketException('off')));
    expect(await repo.liturgy(day), isNull);
  });

  test('erro HTTP ou corpo inútil não é guardado', () async {
    final bad = ChurchRepository(db, client: MockClient((_) async => http.Response('erro', 500)));
    expect(await bad.liturgy(day), isNull);
    final empty = ChurchRepository(db, client: MockClient((_) async => http.Response('{"leituras":{}}', 200)));
    expect(await empty.liturgy(day), isNull);
    expect(await db.select(db.liturgyCache).get(), isEmpty);
  });

  test('pré-busca baixa só o que falta e para sem rede', () async {
    var calls = 0;
    final repo = ChurchRepository(db, client: MockClient((_) async {
      calls++;
      return http.Response.bytes(utf8.encode(sample), 200);
    }));
    await repo.liturgy(day); // 1 chamada, hoje já em cache
    await repo.prefetch(day, days: 3);
    expect(calls, 4); // hoje já estava; +3 dias
    await repo.prefetch(day, days: 3);
    expect(calls, 4);

    var offlineCalls = 0;
    final off = ChurchRepository(db, client: MockClient((_) async {
      offlineCalls++;
      throw const SocketException('off');
    }));
    await off.prefetch(DateTime(2027, 1, 1), days: 10);
    expect(offlineCalls, 1); // para na primeira falha
  });

  test('anotações: criar, marcar, listar por tipo e apagar', () async {
    final repo = ChurchRepository(db);
    await repo.addNote('intention', '  Pela minha família ', day);
    await repo.addNote('intention', '   ', day); // vazio é ignorado
    await repo.addNote('diary', 'Dia bom', day);
    final intentions = await repo.watchNotes('intention').first;
    expect(intentions.length, 1);
    expect(intentions.single.content, 'Pela minha família');
    expect(intentions.single.day, '2026-12-09');
    await repo.toggleDone(intentions.single.id, true);
    expect((await repo.watchNotes('intention').first).single.doneAt, isNotNull);
    await repo.toggleDone(intentions.single.id, false);
    expect((await repo.watchNotes('intention').first).single.doneAt, isNull);
    await repo.deleteNote(intentions.single.id);
    expect(await repo.watchNotes('intention').first, isEmpty);
    expect((await repo.watchNotes('diary').first).length, 1);
  });
}

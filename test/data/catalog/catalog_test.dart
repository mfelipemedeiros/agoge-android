import 'dart:convert';
import 'dart:io';

import 'package:agoge/core/db/app_database.dart';
import 'package:agoge/data/exercise_catalog/exercise_catalog_sync.dart';
import 'package:agoge/data/exercise_catalog/exercise_image_store.dart';
import 'package:agoge/data/exercise_catalog/image_fallback_resolver.dart';
import 'package:agoge/data/exercise_catalog/wger_client.dart';
import 'package:agoge/data/exercise_catalog/wger_mapper.dart';
import 'package:agoge/data/seed/seed_service.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, dynamic> wger(int id,
        {String? pt, String? en, String category = 'Chest',
        List<String> muscles = const ['Pectoralis major'],
        List<String> equipment = const ['Barbell'],
        List<String> images = const []}) =>
    {
      'id': id,
      'category': {'id': 1, 'name': category},
      'muscles': [for (final m in muscles) {'name': m, 'name_en': ''}],
      'muscles_secondary': [
        {'name': 'Triceps brachii', 'name_en': 'Triceps'}
      ],
      'equipment': [for (final e in equipment) {'name': e}],
      'images': [
        for (var i = 0; i < images.length; i++)
          {'image': images[i], 'is_main': i == 1}
      ],
      'translations': [
        if (en != null)
          {'language': 2, 'name': en, 'description': '<p>Do <b>it</b> &amp; rest.</p>'},
        if (pt != null)
          {'language': 7, 'name': pt, 'description': '<ol><li>Passo 1</li><li>Passo 2</li></ol>'},
      ],
    };

void main() {
  group('mapWgerExercise', () {
    test('prefere pt, guarda nameEn, mapeia músculo/equipamento/imagens', () {
      final c = mapWgerExercise(wger(1,
          pt: 'Supino', en: 'Bench Press', images: ['http://a/1.jpg', 'http://a/2.jpg']))!;
      expect(c.name, 'Supino');
      expect(c.nameEn, 'Bench Press');
      expect(c.muscleGroup, 'peito');
      expect(c.secondaryMuscles, ['triceps']);
      expect(c.equipment, 'barra');
      expect(c.instructions, 'Passo 1\nPasso 2');
      expect(c.imageUrls.first, 'http://a/2.jpg'); // is_main primeiro
    });

    test('cai para en, usa categoria sem músculos e corpo sem equipamento', () {
      final c = mapWgerExercise(
          wger(2, en: 'Plank', category: 'Abs', muscles: [], equipment: []))!;
      expect(c.name, 'Plank');
      expect(c.muscleGroup, 'abdomen');
      expect(c.equipment, 'corpo');
      expect(c.instructions, 'Do it & rest.');
    });

    test('sem tradução pt/en retorna null', () {
      expect(mapWgerExercise(wger(3)), isNull);
    });
  });

  group('WgerClient', () {
    test('segue paginação e faz retry em 429', () async {
      var calls = 0;
      final mock = MockClient((req) async {
        calls++;
        if (calls == 1) return http.Response('', 429);
        if (!req.url.queryParameters.containsKey('offset')) {
          return http.Response(
              jsonEncode({'next': 'https://x/api?offset=1', 'results': [wger(1, en: 'A')]}), 200);
        }
        return http.Response(jsonEncode({'next': null, 'results': [wger(2, en: 'B')]}), 200);
      });
      final client = WgerClient(
          client: mock, retryDelay: Duration.zero, pageDelay: Duration.zero);
      final pages = await client.fetchPages().toList();
      expect(pages.length, 2);
      expect(calls, 3);
    });

    test('erro persistente lança CatalogException', () {
      final client = WgerClient(
          client: MockClient((_) async => http.Response('', 500)),
          maxRetries: 1, retryDelay: Duration.zero, pageDelay: Duration.zero);
      expect(client.fetchPages().toList(), throwsA(isA<CatalogException>()));
    });
  });

  group('ExerciseCatalogSync', () {
    late AppDatabase db;
    var now = DateTime.utc(2026, 11, 12);

    WgerClient clientWith(List<Map<String, dynamic>> items) => WgerClient(
        client: MockClient((_) async =>
            http.Response(jsonEncode({'next': null, 'results': items}), 200)),
        pageDelay: Duration.zero);

    setUp(() => db = AppDatabase(NativeDatabase.memory()));
    tearDown(() => db.close());

    test('insere, é idempotente e respeita o intervalo mínimo', () async {
      final items = [wger(1, pt: 'Supino', en: 'Bench Press'), wger(2, en: 'Plank', category: 'Abs', muscles: []), wger(3)];
      final sync = ExerciseCatalogSync(db, clientWith(items), now: () => now);

      final r1 = await sync.sync();
      expect((r1.inserted, r1.updated, r1.skipped, r1.ranSync), (2, 0, 1, true));

      final r2 = await sync.sync(); // recente -> pula
      expect(r2.ranSync, isFalse);

      now = now.add(const Duration(days: 8));
      final r3 = await sync.sync();
      expect((r3.inserted, r3.updated), (0, 2));
      expect((await db.select(db.exercises).get()).length, 2);
    });

    test('adota exercício do seed (por nome em inglês) sem duplicar nem renomear', () async {
      final seed = SeedService(db, loader: (p) => File(p).readAsString());
      await seed.seedExercises();
      final before = (await db.select(db.exercises).get()).length;

      final sync = ExerciseCatalogSync(
          db, clientWith([wger(10, en: 'Bench Press')]), now: () => now);
      final r = await sync.sync(force: true);
      expect((r.inserted, r.updated), (0, 1));
      final all = await db.select(db.exercises).get();
      expect(all.length, before);
      final adopted = all.firstWhere((e) => e.wgerId == 10);
      expect(adopted.name, 'Supino reto com barra');

      // re-sync mantém o nome do seed
      await sync.sync(force: true);
      expect((await db.select(db.exercises).get()).firstWhere((e) => e.wgerId == 10).name,
          'Supino reto com barra');
    });

    test('nomes do wger que equivalem a exercícios do seed são adotados (sem duplicata)', () async {
      final seed = SeedService(db, loader: (p) => File(p).readAsString());
      await seed.seedExercises();
      final before = (await db.select(db.exercises).get()).length;
      const wgerNames = [
        'Bench Press',
        'Wide-grip Pulldown',
        'Triceps Pushdown',
        'Skullcrusher SZ-bar',
        'Dips Between Two Benches',
        'Stiff-legged Deadlifts',
        'Leg Curls (laying)',
      ];
      final sync = ExerciseCatalogSync(
          db,
          clientWith([for (var i = 0; i < wgerNames.length; i++) wger(100 + i, en: wgerNames[i])]),
          now: () => now);
      final r = await sync.sync(force: true);
      expect((r.inserted, r.updated), (0, wgerNames.length));
      expect((await db.select(db.exercises).get()).length, before);
    });

    test('não toca exercícios personalizados', () async {
      await db.into(db.exercises).insert(ExercisesCompanion.insert(
          name: 'Plank', nameNormalized: 'plank', muscleGroup: 'abdomen',
          isCustom: const Value(true)));
      final sync = ExerciseCatalogSync(db, clientWith([wger(2, en: 'Plank', category: 'Abs', muscles: [])]));
      final r = await sync.sync(force: true);
      expect(r.inserted, 1);
      expect((await db.select(db.exercises).get()).length, 2);
    });
  });

  group('ImageFallbackResolver', () {
    late AppDatabase db;
    setUp(() => db = AppDatabase(NativeDatabase.memory()));
    tearDown(() => db.close());

    final index = jsonEncode([
      {'name': 'Barbell Bench Press - Medium Grip', 'primaryMuscles': ['chest'], 'images': ['a/0.jpg', 'a/1.jpg']},
      {'name': 'Plank', 'primaryMuscles': ['abdominals'], 'images': ['p/0.jpg']},
      {'name': 'Bench Press', 'primaryMuscles': ['triceps'], 'images': ['t/0.jpg']},
    ]);

    test('match exige nome parecido e mesmo grupo muscular', () async {
      final r = ImageFallbackResolver(db, threshold: 0.5);
      final idx = ImageFallbackResolver.parseIndex(index, 'B/');
      expect(r.match(idx, ['Plank'], 'abdomen')?.images, ['B/p/0.jpg']);
      expect(r.match(idx, ['Barbell Bench Press'], 'peito')?.images.length, 2);
      expect(r.match(idx, ['Plank'], 'peito'), isNull); // músculo errado
      expect(r.match(idx, ['Leg Press'], 'quadriceps'), isNull);
    });

    test('fillMissingImages só preenche quem não tem imagem', () async {
      await db.into(db.exercises).insert(ExercisesCompanion.insert(
          name: 'Prancha', nameEn: const Value('Plank'), nameNormalized: 'prancha', muscleGroup: 'abdomen'));
      await db.into(db.exercises).insert(ExercisesCompanion.insert(
          name: 'Prancha 2', nameEn: const Value('Plank'), nameNormalized: 'prancha 2',
          muscleGroup: 'abdomen', imagePaths: const Value('["keep.jpg"]')));
      final r = ImageFallbackResolver(db,
          client: MockClient((_) async => http.Response(index, 200)));
      expect(await r.fillMissingImages(), 1);
      final rows = await db.select(db.exercises).get();
      expect(rows.firstWhere((e) => e.name == 'Prancha').imagePaths, contains('p/0.jpg'));
      expect(rows.firstWhere((e) => e.name == 'Prancha 2').imagePaths, '["keep.jpg"]');
    });
  });

  test('ExerciseImageStore baixa, troca URL por caminho local e mantém falhas', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final dir = await Directory.systemTemp.createTemp('agoge_img');
    addTearDown(() => dir.delete(recursive: true));
    await db.into(db.exercises).insert(ExercisesCompanion.insert(
        name: 'X', nameNormalized: 'x', muscleGroup: 'peito',
        imagePaths: const Value('["https://h/ok.webp","https://h/fail.jpg"]')));
    final store = ExerciseImageStore(db, dir, delay: Duration.zero,
        client: MockClient((req) async => req.url.path.contains('fail')
            ? http.Response('', 404)
            : http.Response('img', 200)));
    expect(await store.downloadPending(), 1);
    final paths = (jsonDecode((await db.select(db.exercises).getSingle()).imagePaths) as List).cast<String>();
    expect(File(paths[0]).existsSync(), isTrue);
    expect(paths[1], 'https://h/fail.jpg');
  });
}

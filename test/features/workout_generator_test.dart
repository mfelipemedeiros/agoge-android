import 'dart:convert';
import 'dart:io';

import 'package:agoge/core/text_utils.dart';
import 'package:agoge/features/templates/domain/workout_generator.dart';
import 'package:flutter_test/flutter_test.dart';

List<GeneratorExercise> _seedCatalog() {
  final raw = jsonDecode(File('assets/seed/exercises.json').readAsStringSync()) as List;
  return [
    for (final e in raw)
      GeneratorExercise(
        id: e['key'] as String,
        name: e['name'] as String,
        nameEn: e['nameEn'] as String?,
        muscleGroup: e['muscle'] as String,
        equipment: e['equipment'] as String,
        hasImages: true,
      )
  ];
}

GeneratorInput _input({
  String goal = 'hipertrofia',
  String level = 'intermediario',
  int days = 3,
  int minutes = 60,
  Set<String> equipment = const {'academia'},
  Set<String> limitations = const {},
  List<GeneratorExercise>? catalog,
}) {
  final cat = catalog ?? _seedCatalog();
  return GeneratorInput(
    goal: goal, level: level, daysPerWeek: days, minutesPerSession: minutes,
    equipment: equipment, limitations: limitations, catalog: cat,
    preferredNames: {for (final e in cat) normalizeText(e.name)},
  );
}

void main() {
  const gen = WorkoutGenerator();

  test('divisão por dias/semana e nível', () {
    expect(gen.generate(_input(days: 2)).days.map((d) => d.name), ['Full Body A', 'Full Body B']);
    expect(gen.generate(_input(days: 3, level: 'iniciante')).days.length, 3);
    expect(gen.generate(_input(days: 3, level: 'iniciante')).name, startsWith('Full Body 3x'));
    expect(gen.generate(_input(days: 3)).name, startsWith('ABC'));
    expect(gen.generate(_input(days: 4)).days.length, 4);
    expect(gen.generate(_input(days: 5)).days.length, 5);
    expect(gen.generate(_input(days: 6)).name, startsWith('Push Pull Legs'));
    expect(gen.generate(_input(days: 6)).days.map((d) => d.name), ['Push', 'Pull', 'Legs']);
  });

  test('é determinístico; variant muda as escolhas', () {
    final a = gen.generate(_input());
    final b = gen.generate(_input());
    List<String> ids(p) => [for (final d in p.days) for (final e in d.exercises) e.exerciseId];
    expect(ids(a), ids(b));
    expect(ids(gen.generate(_input(), variant: 1)), isNot(ids(a)));
  });

  test('sem exercícios repetidos no mesmo dia e nada vazio', () {
    for (final days in [2, 3, 4, 5, 6]) {
      for (final d in gen.generate(_input(days: days)).days) {
        final ids = d.exercises.map((e) => e.exerciseId).toList();
        expect(ids.toSet().length, ids.length, reason: d.name);
        expect(ids.length, greaterThanOrEqualTo(3), reason: d.name);
      }
    }
  });

  test('quantidade de exercícios cresce com o tempo disponível', () {
    int n(int min) => gen.generate(_input(minutes: min, days: 4)).days.first.exercises.length;
    expect(n(30), lessThan(n(90)));
    expect(n(30), greaterThanOrEqualTo(3));
  });

  test('respeita equipamento: só corpo quando nada selecionado', () {
    final p = gen.generate(_input(equipment: {}));
    final cat = {for (final e in _seedCatalog()) e.id: e};
    for (final d in p.days) {
      for (final e in d.exercises) {
        expect(cat[e.exerciseId]!.equipment, 'corpo');
      }
    }
  });

  test('equipamento selecionado libera apenas o que foi marcado', () {
    final p = gen.generate(_input(equipment: {'halteres'}, days: 4));
    final cat = {for (final e in _seedCatalog()) e.id: e};
    for (final d in p.days) {
      for (final e in d.exercises) {
        expect({'halteres', 'corpo'}, contains(cat[e.exerciseId]!.equipment));
      }
    }
  });

  test('limitações evitam exercícios sensíveis', () {
    // Varre variantes: sem limitação o termo aparece; com limitação nunca.
    String names(Set<String> l) => [
          for (var v = 0; v < 6; v++)
            for (final d in gen.generate(_input(days: 4, limitations: l), variant: v).days)
              for (final e in d.exercises) normalizeText(e.name)
        ].join('|');
    expect(names({}), contains('agachamento'));
    expect(names({}), contains('stiff'));
    expect(names({}), contains('desenvolvimento'));
    expect(names({'joelho'}), isNot(contains('agachamento')));
    expect(names({'joelho'}), isNot(contains('leg press')));
    expect(names({'lombar'}), isNot(contains('stiff')));
    expect(names({'ombro'}), isNot(contains('desenvolvimento')));
  });

  test('parâmetros por objetivo e nível', () {
    final forca = gen.generate(_input(goal: 'forca')).days.first.exercises.first;
    expect((forca.sets, forca.repsMin, forca.repsMax, forca.restSeconds), (4, 4, 6, 150));
    final emag = gen.generate(_input(goal: 'emagrecimento')).days.first.exercises.first;
    expect((emag.repsMin, emag.repsMax), (12, 15));
    final base = gen.generate(_input()).days.first.exercises.first.sets;
    final adv = gen.generate(_input(level: 'avancado')).days.first.exercises.first.sets;
    expect(adv, base + 1);
    final legs = gen.generate(_input()).days.last.exercises.last; // abdômen/panturrilha
    expect(legs.repsMax, 20);
  });

  test('catálogo sem opção para um grupo não quebra', () {
    final onlyChest =
        _seedCatalog().where((e) => e.muscleGroup == 'peito').toList();
    final p = gen.generate(_input(catalog: onlyChest));
    expect(p.days, isNotEmpty);
    expect(p.days.every((d) => d.exercises.every((e) => e.muscleGroup == 'peito')), isTrue);
  });
}

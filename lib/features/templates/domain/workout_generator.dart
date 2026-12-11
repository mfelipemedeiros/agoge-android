import '../../../core/text_utils.dart';
import '../../onboarding/domain/profile_options.dart';
import 'generated_plan.dart';

/// Exercício do catálogo, como o gerador o enxerga (sem depender do Drift).
class GeneratorExercise {
  const GeneratorExercise({
    required this.id,
    required this.name,
    required this.nameEn,
    required this.muscleGroup,
    required this.equipment,
    this.hasImages = false,
  });

  final String id, name, muscleGroup, equipment;
  final String? nameEn;
  final bool hasImages;
}

class GeneratorInput {
  const GeneratorInput({
    required this.goal,
    required this.level,
    required this.daysPerWeek,
    required this.minutesPerSession,
    required this.equipment,
    required this.limitations,
    required this.catalog,
    this.preferredNames = const {},
  });

  final String goal, level;
  final int daysPerWeek, minutesPerSession;

  /// Chaves de [ProfileOptions.equipment].
  final Set<String> equipment;

  /// Chaves de [ProfileOptions.limitations].
  final Set<String> limitations;
  final List<GeneratorExercise> catalog;

  /// Nomes normalizados dos exercícios curados (têm prioridade na escolha).
  final Set<String> preferredNames;
}

/// Palavras (no nome normalizado, pt ou en) dos exercícios a evitar por
/// limitação. Heurística de conforto, não orientação médica.
const _avoidKeywords = {
  'joelho': ['agachamento', 'afundo', 'leg press', 'extensora', 'squat', 'lunge', 'jump', 'pistol'],
  'ombro': ['desenvolvimento', 'overhead', 'military', 'upright', 'arnold', 'shoulder press', 'dip', 'mergulho', 'behind'],
  'lombar': ['stiff', 'deadlift', 'terra', 'remada curvada', 'bent over', 'good morning', 'agachamento livre', 'full squat', 'hyperextension'],
  'punho_cotovelo': ['testa', 'skull', 'close grip', 'rosca', 'curl'],
};

class _DaySpec {
  const _DaySpec(this.name, this.slots);
  final String name;
  final List<String> slots; // grupos musculares por prioridade
}

class _Split {
  const _Split(this.name, this.days, {this.rotate = false});
  final String name;
  final List<_DaySpec> days;

  /// Full Body: dias repetem a divisão, variando grupos e exercícios.
  final bool rotate;
}

const _fullBodySlots = ['quadriceps', 'peito', 'costas', 'ombros', 'posterior', 'biceps', 'triceps', 'abdomen'];

const _push = _DaySpec('Push', ['peito', 'peito', 'ombros', 'ombros', 'triceps', 'triceps']);
const _pull = _DaySpec('Pull', ['costas', 'costas', 'costas', 'biceps', 'biceps', 'abdomen']);
const _legs = _DaySpec('Legs', ['quadriceps', 'posterior', 'quadriceps', 'gluteos', 'posterior', 'panturrilha', 'abdomen']);

const _bigGroups = {'quadriceps', 'posterior', 'peito', 'costas', 'gluteos'};
const _highRepGroups = {'panturrilha', 'abdomen'};

/// Gerador determinístico de treino: mesmo input + mesma `variant` = mesmo
/// resultado. `variant` troca as escolhas (botão "gerar outro").
class WorkoutGenerator {
  const WorkoutGenerator();

  GeneratedPlan generate(GeneratorInput input, {int variant = 0}) {
    final split = _splitFor(input);
    final params = _Params.of(input.goal, input.level);
    final allowed = _allowedCatalog(input);

    final days = <GeneratedDay>[];
    for (var d = 0; d < split.days.length; d++) {
      final spec = split.days[d];
      var slots = spec.slots;
      if (split.rotate && d > 0) {
        final r = (d * 3) % slots.length;
        slots = [...slots.sublist(r), ...slots.sublist(0, r)];
      }
      final count = _exerciseCount(input.minutesPerSession, params, slots.length);
      final chosen = <GeneratorExercise>[];
      for (final group in slots.take(count)) {
        final pick = _pick(allowed, group, chosen, input.preferredNames, d + variant);
        if (pick != null) chosen.add(pick);
      }
      days.add(GeneratedDay(
        name: split.rotate
            ? 'Full Body ${String.fromCharCode(65 + d)}'
            : spec.name,
        exercises: [
          for (var i = 0; i < chosen.length; i++) params.build(chosen[i], i),
        ],
      ));
    }

    final goalLabel = ProfileOptions.goals[input.goal] ?? input.goal;
    return GeneratedPlan(
      name: '${split.name} — $goalLabel',
      description:
          '${input.daysPerWeek} dias/semana, ~${input.minutesPerSession} min por treino.',
      days: days,
    );
  }

  // ---- divisão -----------------------------------------------------------

  _Split _splitFor(GeneratorInput i) {
    final n = i.daysPerWeek;
    if (n <= 2 || (n == 3 && i.level == 'iniciante')) {
      final count = n.clamp(1, 3);
      return _Split(
        'Full Body ${count}x',
        [for (var d = 0; d < count; d++) const _DaySpec('Full Body', _fullBodySlots)],
        rotate: true,
      );
    }
    switch (n) {
      case 3:
        return const _Split('ABC', [
          _DaySpec('A — Peito, ombro e tríceps', ['peito', 'peito', 'ombros', 'ombros', 'triceps', 'triceps']),
          _DaySpec('B — Costas e bíceps', ['costas', 'costas', 'costas', 'biceps', 'biceps', 'abdomen']),
          _DaySpec('C — Pernas', ['quadriceps', 'posterior', 'quadriceps', 'gluteos', 'posterior', 'panturrilha', 'abdomen']),
        ]);
      case 4:
        return const _Split('ABCD', [
          _DaySpec('A — Peito e tríceps', ['peito', 'peito', 'peito', 'triceps', 'triceps', 'triceps']),
          _DaySpec('B — Costas e bíceps', ['costas', 'costas', 'costas', 'biceps', 'biceps', 'abdomen']),
          _DaySpec('C — Pernas', ['quadriceps', 'posterior', 'quadriceps', 'gluteos', 'posterior', 'panturrilha', 'abdomen']),
          _DaySpec('D — Ombros e abdômen', ['ombros', 'ombros', 'ombros', 'abdomen', 'abdomen', 'panturrilha']),
        ]);
      case 5:
        return const _Split('ABCDE', [
          _DaySpec('A — Peito', ['peito', 'peito', 'peito', 'triceps', 'abdomen']),
          _DaySpec('B — Costas', ['costas', 'costas', 'costas', 'biceps', 'abdomen']),
          _DaySpec('C — Pernas', ['quadriceps', 'posterior', 'quadriceps', 'gluteos', 'posterior', 'panturrilha']),
          _DaySpec('D — Ombros', ['ombros', 'ombros', 'ombros', 'abdomen', 'panturrilha']),
          _DaySpec('E — Braços', ['biceps', 'triceps', 'biceps', 'triceps', 'biceps', 'triceps']),
        ]);
      default:
        return const _Split('Push Pull Legs', [_push, _pull, _legs]);
    }
  }

  /// ~0,9 do tempo disponível dividido pelo tempo médio de um exercício.
  int _exerciseCount(int minutes, _Params p, int maxSlots) {
    final perExercise = p.sets * (0.75 + p.restMain / 60);
    return (minutes * 0.9 / perExercise).round().clamp(3, maxSlots);
  }

  // ---- seleção -----------------------------------------------------------

  List<GeneratorExercise> _allowedCatalog(GeneratorInput i) {
    final equipment = i.equipment.contains('academia')
        ? null
        : {...i.equipment, 'corpo'};
    final avoid = [
      for (final l in i.limitations) ...?_avoidKeywords[l],
    ];
    return [
      for (final e in i.catalog)
        if ((equipment == null || equipment.contains(e.equipment)) &&
            !_matchesAny(e, avoid))
          e
    ];
  }

  bool _matchesAny(GeneratorExercise e, List<String> keywords) {
    if (keywords.isEmpty) return false;
    final text = '${normalizeText(e.name)} ${normalizeText(e.nameEn ?? '')}';
    return keywords.any(text.contains);
  }

  GeneratorExercise? _pick(
    List<GeneratorExercise> allowed,
    String group,
    List<GeneratorExercise> chosen,
    Set<String> preferred,
    int offset,
  ) {
    final taken = {for (final c in chosen) c.id};
    final candidates = [
      for (final e in allowed)
        if (e.muscleGroup == group && !taken.contains(e.id)) e
    ]..sort((a, b) {
        int rank(GeneratorExercise e) =>
            (preferred.contains(normalizeText(e.name)) ? 0 : 2) + (e.hasImages ? 0 : 1);
        final r = rank(a).compareTo(rank(b));
        return r != 0 ? r : a.name.compareTo(b.name);
      });
    if (candidates.isEmpty) return null;
    final prefCount =
        candidates.where((e) => preferred.contains(normalizeText(e.name))).length;
    final k = candidates.length < (prefCount > 4 ? prefCount : 4)
        ? candidates.length
        : (prefCount > 4 ? prefCount : 4);
    return candidates[offset % k];
  }
}

class _Params {
  _Params(this.sets, this.repsMin, this.repsMax, this.restMain, this.restAccessory,
      {this.bonusFirstSet = false});

  final int sets, repsMin, repsMax, restMain, restAccessory;
  final bool bonusFirstSet;

  factory _Params.of(String goal, String level) {
    var p = switch (goal) {
      'forca' => _Params(4, 4, 6, 150, 90),
      'emagrecimento' => _Params(3, 12, 15, 45, 45),
      'saude' => _Params(3, 10, 15, 60, 60),
      _ => _Params(3, 8, 12, 90, 60),
    };
    if (level == 'avancado') {
      p = _Params(p.sets, p.repsMin, p.repsMax, p.restMain, p.restAccessory,
          bonusFirstSet: true);
    }
    return p;
  }

  GeneratedExercise build(GeneratorExercise e, int index) {
    final high = _highRepGroups.contains(e.muscleGroup);
    final compound = index < 2 && _bigGroups.contains(e.muscleGroup);
    return GeneratedExercise(
      exerciseId: e.id,
      name: e.name,
      muscleGroup: e.muscleGroup,
      sets: sets + (bonusFirstSet && index == 0 ? 1 : 0),
      repsMin: high ? 12 : repsMin,
      repsMax: high ? 20 : repsMax,
      restSeconds: compound ? restMain : restAccessory,
    );
  }
}

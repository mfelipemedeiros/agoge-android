import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

const _uuid = Uuid();

/// Novo UUID v4 (público: o código gerado do Drift precisa enxergá-lo).
String newId() => _uuid.v4();

/// Base: UUID + updatedAt + deletedAt (preparo para sync, ADR-003).
mixin SyncColumns on Table {
  TextColumn get id => text().clientDefault(newId)();
  DateTimeColumn get updatedAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Perfil do usuário (resultado do questionário). Linha única.
class Profiles extends Table with SyncColumns {
  TextColumn get name => text().withDefault(const Constant(''))();
  TextColumn get goal => text()(); // hipertrofia | forca | emagrecimento | saude
  TextColumn get level => text()(); // iniciante | intermediario | avancado
  IntColumn get daysPerWeek => integer()();
  IntColumn get minutesPerSession => integer()();
  TextColumn get equipment => text()(); // JSON: lista de equipamentos
  TextColumn get limitations => text().withDefault(const Constant(''))();
  BoolColumn get onboarded => boolean().withDefault(const Constant(false))();
}

/// Catálogo de exercícios (wger / personalizados).
class Exercises extends Table with SyncColumns {
  IntColumn get wgerId => integer().nullable()();
  TextColumn get name => text()();
  TextColumn get nameEn => text().nullable()(); // nome em inglês (match de imagens)
  TextColumn get nameNormalized => text()(); // busca e match de imagens
  TextColumn get muscleGroup => text()();
  TextColumn get secondaryMuscles => text().withDefault(const Constant('[]'))();
  TextColumn get equipment => text().withDefault(const Constant('corpo'))();
  TextColumn get instructions => text().withDefault(const Constant(''))();
  TextColumn get imagePaths => text().withDefault(const Constant('[]'))(); // JSON
  BoolColumn get isCustom => boolean().withDefault(const Constant(false))();
}

/// Plano de treino (ex.: "ABC Hipertrofia"). Pode vir de template.
class WorkoutPlans extends Table with SyncColumns {
  TextColumn get name => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get templateKey => text().nullable()(); // origem em assets
  BoolColumn get isActive => boolean().withDefault(const Constant(false))();
}

/// Dia/divisão do plano (A, B, C...).
class PlanDays extends Table with SyncColumns {
  TextColumn get planId => text().references(WorkoutPlans, #id)();
  TextColumn get name => text()();
  IntColumn get position => integer()();
  IntColumn get weekday => integer().nullable()(); // 1=seg ... 7=dom
}

/// Exercício dentro de um dia do plano.
class PlanExercises extends Table with SyncColumns {
  TextColumn get dayId => text().references(PlanDays, #id)();
  TextColumn get exerciseId => text().references(Exercises, #id)();
  IntColumn get position => integer()();
  IntColumn get sets => integer().withDefault(const Constant(3))();
  IntColumn get repsMin => integer().withDefault(const Constant(8))();
  IntColumn get repsMax => integer().withDefault(const Constant(12))();
  RealColumn get targetWeightKg => real().nullable()();
  IntColumn get restSeconds => integer().withDefault(const Constant(90))();
  TextColumn get notes => text().withDefault(const Constant(''))();
}

/// Sessão de treino executada.
class WorkoutSessions extends Table with SyncColumns {
  TextColumn get planId => text().nullable().references(WorkoutPlans, #id)();
  TextColumn get dayId => text().nullable().references(PlanDays, #id)();
  DateTimeColumn get startedAt => dateTime()();
  DateTimeColumn get finishedAt => dateTime().nullable()();
  IntColumn get xpEarned => integer().withDefault(const Constant(0))();
  TextColumn get notes => text().withDefault(const Constant(''))();
}

/// Série realizada em uma sessão.
class SessionSets extends Table with SyncColumns {
  TextColumn get sessionId => text().references(WorkoutSessions, #id)();
  TextColumn get exerciseId => text().references(Exercises, #id)();
  IntColumn get setIndex => integer()();
  IntColumn get reps => integer()();
  RealColumn get weightKg => real().withDefault(const Constant(0))();
  BoolColumn get isPersonalRecord =>
      boolean().withDefault(const Constant(false))();
  DateTimeColumn get completedAt => dateTime()();
}

/// Estado de gamificação. Linha única.
class GamificationStates extends Table with SyncColumns {
  IntColumn get totalXp => integer().withDefault(const Constant(0))();
  IntColumn get currentStreakWeeks => integer().withDefault(const Constant(0))();
  IntColumn get bestStreakWeeks => integer().withDefault(const Constant(0))();
  DateTimeColumn get lastWorkoutAt => dateTime().nullable()();
}

/// Conquistas desbloqueadas.
class UnlockedAchievements extends Table with SyncColumns {
  TextColumn get achievementKey => text()();
  DateTimeColumn get unlockedAt => dateTime()();
}

/// Configurações locais chave/valor (ex.: data do último sync do catálogo).
class AppSettings extends Table with SyncColumns {
  TextColumn get key => text().unique()();
  TextColumn get value => text()();
}

// ---------------------------------------------------------------------------
// Núcleo de rotina (schema v3, ADR-014): áreas, tarefas, hábitos, blocos do dia.
// ---------------------------------------------------------------------------

/// Área da vida (treino, trabalho, estudos, igreja). O `id` é determinístico
/// (`area_<key>`) para que linhas criadas em aparelhos diferentes coincidam no sync.
class Areas extends Table with SyncColumns {
  TextColumn get key => text().unique()(); // treino | trabalho | estudos | igreja
  TextColumn get name => text()();
  IntColumn get position => integer()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
}

/// Tarefa avulsa de uma área.
class Tasks extends Table with SyncColumns {
  TextColumn get areaId => text().references(Areas, #id)();
  TextColumn get projectId => text().nullable().references(Projects, #id)();
  TextColumn get title => text()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  DateTimeColumn get dueDate => dateTime().nullable()(); // só a data (local, 00:00)
  IntColumn get priority => integer().withDefault(const Constant(0))(); // 0 normal, 1 alta
  DateTimeColumn get completedAt => dateTime().nullable()();
}

/// Hábito recorrente (ex.: rezar o terço, ler 10 páginas).
class Habits extends Table with SyncColumns {
  TextColumn get areaId => text().references(Areas, #id)();
  TextColumn get title => text()();
  TextColumn get templateKey => text().nullable()(); // origem em modelos prontos
  IntColumn get targetPerWeek => integer().withDefault(const Constant(7))();
  IntColumn get xp => integer().withDefault(const Constant(10))();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
}

/// Marcação de um hábito em um dia (no máximo uma por hábito/dia).
class HabitLogs extends Table with SyncColumns {
  TextColumn get habitId => text().references(Habits, #id)();
  DateTimeColumn get day => dateTime()(); // 00:00 local do dia marcado

  @override
  List<Set<Column>> get uniqueKeys => [
        {habitId, day},
      ];
}

/// Bloco da rotina diária ("Agora"/"Depois"). `weekday` nulo = todos os dias.
class DayBlocks extends Table with SyncColumns {
  TextColumn get areaId => text().references(Areas, #id)();
  TextColumn get title => text()();
  IntColumn get weekday => integer().nullable()(); // 1=seg ... 7=dom
  IntColumn get startMinute => integer()(); // minutos desde 00:00
  IntColumn get endMinute => integer()();
  TextColumn get kind => text().withDefault(const Constant('foco'))(); // foco|treino|oracao|descanso|dormir
  TextColumn get action => text().nullable()(); // rota de destino do botão principal
  // Dias da semana "1,2,3,4,5" (v6). Se preenchido, vale no lugar de `weekday`.
  TextColumn get weekdays => text().nullable()();
  // Bloqueio durante o bloco (v6): null | distracoes | tudo (ADR-024).
  TextColumn get lock => text().nullable()();
}

/// Evento de atividade que gera XP (sessão de treino, tarefa, hábito...).
/// `refId` evita XP duplicado para a mesma origem (ex.: `session:<id>`).
class ActivityEvents extends Table with SyncColumns {
  TextColumn get areaId => text().references(Areas, #id)();
  TextColumn get kind => text()(); // workout | task | habit | focus | study
  IntColumn get xp => integer()();
  DateTimeColumn get occurredAt => dateTime()();
  TextColumn get refId => text().nullable()();

  @override
  List<Set<Column>> get uniqueKeys => [
        {kind, refId},
      ];
}

/// Captura rápida: anotação solta para triar depois.
class InboxItems extends Table with SyncColumns {
  TextColumn get content => text()();
  DateTimeColumn get processedAt => dateTime().nullable()();
}

/// Anotações da área Igreja: intenções de oração, diário espiritual, agenda paroquial.
class ChurchNotes extends Table with SyncColumns {
  TextColumn get kind => text()(); // intention | diary | parish | confession
  TextColumn get content => text()();
  TextColumn get day => text()(); // yyyy-MM-dd
  DateTimeColumn get doneAt => dateTime().nullable()(); // intenção atendida/concluída
}

/// Cache da liturgia do dia (JSON da API) por data.
class LiturgyCache extends Table {
  TextColumn get day => text()(); // yyyy-MM-dd
  TextColumn get json => text()();
  DateTimeColumn get fetchedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {day};
}

/// Projeto de trabalho (agrupa tarefas).
class Projects extends Table with SyncColumns {
  TextColumn get areaId => text().references(Areas, #id)();
  TextColumn get name => text()();
  DateTimeColumn get archivedAt => dateTime().nullable()();
}

/// Matéria de estudo, com meta semanal em minutos.
class Subjects extends Table with SyncColumns {
  TextColumn get name => text()();
  IntColumn get weeklyGoalMinutes => integer().withDefault(const Constant(180))();
}

/// Sessão de foco (trabalho) ou estudo (matéria), em minutos.
class FocusSessions extends Table with SyncColumns {
  TextColumn get areaId => text().references(Areas, #id)();
  TextColumn get subjectId => text().nullable().references(Subjects, #id)();
  TextColumn get taskId => text().nullable().references(Tasks, #id)();
  IntColumn get minutes => integer()();
  DateTimeColumn get startedAt => dateTime()();
}

/// Cartão de estudo com revisão espaçada.
class Flashcards extends Table with SyncColumns {
  TextColumn get subjectId => text().references(Subjects, #id)();
  TextColumn get front => text()();
  TextColumn get back => text()();
  RealColumn get ease => real().withDefault(const Constant(2.5))();
  IntColumn get intervalDays => integer().withDefault(const Constant(0))();
  IntColumn get repetitions => integer().withDefault(const Constant(0))();
  TextColumn get dueDay => text()(); // yyyy-MM-dd
}

/// Check-in diário (ADR-029): manhã (prioridades e intenção) e noite (exame curto,
/// humor, energia, ansiedade e caixa de preocupações). Fica só no aparelho.
class DailyCheckins extends Table with SyncColumns {
  TextColumn get day => text()(); // yyyy-MM-dd
  TextColumn get period => text()(); // manha | noite
  TextColumn get priorities => text().withDefault(const Constant('[]'))(); // JSON: até 3 textos
  TextColumn get intention => text().withDefault(const Constant(''))();
  TextColumn get wins => text().withDefault(const Constant(''))();
  TextColumn get falls => text().withDefault(const Constant(''))();
  TextColumn get gratitude => text().withDefault(const Constant(''))();
  TextColumn get worries => text().withDefault(const Constant(''))();
  IntColumn get mood => integer().nullable()(); // 1–5
  IntColumn get energy => integer().nullable()(); // 1–5
  IntColumn get anxiety => integer().nullable()(); // 1–5
}

/// Recuperação (ADR-028): início, recaídas e vitórias, por dia. Privado: fora do
/// backup e do sync, sem XP.
class RecoveryEvents extends Table with SyncColumns {
  TextColumn get day => text()(); // yyyy-MM-dd
  TextColumn get kind => text()(); // inicio | recaida | vitoria
}

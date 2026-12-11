import '../../../core/db/app_database.dart';

/// Bloco modelo (minutos desde 00:00).
class BlockTemplate {
  const BlockTemplate(this.areaKey, this.title, this.start, this.end, this.kind, {this.action});
  final String areaKey;
  final String title;
  final int start;
  final int end;
  final String kind;
  final String? action;
}

/// Rotina padrão de dia útil: ponto de partida editável.
const diaUtilTemplate = <BlockTemplate>[
  BlockTemplate(kAreaIgreja, 'Oração da manhã', 6 * 60, 6 * 60 + 30, 'oracao'),
  BlockTemplate(kAreaTrabalho, 'Trabalho focado', 8 * 60, 12 * 60, 'foco'),
  BlockTemplate(kAreaIgreja, 'Angelus', 12 * 60, 12 * 60 + 15, 'oracao'),
  BlockTemplate(kAreaTrabalho, 'Trabalho focado', 14 * 60, 17 * 60, 'foco'),
  BlockTemplate(kAreaTreino, 'Treino', 18 * 60, 19 * 60, 'treino', action: '/treinos'),
  BlockTemplate(kAreaEstudos, 'Estudos', 20 * 60, 21 * 60 + 30, 'foco'),
  BlockTemplate(kAreaIgreja, 'Terço e exame de consciência', 21 * 60 + 30, 22 * 60, 'oracao'),
  BlockTemplate(kAreaIgreja, 'Dormir', 22 * 60, 6 * 60, 'dormir'),
];

/// Hábito modelo.
class HabitTemplate {
  const HabitTemplate(this.key, this.areaKey, this.title, {this.targetPerWeek = 7, this.xp = 10});
  final String key;
  final String areaKey;
  final String title;
  final int targetPerWeek;
  final int xp;
}

const habitTemplates = <HabitTemplate>[
  HabitTemplate('oracao_manha', kAreaIgreja, 'Oração da manhã'),
  HabitTemplate('terco', kAreaIgreja, 'Rezar o terço'),
  HabitTemplate('evangelho', kAreaIgreja, 'Ler o Evangelho do dia'),
  HabitTemplate('missa', kAreaIgreja, 'Participar da missa', targetPerWeek: 1, xp: 30),
  HabitTemplate('confissao', kAreaIgreja, 'Confissão', targetPerWeek: 1, xp: 30),
  HabitTemplate('leitura', kAreaEstudos, 'Ler 20 minutos', targetPerWeek: 5),
  HabitTemplate('revisao', kAreaEstudos, 'Revisar o que estudou', targetPerWeek: 5),
  HabitTemplate('planejar_dia', kAreaTrabalho, 'Planejar o dia', targetPerWeek: 5),
  HabitTemplate('treinar', kAreaTreino, 'Treinar', targetPerWeek: 3, xp: 20),
  HabitTemplate('hobby', kAreaHobby, 'Tempo para o hobby', targetPerWeek: 3),
];

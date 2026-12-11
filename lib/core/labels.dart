/// Rótulos em PT-BR dos grupos musculares (chave persistida -> exibição).
const muscleLabels = {
  'peito': 'Peito',
  'costas': 'Costas',
  'ombros': 'Ombros',
  'biceps': 'Bíceps',
  'triceps': 'Tríceps',
  'quadriceps': 'Quadríceps',
  'posterior': 'Posterior de coxa',
  'gluteos': 'Glúteos',
  'panturrilha': 'Panturrilha',
  'abdomen': 'Abdômen',
  'cardio': 'Cardio',
  'outro': 'Outro',
};

String muscleLabel(String key) => muscleLabels[key] ?? key;

/// Equipamentos como gravados em `Exercises.equipment`.
const equipmentLabels = {
  'corpo': 'Peso corporal',
  'barra': 'Barra',
  'halteres': 'Halteres',
  'maquina': 'Máquina',
  'polia': 'Polia/cabo',
  'banco': 'Banco',
  'kettlebell': 'Kettlebell',
  'outro': 'Outro',
};

String equipmentLabel(String key) => equipmentLabels[key] ?? key;

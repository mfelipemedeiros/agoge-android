/// Opções do questionário (valor persistido -> rótulo em PT-BR).
class ProfileOptions {
  ProfileOptions._();

  static const goals = {
    'hipertrofia': 'Ganhar massa',
    'forca': 'Ganhar força',
    'emagrecimento': 'Emagrecer',
    'saude': 'Saúde e condicionamento',
  };

  static const levels = {
    'iniciante': 'Iniciante',
    'intermediario': 'Intermediário',
    'avancado': 'Avançado',
  };

  static const daysPerWeek = [2, 3, 4, 5, 6];
  static const minutesPerSession = [30, 45, 60, 90];

  /// 'academia' libera todos; 'corpo' (peso corporal) está sempre disponível.
  static const equipment = {
    'academia': 'Academia completa',
    'barra': 'Barras e anilhas',
    'halteres': 'Halteres',
    'maquina': 'Máquinas',
    'polia': 'Polia/cabo',
    'banco': 'Banco',
    'kettlebell': 'Kettlebell',
  };

  /// Limitações físicas -> o gerador evita exercícios sensíveis a elas.
  static const limitations = {
    'joelho': 'Joelho',
    'ombro': 'Ombro',
    'lombar': 'Lombar',
    'punho_cotovelo': 'Punho/cotovelo',
  };
}

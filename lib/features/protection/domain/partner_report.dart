/// Relatório semanal para o parceiro de responsabilidade. Só agregados:
/// nunca inclui o que foi bloqueado ou acessado (ADR-018).
String buildPartnerReport({
  required bool protectionOn,
  required bool accessibilityOn,
  required bool vpnOn,
  required bool adminOn,
  required bool tampered,
  required int focusMinutes,
  required int tasksDone,
}) {
  final services = [accessibilityOn, vpnOn, adminOn].where((x) => x).length;
  final b = StringBuffer('Relatório semanal do Agoge\n');
  b.writeln('Proteção: ${protectionOn ? 'ligada' : 'DESLIGADA'} ($services de 3 serviços ativos)');
  if (tampered) b.writeln('Atenção: algum serviço foi desligado fora do app.');
  b.writeln('Foco: $focusMinutes min · Tarefas concluídas: $tasksDone');
  return b.toString().trimRight();
}

const helpMessage = 'Estou com dificuldade hoje e queria conversar. Pode orar por mim?';
const disableRequestMessage =
    'Estou pedindo para desligar a proteção do Agoge. Pode conversar comigo antes?';

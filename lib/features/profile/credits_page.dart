import 'package:material_ui/material_ui.dart';

/// Atribuições exigidas pelas licenças das fontes de dados (ADR-004).
class CreditsPage extends StatelessWidget {
  const CreditsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Créditos')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Exercícios e imagens', style: t.titleMedium),
          const SizedBox(height: 8),
          const Text(
              'Parte do catálogo de exercícios (nomes, descrições, músculos e '
              'imagens) vem do projeto wger (https://wger.de), licenciado sob '
              'Creative Commons Attribution-ShareAlike 4.0 (CC-BY-SA 4.0). '
              'As imagens têm autoria dos colaboradores do wger; o conteúdo '
              'pode ter sido adaptado (tradução, formatação) neste app. '
              'Licença: https://creativecommons.org/licenses/by-sa/4.0/'),
          const SizedBox(height: 20),
          Text('Imagens complementares', style: t.titleMedium),
          const SizedBox(height: 8),
          const Text(
              'Algumas imagens vêm do free-exercise-db '
              '(https://github.com/yuhonas/free-exercise-db), de domínio '
              'público (Unlicense).'),
          const SizedBox(height: 20),
          Text('Aviso', style: t.titleMedium),
          const SizedBox(height: 8),
          const Text(
              'O Agoge não substitui orientação de um profissional de '
              'educação física ou de saúde. Em caso de dor ou lesão, procure '
              'um profissional.'),
        ],
      ),
    );
  }
}

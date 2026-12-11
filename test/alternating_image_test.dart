import 'package:agoge/features/exercise_library/exercise_image.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(String paths) => MaterialApp(
    home: Scaffold(
        body: AlternatingExerciseImage(
            imagePaths: paths, interval: const Duration(seconds: 1))));

void main() {
  testWidgets('alterna entre as imagens e para ao sair da tela', (tester) async {
    await tester.pumpWidget(_wrap('["/nao/existe/a.png","/nao/existe/b.png"]'));
    expect(find.byKey(const ValueKey('alt-0')), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('alt-1')), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('alt-0')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3)); // sem timer pendente
  });

  testWidgets('com uma só imagem não cria timer', (tester) async {
    await tester.pumpWidget(_wrap('["/nao/existe/a.png"]'));
    await tester.pump(const Duration(seconds: 5));
    expect(find.byKey(const ValueKey('alt-0')), findsOneWidget);
  });
}

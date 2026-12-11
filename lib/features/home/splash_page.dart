import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';

class SplashPage extends ConsumerWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(onboardedProvider);
    return Scaffold(
      body: Center(
        child: state.hasError
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline, size: 48),
                    const SizedBox(height: 12),
                    const Text('Não foi possível iniciar o app.',
                        textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () {
                        ref.invalidate(bootstrapProvider);
                        ref.invalidate(onboardedProvider);
                      },
                      child: const Text('Tentar novamente'),
                    ),
                  ],
                ),
              )
            : const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('AGOGE',
                      style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: 6)),
                  SizedBox(height: 24),
                  CircularProgressIndicator(),
                ],
              ),
      ),
    );
  }
}

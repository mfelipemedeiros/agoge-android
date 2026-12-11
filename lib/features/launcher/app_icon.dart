import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/launcher/launcher_state.dart';


/// Ícone do app, carregado sob demanda e guardado em cache.
class AppIcon extends ConsumerWidget {
  const AppIcon(this.package, {super.key, this.size = 44, this.dim = false});
  final String package;
  final double size;
  final bool dim;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fallback = Icon(Icons.apps, size: size * 0.7);
    Widget draw(Uint8List? b) => SizedBox(
          width: size,
          height: size,
          child: b == null
              ? fallback
              : Opacity(opacity: dim ? 0.35 : 1, child: Image.memory(b, gaplessPlayback: true)),
        );
    if (appIconCache.containsKey(package)) return draw(appIconCache[package]);
    return FutureBuilder<Uint8List?>(
      future: ref.read(launcherServiceProvider).icon(package).then((b) => appIconCache[package] = b),
      builder: (_, snap) => draw(snap.data),
    );
  }
}

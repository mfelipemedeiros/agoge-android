import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

/// Primeira imagem do exercício (arquivo local ou URL); sem imagem ou em erro,
/// mostra um ícone.
class ExerciseImage extends StatelessWidget {
  const ExerciseImage({super.key, required this.imagePaths, this.size = 56, this.index = 0});
  final String imagePaths;
  final double size;
  final int index;

  static List<String> parse(String json) {
    try {
      return (jsonDecode(json) as List).cast<String>();
    } catch (_) {
      return const [];
    }
  }

  @override
  Widget build(BuildContext context) {
    final paths = parse(imagePaths);
    final fallback = SizedBox(
        width: size, height: size, child: Icon(Icons.fitness_center, size: size / 2));
    if (index >= paths.length) return fallback;
    final p = paths[index];
    final img = p.startsWith('http')
        ? Image.network(p, width: size, height: size, fit: BoxFit.cover,
            errorBuilder: (_, _, _) => fallback)
        : Image.file(File(p), width: size, height: size, fit: BoxFit.cover,
            errorBuilder: (_, _, _) => fallback);
    return ClipRRect(borderRadius: BorderRadius.circular(8), child: img);
  }
}

/// Alterna automaticamente entre as imagens do exercício (início/fim do
/// movimento). Com uma só imagem, mostra estática.
class AlternatingExerciseImage extends StatefulWidget {
  const AlternatingExerciseImage({
    super.key,
    required this.imagePaths,
    this.size = 180,
    this.interval = const Duration(seconds: 1, milliseconds: 200),
  });
  final String imagePaths;
  final double size;
  final Duration interval;

  @override
  State<AlternatingExerciseImage> createState() => _AlternatingExerciseImageState();
}

class _AlternatingExerciseImageState extends State<AlternatingExerciseImage> {
  Timer? _timer;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    final n = ExerciseImage.parse(widget.imagePaths).length;
    if (n > 1) {
      _timer = Timer.periodic(widget.interval, (_) {
        if (mounted) setState(() => _index = (_index + 1) % n);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExerciseImage(
      key: ValueKey('alt-$_index'),
      imagePaths: widget.imagePaths,
      size: widget.size,
      index: _index);
}

import 'package:material_ui/material_ui.dart';

import '../../../theme/app_theme.dart';

/// Círculo que expande (inspira 4 s) e contrai (expira 6 s). Sem cronômetro:
/// a expiração longa acalma (ADR-028).
class BreathingCircle extends StatefulWidget {
  const BreathingCircle({super.key, this.size = 200, this.onCycle});
  final double size;
  final VoidCallback? onCycle;

  @override
  State<BreathingCircle> createState() => _BreathingCircleState();
}

class _BreathingCircleState extends State<BreathingCircle> with SingleTickerProviderStateMixin {
  static const _inhale = 4000, _exhale = 6000;
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: _inhale + _exhale))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) {
        widget.onCycle?.call();
        _c.forward(from: 0);
      }
    })
    ..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          const split = _inhale / (_inhale + _exhale);
          final t = _c.value;
          final inhaling = t < split;
          final k = inhaling
              ? Curves.easeInOut.transform(t / split)
              : 1 - Curves.easeInOut.transform((t - split) / (1 - split));
          final d = widget.size * (0.45 + 0.55 * k);
          return SizedBox(
            width: widget.size,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(
                width: widget.size,
                height: widget.size,
                child: Center(
                  child: Container(
                    width: d,
                    height: d,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppTheme.accent.withValues(alpha: 0.18 + 0.2 * k),
                      border: Border.all(color: AppTheme.accent.withValues(alpha: 0.6)),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(inhaling ? 'Inspire…' : 'Solte devagar…',
                  key: const Key('breath-label'), style: Theme.of(context).textTheme.titleMedium),
            ]),
          );
        },
      );
}

import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';

/// Título de seção discreto (rótulo em caixa baixa, acento da área opcional).
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge?.copyWith(
          letterSpacing: 1.2,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 24, 4, 8),
      child: Row(children: [
        Expanded(child: Text(text.toUpperCase(), style: style)),
        ?trailing,
      ]),
    );
  }
}

/// Chip de área: ícone e cor da área, estado selecionado.
class AreaChip extends StatelessWidget {
  const AreaChip({
    super.key,
    required this.areaKey,
    required this.label,
    this.selected = false,
    this.onTap,
    this.iconOnly = false,
  });
  final String areaKey;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  /// Só o ícone (o nome vira dica ao segurar e rótulo de acessibilidade).
  final bool iconOnly;

  @override
  Widget build(BuildContext context) {
    final color = AppTheme.areaColor(areaKey);
    if (iconOnly) {
      return Semantics(
        label: label,
        child: ChoiceChip(
          tooltip: label,
          label: Icon(AppTheme.areaIcon(areaKey), size: 20, color: color),
          labelPadding: const EdgeInsets.symmetric(horizontal: 4),
          selected: selected,
          onSelected: onTap == null ? null : (_) => onTap!(),
          side: BorderSide(color: color.withValues(alpha: 0.5)),
          selectedColor: color.withValues(alpha: 0.25),
          showCheckmark: false,
        ),
      );
    }
    return ChoiceChip(
      avatar: Icon(AppTheme.areaIcon(areaKey), size: 18, color: color),
      label: Text(label),
      selected: selected,
      onSelected: onTap == null ? null : (_) => onTap!(),
      side: BorderSide(color: color.withValues(alpha: 0.5)),
      selectedColor: color.withValues(alpha: 0.25),
      showCheckmark: false,
    );
  }
}

/// Cartão "Agora": a coisa principal da tela, com faixa na cor da área.
class AgoraCard extends StatelessWidget {
  const AgoraCard({
    super.key,
    required this.eyebrow,
    required this.title,
    this.subtitle,
    this.color = AppTheme.accent,
    this.action,
  });
  final String eyebrow;
  final String title;
  final String? subtitle;
  final Color color;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(width: 6, color: color),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(eyebrow.toUpperCase(),
                    style: t.labelMedium?.copyWith(letterSpacing: 1.4, color: color)),
                const SizedBox(height: 6),
                Text(title,
                    style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w300)),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(subtitle!,
                      style: t.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()])),
                ],
                if (action != null) ...[const SizedBox(height: 14), action!],
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

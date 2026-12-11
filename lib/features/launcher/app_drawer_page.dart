import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/app_database.dart';
import '../../data/blocking/protection_state.dart';
import '../../data/launcher/launcher_service.dart';
import '../../data/launcher/launcher_state.dart';
import '../../data/providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/components.dart';
import '../protection/domain/protection_config.dart';
import '../protection/presentation/protection_apps_page.dart';
import 'app_icon.dart';
import 'domain/app_folders.dart';
import 'domain/app_mode.dart';

/// Gaveta de apps: busca já focada, filtro por área e menu de favoritos.
class AppDrawerPage extends ConsumerStatefulWidget {
  const AppDrawerPage({super.key});

  @override
  ConsumerState<AppDrawerPage> createState() => _AppDrawerPageState();
}

class _AppDrawerPageState extends ConsumerState<AppDrawerPage> {
  final _query = TextEditingController();
  String _area = '_all';

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _open(InstalledApp app) async {
    final reason = blockReason(ref.read(appDecisionProvider)(app.package));
    if (reason != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(reason)));
      return;
    }
    await ref.read(launcherServiceProvider).launch(app.package);
  }

  Widget _tile(InstalledApp app) {
    final locked = blockReason(ref.watch(appDecisionProvider)(app.package)) != null;
    final t = Theme.of(context).textTheme;
    return InkWell(
      key: Key('app-${app.package}'),
      borderRadius: BorderRadius.circular(16),
      onTap: () => _open(app),
      onLongPress: () => _menu(app),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Stack(clipBehavior: Clip.none, children: [
            AppIcon(app.package, size: 48, dim: locked),
            if (locked)
              const Positioned(
                right: -4,
                bottom: -4,
                child: CircleAvatar(
                  radius: 10,
                  backgroundColor: AppTheme.surfaceHighest,
                  child: Icon(Icons.lock_outline, size: 12, color: AppTheme.textMuted),
                ),
              ),
          ]),
          const SizedBox(height: 6),
          Text(app.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: t.bodySmall?.copyWith(
                  color: locked ? AppTheme.textMuted : AppTheme.textPrimary)),
        ]),
      ),
    );
  }

  static const _gridDelegate = SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: 4,
    mainAxisExtent: 92,
    crossAxisSpacing: 4,
  );

  /// Grade de ícones dentro de uma pasta. Sem Scrollable próprio: um
  /// GridView aqui leria o estado (bool) que o ExpansionTile guarda na mesma
  /// PageStorage e quebraria; quem rola é a lista de pastas.
  Widget _folderGrid(List<InstalledApp> apps) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: LayoutBuilder(builder: (_, c) {
          final w = (c.maxWidth - 3 * 4) / 4;
          return Wrap(spacing: 4, children: [
            for (final app in apps) SizedBox(width: w, height: 92, child: _tile(app)),
          ]);
        }),
      );

  /// Puxar para baixo no topo da lista fecha a gaveta. O toque real chega em
  /// passos de poucos pixels, então soma o excesso ao longo do mesmo arrasto.
  double _pull = 0;
  bool _closing = false;

  bool _closeOnPullDown(ScrollNotification n) {
    if (n is ScrollStartNotification) _pull = 0;
    if (n is OverscrollNotification &&
        n.dragDetails != null &&
        n.metrics.axis == Axis.vertical &&
        n.metrics.pixels <= n.metrics.minScrollExtent) {
      _pull += n.overscroll;
      if (_pull < -60 && !_closing && context.canPop()) {
        _closing = true;
        context.pop();
      }
    }
    return false;
  }

  Future<void> _menu(InstalledApp app) async {
    final state = ref.read(launcherStateProvider).value ?? const LauncherState();
    final areas = (ref.read(areasProvider).value ?? const <Area>[]).where((a) => a.enabled);
    final notifier = ref.read(launcherStateProvider.notifier);
    final service = ref.read(launcherServiceProvider);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          ListTile(title: Text(app.label, style: Theme.of(ctx).textTheme.titleMedium)),
          ListTile(
            leading: const Icon(Icons.push_pin_outlined),
            title: Text(state.dock.contains(app.package) ? 'Tirar do dock' : 'Fixar no dock'),
            onTap: () {
              notifier.toggleDock(app.package);
              Navigator.pop(ctx);
            },
          ),
          for (final a in areas)
            ListTile(
              leading: Icon(
                  (state.areaApps[a.key] ?? const []).contains(app.package)
                      ? Icons.check_box
                      : Icons.check_box_outline_blank),
              title: Text('Favorito em ${a.name}'),
              onTap: () {
                notifier.toggleAreaApp(a.key, app.package);
                Navigator.pop(ctx);
              },
            ),
          ListTile(
            key: const Key('drawer-rule'),
            leading: const Icon(Icons.block),
            title: const Text('Bloqueio'),
            subtitle: Text(ruleLabel(
                (ref.read(protectionConfigProvider).value ?? const ProtectionConfig()).rule(app.package))),
            onTap: () async {
              Navigator.pop(ctx);
              await editAppRule(context, ref, app.package, app.label);
            },
          ),
          ListTile(
            leading: const Icon(Icons.folder_outlined),
            title: const Text('Mover para pasta...'),
            onTap: () async {
              Navigator.pop(ctx);
              await _pickFolder(app);
            },
          ),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('Informações do app'),
            onTap: () {
              service.appInfo(app.package);
              Navigator.pop(ctx);
            },
          ),
        ]),
      ),
    );
  }

  Future<void> _pickFolder(InstalledApp app) async {
    final notifier = ref.read(launcherStateProvider.notifier);
    final custom = ref.read(launcherStateProvider).value?.customFolders ?? const <CustomFolder>[];
    final choice = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          ListTile(title: Text('Pasta de ${app.label}')),
          ListTile(
            leading: const Icon(Icons.auto_fix_high),
            title: const Text('Automática'),
            onTap: () => Navigator.pop(ctx, 'auto'),
          ),
          ListTile(
            key: const Key('folder-new'),
            leading: const Icon(Icons.create_new_folder_outlined),
            title: const Text('Nova pasta...'),
            onTap: () => Navigator.pop(ctx, 'new'),
          ),
          for (final f in custom)
            ListTile(
              key: Key('folder-pick-${f.id}'),
              leading: const Icon(Icons.folder_special_outlined),
              title: Text(f.name),
              onTap: () => Navigator.pop(ctx, f),
            ),
          for (final f in AppFolder.values)
            ListTile(leading: const Icon(Icons.folder_outlined), title: Text(f.label), onTap: () => Navigator.pop(ctx, f)),
        ]),
      ),
    );
    if (choice == 'auto') await notifier.setFolder(app.package, null);
    if (choice is AppFolder) await notifier.setFolder(app.package, choice);
    if (choice is CustomFolder) await notifier.setCustomFolder(app.package, choice.id);
    if (choice == 'new' && mounted) {
      final name = await _askFolderName(context);
      if (name != null) {
        final id = await notifier.createFolder(name);
        await notifier.setCustomFolder(app.package, id);
      }
    }
  }

  Future<String?> _askFolderName(BuildContext context, {String initial = ''}) async {
    final c = TextEditingController(text: initial);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(initial.isEmpty ? 'Nova pasta' : 'Renomear pasta'),
        content: TextField(
          key: const Key('folder-name'),
          controller: c,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Ex.: Viagem, Casa, Música'),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
            key: const Key('folder-name-ok'),
            onPressed: () => Navigator.pop(ctx, c.text),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    final t = name?.trim() ?? '';
    return t.isEmpty ? null : t;
  }

  Future<void> _customFolderMenu(CustomFolder f) async {
    final notifier = ref.read(launcherStateProvider.notifier);
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(title: Text(f.name, style: Theme.of(ctx).textTheme.titleMedium)),
          ListTile(
            key: const Key('folder-rename'),
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Renomear'),
            onTap: () => Navigator.pop(ctx, 'rename'),
          ),
          ListTile(
            key: const Key('folder-delete'),
            leading: const Icon(Icons.delete_outline),
            title: const Text('Excluir pasta'),
            subtitle: const Text('Os apps voltam para a pasta automática'),
            onTap: () => Navigator.pop(ctx, 'delete'),
          ),
        ]),
      ),
    );
    if (!mounted) return;
    if (choice == 'rename') {
      final name = await _askFolderName(context, initial: f.name);
      if (name != null) await notifier.renameFolder(f.id, name);
    } else if (choice == 'delete') {
      await notifier.deleteFolder(f.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final apps = ref.watch(installedAppsProvider);
    final state = ref.watch(launcherStateProvider).value ?? const LauncherState();
    final areas = (ref.watch(areasProvider).value ?? const <Area>[]).where((a) => a.enabled);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.keyboard_arrow_down),
          tooltip: 'Fechar',
          onPressed: () => context.pop(),
        ),
        title: TextField(
          key: const Key('drawer-search'),
          controller: _query,
          onChanged: (_) => setState(() {}),
          textInputAction: TextInputAction.go,
          onSubmitted: (_) {
            final list = _filtered(apps.value ?? const [], state);
            if (list.length == 1) _open(list.single);
          },
          decoration: const InputDecoration(
              hintText: 'Buscar app', border: InputBorder.none, prefixIcon: Icon(Icons.search)),
        ),
      ),
      body: Column(children: [
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Semantics(
                  label: 'Todos os apps',
                  child: ChoiceChip(
                    key: const Key('drawer-area-all'),
                    tooltip: 'Todos os apps',
                    label: const Icon(Icons.apps, size: 20),
                    labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                    showCheckmark: false,
                    selected: _area == '_all',
                    onSelected: (_) => setState(() => _area = '_all'),
                  ),
                ),
              ),
              for (final a in areas)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: AreaChip(
                    key: Key('drawer-area-${a.key}'),
                    iconOnly: true,
                    areaKey: a.key,
                    label: a.name,
                    selected: _area == a.key,
                    onTap: () => setState(() => _area = a.key),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: NotificationListener<ScrollNotification>(
           onNotification: _closeOnPullDown,
           child: apps.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Não foi possível listar os apps: $e')),
            data: (all) {
              final list = _filtered(all, state);
              if (list.isEmpty) {
                return Center(
                  child: Text(_area == '_all' || _query.text.isNotEmpty
                      ? 'Nenhum app encontrado.'
                      : 'Segure um app e escolha "Favorito em ..." para vê-lo aqui.'),
                );
              }
              if (_area == '_all' && _query.text.trim().isEmpty) {
                final config = ref.watch(protectionConfigProvider).value ?? const ProtectionConfig();
                // Pastas do usuário primeiro; o resto segue a pasta automática/escolhida.
                final customIds = {for (final f in state.customFolders) f.id};
                final inCustom = <String, List<InstalledApp>>{};
                final rest = <InstalledApp>[];
                for (final a in all) {
                  final id = state.customAssign[a.package];
                  if (id != null && customIds.contains(id)) {
                    inCustom.putIfAbsent(id, () => []).add(a);
                  } else {
                    rest.add(a);
                  }
                }
                final groups = groupByFolder(rest,
                    config: config, areaApps: state.areaApps, overrides: state.folderOverrides);
                String count(int n) => n == 1 ? '1 app' : '$n apps';
                return ListView(
                    physics: const AlwaysScrollableScrollPhysics(parent: ClampingScrollPhysics()),
                    children: [
                  for (final f in state.customFolders)
                    ExpansionTile(
                      key: PageStorageKey('folder-${f.id}'),
                      leading: const _FolderBadge.custom(),
                      title: Text(f.name),
                      subtitle: Text(count(inCustom[f.id]?.length ?? 0)),
                      trailing: IconButton(
                        key: Key('folder-menu-${f.id}'),
                        tooltip: 'Opções da pasta',
                        icon: const Icon(Icons.more_vert),
                        onPressed: () => _customFolderMenu(f),
                      ),
                      children: [_folderGrid(inCustom[f.id] ?? const [])],
                    ),
                  // Bloqueados fica oculta: ver os ícones já é gatilho. As regras
                  // seguem em Proteção → Apps.
                  for (final e in groups.entries)
                    if (e.key != AppFolder.bloqueados)
                    ExpansionTile(
                      key: PageStorageKey('folder-${e.key.name}'),
                      leading: _FolderBadge(e.key),
                      title: Text(e.key.label),
                      subtitle: Text(count(e.value.length)),
                      children: [_folderGrid(e.value)],
                    ),
                ]);
              }
              return GridView.builder(
                padding: const EdgeInsets.all(12),
                physics: const AlwaysScrollableScrollPhysics(parent: ClampingScrollPhysics()),
                gridDelegate: _gridDelegate,
                itemCount: list.length,
                itemBuilder: (_, i) => _tile(list[i]),
              );
            },
          )),
        ),
      ]),
    );
  }

  List<InstalledApp> _filtered(List<InstalledApp> all, LauncherState state) {
    var list = all;
    if (_area != '_all' && _query.text.trim().isEmpty) {
      final fav = (state.areaApps[_area] ?? const []).toSet();
      list = all.where((a) => fav.contains(a.package)).toList();
    }
    return searchApps(list, _query.text);
  }
}

/// Ícone de pasta: forma arredondada com tinta suave da cor da pasta.
class _FolderBadge extends StatelessWidget {
  const _FolderBadge(AppFolder this.folder);
  const _FolderBadge.custom() : folder = null;
  final AppFolder? folder;

  static (IconData, Color) _style(AppFolder f) => switch (f) {
        AppFolder.essenciais => (Icons.star_outline, AppTheme.accent),
        AppFolder.treino => (AppTheme.areaIcon('treino'), AppTheme.areaColor('treino')),
        AppFolder.trabalho => (AppTheme.areaIcon('trabalho'), AppTheme.areaColor('trabalho')),
        AppFolder.estudos => (AppTheme.areaIcon('estudos'), AppTheme.areaColor('estudos')),
        AppFolder.igreja => (AppTheme.areaIcon('igreja'), AppTheme.areaColor('igreja')),
        AppFolder.hobby => (AppTheme.areaIcon('hobby'), AppTheme.areaColor('hobby')),
        AppFolder.produtividade => (Icons.task_alt, AppTheme.accentAlt),
        AppFolder.social => (Icons.forum_outlined, const Color(0xFF6FA8DC)),
        AppFolder.midia => (Icons.play_circle_outline, const Color(0xFF8593F5)),
        AppFolder.compras => (Icons.shopping_bag_outlined, const Color(0xFFE8B07D)),
        AppFolder.financas => (Icons.account_balance_outlined, const Color(0xFF7FC8A9)),
        AppFolder.distracoes => (Icons.blur_on, AppTheme.danger),
        AppFolder.navegadores => (Icons.public, const Color(0xFF5AA7DE)),
        AppFolder.mapas => (Icons.map_outlined, AppTheme.accentAlt),
        AppFolder.jogos => (Icons.sports_esports_outlined, AppTheme.lavender),
        AppFolder.bloqueados => (Icons.lock_outline, AppTheme.textMuted),
        AppFolder.outros => (Icons.grid_view, AppTheme.textMuted),
      };

  @override
  Widget build(BuildContext context) {
    final f = folder;
    final (icon, color) = f == null ? (Icons.folder_special_outlined, AppTheme.accent) : _style(f);
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, size: 20, color: color),
    );
  }
}

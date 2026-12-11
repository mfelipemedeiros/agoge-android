import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/launcher/domain/app_folders.dart';
import '../../features/launcher/domain/app_mode.dart';
import '../../features/routine/domain/day_plan.dart';
import '../providers.dart';
import 'launcher_service.dart';
import 'widget_data.dart';

final launcherServiceProvider = Provider<LauncherService>((ref) => createLauncherService());

/// Lista de apps instalados. Recarrega sozinha quando um app é instalado,
/// removido ou atualizado (aviso do Android).
final installedAppsProvider = FutureProvider<List<InstalledApp>>((ref) {
  final service = ref.watch(launcherServiceProvider);
  final sub = service.packagesChanged.listen((pkg) {
    evictAppIcon(pkg);
    ref.invalidateSelf();
  });
  ref.onDispose(sub.cancel);
  return service.apps();
});

/// Ícones em cache (a gaveta guarda os bytes; um app atualizado pode mudar de ícone).
final appIconCache = <String, Uint8List?>{};
void evictAppIcon(String pkg) => appIconCache.remove(pkg);

/// Pasta criada pelo usuário na gaveta.
class CustomFolder {
  const CustomFolder(this.id, this.name);
  final String id;
  final String name;
  Map<String, String> toJson() => {'id': id, 'name': name};
}

/// Dock, favoritos por área e modo manual (persistidos em `AppSettings`).
class LauncherState {
  const LauncherState({
    this.dock = const [],
    this.areaApps = const {},
    this.manualMode = AppMode.normal,
    this.folderOverrides = const {},
    this.customFolders = const [],
    this.customAssign = const {},
    this.modeUntil,
  });

  /// Fim do modo manual temporário (ex.: Foco de 30 min do SOS); depois volta ao Normal.
  final DateTime? modeUntil;

  /// Pastas criadas pelo usuário, na ordem de criação.
  final List<CustomFolder> customFolders;

  /// Pacote -> id da pasta do usuário (vence a pasta automática e a escolhida).
  final Map<String, String> customAssign;
  final List<String> dock;
  final Map<String, List<String>> areaApps;
  final AppMode manualMode;

  /// Pasta escolhida manualmente por pacote.
  final Map<String, AppFolder> folderOverrides;

  LauncherState copyWith({
    List<String>? dock,
    Map<String, List<String>>? areaApps,
    AppMode? manualMode,
    Map<String, AppFolder>? folderOverrides,
    List<CustomFolder>? customFolders,
    Map<String, String>? customAssign,
    DateTime? Function()? modeUntil,
  }) =>
      LauncherState(
        dock: dock ?? this.dock,
        areaApps: areaApps ?? this.areaApps,
        manualMode: manualMode ?? this.manualMode,
        folderOverrides: folderOverrides ?? this.folderOverrides,
        customFolders: customFolders ?? this.customFolders,
        customAssign: customAssign ?? this.customAssign,
        modeUntil: modeUntil == null ? this.modeUntil : modeUntil(),
      );
}

const kDockSize = 4;
const _kDock = 'launcher_dock';
const _kAreaApps = 'launcher_area_apps';
const _kMode = 'launcher_mode';
const _kModeUntil = 'launcher_mode_until';
const _kFolders = 'launcher_folders';
const _kCustomFolders = 'launcher_custom_folders';
const _kCustomAssign = 'launcher_custom_assign';

class LauncherStateNotifier extends AsyncNotifier<LauncherState> {
  @override
  Future<LauncherState> build() async {
    final s = ref.read(settingsRepositoryProvider);
    final dock = (jsonDecode(await s.get(_kDock) ?? '[]') as List).cast<String>();
    final raw = jsonDecode(await s.get(_kAreaApps) ?? '{}') as Map<String, dynamic>;
    return LauncherState(
      dock: dock,
      areaApps: {for (final e in raw.entries) e.key: (e.value as List).cast<String>()},
      manualMode: AppMode.parse(await s.get(_kMode)),
      folderOverrides: {
        for (final e in (jsonDecode(await s.get(_kFolders) ?? '{}') as Map<String, dynamic>).entries)
          if (AppFolder.parse(e.value as String?) != null) e.key: AppFolder.parse(e.value as String)!,
      },
      customFolders: [
        for (final m in (jsonDecode(await s.get(_kCustomFolders) ?? '[]') as List).cast<Map>())
          CustomFolder(m['id'] as String, m['name'] as String),
      ],
      customAssign: (jsonDecode(await s.get(_kCustomAssign) ?? '{}') as Map<String, dynamic>)
          .map((k, v) => MapEntry(k, v as String)),
      modeUntil: DateTime.tryParse(await s.get(_kModeUntil) ?? ''),
    );
  }

  Future<void> _saveCustom(LauncherState next) async {
    state = AsyncData(next);
    final s = ref.read(settingsRepositoryProvider);
    await s.set(_kCustomFolders, jsonEncode([for (final f in next.customFolders) f.toJson()]));
    await s.set(_kCustomAssign, jsonEncode(next.customAssign));
  }

  /// Cria uma pasta com [name] e devolve o id.
  Future<String> createFolder(String name) async {
    final id = 'c${DateTime.now().microsecondsSinceEpoch}';
    await _saveCustom(_cur.copyWith(customFolders: [..._cur.customFolders, CustomFolder(id, name.trim())]));
    return id;
  }

  Future<void> renameFolder(String id, String name) => _saveCustom(_cur.copyWith(customFolders: [
        for (final f in _cur.customFolders) f.id == id ? CustomFolder(id, name.trim()) : f,
      ]));

  /// Apaga a pasta; os apps dela voltam à pasta automática.
  Future<void> deleteFolder(String id) => _saveCustom(_cur.copyWith(
        customFolders: [for (final f in _cur.customFolders) if (f.id != id) f],
        customAssign: {for (final e in _cur.customAssign.entries) if (e.value != id) e.key: e.value},
      ));

  /// Põe [pkg] na pasta do usuário [id] (`null` tira).
  Future<void> setCustomFolder(String pkg, String? id) async {
    final assign = {..._cur.customAssign};
    if (id == null) {
      assign.remove(pkg);
    } else {
      assign[pkg] = id;
    }
    await _saveCustom(_cur.copyWith(customAssign: assign));
  }

  LauncherState get _cur => state.value ?? const LauncherState();

  Future<void> toggleDock(String pkg) async {
    final dock = [..._cur.dock];
    if (!dock.remove(pkg)) {
      if (dock.length >= kDockSize) dock.removeAt(0);
      dock.add(pkg);
    }
    state = AsyncData(_cur.copyWith(dock: dock));
    await ref.read(settingsRepositoryProvider).set(_kDock, jsonEncode(dock));
  }

  Future<void> toggleAreaApp(String areaKey, String pkg) async {
    final map = {for (final e in _cur.areaApps.entries) e.key: [...e.value]};
    final list = map.putIfAbsent(areaKey, () => []);
    if (!list.remove(pkg)) list.add(pkg);
    state = AsyncData(_cur.copyWith(areaApps: map));
    await ref.read(settingsRepositoryProvider).set(_kAreaApps, jsonEncode(map));
  }

  /// Move [pkg] para [folder] (`null` volta à pasta automática).
  Future<void> setFolder(String pkg, AppFolder? folder) async {
    if (_cur.customAssign.containsKey(pkg)) await setCustomFolder(pkg, null);
    final map = {..._cur.folderOverrides};
    if (folder == null) {
      map.remove(pkg);
    } else {
      map[pkg] = folder;
    }
    state = AsyncData(_cur.copyWith(folderOverrides: map));
    await ref.read(settingsRepositoryProvider).set(
        _kFolders, jsonEncode({for (final e in map.entries) e.key: e.value.name}));
  }

  /// Muda o modo manual. Com [duration], ele vale só até lá e depois volta ao
  /// Normal (o fim aparece na tela: previsibilidade, ADR-028).
  Future<void> setMode(AppMode mode, {Duration? duration}) async {
    final until = duration == null ? null : ref.read(clockProvider)().add(duration);
    state = AsyncData(_cur.copyWith(manualMode: mode, modeUntil: () => until));
    final s = ref.read(settingsRepositoryProvider);
    await s.set(_kMode, mode.name);
    await s.set(_kModeUntil, until?.toIso8601String() ?? '');
  }

  /// Chamado pelo relógio: encerra o modo temporário vencido.
  Future<void> expireMode(DateTime now) async {
    final until = _cur.modeUntil;
    if (until != null && !now.isBefore(until)) await setMode(AppMode.normal);
  }
}

final launcherStateProvider =
    AsyncNotifierProvider<LauncherStateNotifier, LauncherState>(LauncherStateNotifier.new);

/// Modo efetivo agora (bloco atual + modo manual).
final effectiveModeProvider = Provider<AppMode>((ref) {
  final st = ref.watch(launcherStateProvider).value;
  final now = ref.watch(minuteTickProvider).value ?? ref.read(clockProvider)();
  final until = st?.modeUntil;
  final manual = until != null && !now.isBefore(until) ? AppMode.normal : st?.manualMode ?? AppMode.normal;
  final blocks = ref.watch(dayBlocksProvider).value ?? const [];
  return effectiveMode(
      manual: manual, currentBlockKind: agoraBlocks(blocks, now).current?.kind);
});

/// Rotas pedidas por telas nativas (ex.: bloqueio -> oração). Inclui a pendente
/// da abertura a frio.
final launcherRouteRequestsProvider = StreamProvider<String>((ref) async* {
  final svc = ref.watch(launcherServiceProvider);
  final pending = await svc.pendingRoute();
  if (pending != null && pending.isNotEmpty) {
    // Abertura a frio: espera o boot e o redirecionamento inicial (splash -> início),
    // senão a rota empilhada seria descartada por ele.
    await ref.read(bootstrapProvider.future);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    yield pending;
  }
  yield* svc.routeRequests;
});

/// Avisa o nativo (uma vez) depois do primeiro quadro desenhado.
final launcherReadyProvider = Provider<void>((ref) {
  WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(launcherServiceProvider).markReady());
});

/// Empurra os textos dos widgets quando algo muda (a cada minuto no máximo).
final widgetSyncProvider = Provider<void>((ref) {
  final svc = ref.watch(launcherServiceProvider);
  if (!svc.isSupported) return;
  final now = ref.watch(minuteTickProvider).value ?? ref.read(clockProvider)();
  final blocks = ref.watch(dayBlocksProvider).value ?? const [];
  final tasks = (ref.watch(tasksProvider).value ?? const []).where((t) => t.completedAt == null).toList();
  svc.setWidgetData(buildWidgetData(now: now, blocks: blocks, openTasks: tasks));
});

/// Encerra o modo temporário quando vence (o snapshot é reenviado pelo listener
/// do estado do launcher). Observado em `app.dart`.
final modeExpiryProvider = Provider<void>((ref) {
  ref.listen(minuteTickProvider, (_, next) {
    final now = next.value;
    if (now != null) ref.read(launcherStateProvider.notifier).expireMode(now);
  });
});

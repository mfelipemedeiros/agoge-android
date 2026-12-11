# ARCHITECTURE — Agoge

> Estado: todas as 4 abas implementadas (Treinos, Exercícios, Progresso, Perfil), execução de treino, gamificação, builder de planos, lembretes e créditos. Falta sync na nuvem (contrato em `data/sync/`).
> Nota: usar `package:material_ui/material_ui.dart` (Flutter 3.50), não `material.dart`.

## Stack
Flutter (stable) + Dart, Material 3, Riverpod, go_router, Drift, cached_network_image, flutter_local_notifications, confetti/lottie, flutter_test + mocktail.

## Estrutura (feature-first)
```
lib/
  main.dart, app.dart, router.dart, theme/
  core/ (db drift, utils, l10n pt-BR)
  data/
    exercise_catalog/   # ExerciseCatalogSync (wger) + ImageFallbackResolver (free-exercise-db), tradução PT-BR
    repositories/       # WorkoutRepo, SessionRepo, ProfileRepo, GamificationRepo
    notifications/      # ReminderService (lembretes locais)
    sync/               # SyncService abstrato (stub local)
  features/
    onboarding/         # questionário
    templates/          # treinos prontos + gerador
    workout_builder/    # criar/editar do zero
    exercise_library/   # busca/filtro + detalhe
    session/            # execução do treino
    progress/           # histórico, gráficos, PRs
    gamification/       # XP, níveis, streak, conquistas, missões
    profile/settings/
```

## Funcionalidades
1. Questionário (objetivo, nível, dias/semana, tempo, equipamento, limitações) → perfil.
2. Gerador determinístico (Full Body / ABC / ABCD / PPL) filtrado por equipamento; usuário revisa antes de salvar.
3. Treinos prontos em JSON de assets; usar como está ou duplicar e personalizar.
4. Montar do zero (reordenar, séries, reps, carga, descanso, notas, dias).
5. Biblioteca de exercícios com busca/filtros, 2 imagens alternando, exercícios personalizados.
6. Execução: checklist de séries, referência anterior, timer de descanso com vibração, resumo + XP.
7. Progresso: histórico, volume, gráfico de carga, PR.
8. Gamificação: XP, níveis (Recruta → Hoplita → Espartano → Rei), streak semanal, conquistas, missões, level-up, lembretes.

## Fluxo de inicialização
`main` -> `ProviderScope` -> `appRouterProvider` (go_router com redirect por `onboardedProvider`). `bootstrapProvider` roda o seed e dispara em segundo plano sync wger, fallback de imagens e download local. Primeira abertura: `/splash` -> `/onboarding` -> `/gerador` -> `/treinos`.
Gerador: `features/templates/domain/workout_generator.dart` (puro, sem Flutter/Drift), alimentado por `GeneratorInput` montado a partir do perfil e do catálogo.

## Modelo de dados
Drift, `lib/core/db/tables.dart` (schema v2). Toda tabela tem `id` UUID, `updatedAt`, `deletedAt` (mixin `SyncColumns`); exclusão é soft delete.
- `Profiles` (linha única): objetivo, nível, dias/semana, minutos, equipamento (JSON), limitações, onboarded.
- `AppSettings`: chave/valor local (ex.: último sync do catálogo).
- `Exercises`: wgerId?, nome, nameEn?, nameNormalized, grupo muscular, equipamento, instruções, imagePaths (JSON), isCustom.
- `WorkoutPlans` -> `PlanDays` -> `PlanExercises` (séries, reps min/max, carga alvo, descanso, notas). `templateKey` indica a origem.
- `WorkoutSessions` -> `SessionSets` (reps, carga, PR).
- `GamificationStates` (linha única: XP, streak semanal) e `UnlockedAchievements`.
Catálogo: `lib/data/exercise_catalog/` (WgerClient -> mapper -> ExerciseCatalogSync; ImageFallbackResolver; ExerciseImageStore).
Seed em `assets/seed/` (exercícios + templates), importado por `SeedService`.

## Convenções
Ver `CLAUDE.md`.

## Execução do treino
`/plano/:id` (PlanDetailPage) -> `/sessao/:planId/:dayId` (SessionPage). `SessionRepository` grava séries (`SessionSets`) e, em `finish`, atualiza `WorkoutSessions.xpEarned`, `GamificationStates` e `UnlockedAchievements`. Regras puras em `lib/features/gamification/domain/`.

## Biblioteca e progresso
`/exercicios` (busca/filtros/personalizados) -> `/exercicio/:id`. `/progresso` lê streams de sessões e séries finalizadas e calcula tudo com funções puras em `features/progress/domain/progress_stats.dart`.

## Perfil, builder e lembretes
`/perfil` (ProfilePage: nível/título, respostas, lembretes, créditos), `/perfil/editar` (onboarding em modo edição), `/creditos`. `/plano/:id/editar` (PlanEditPage) usa os métodos de edição de `PlanRepository`. Treinos prontos (assets) são importados pelo FAB "Novo treino". Missões semanais: `weeklyMissions` em `gamification.dart`. Lembretes: `ReminderService` (provider `reminderServiceProvider`, fake nos testes); config em `AppSettings` (`reminders_enabled`, `reminders_time`) via `SettingsRepository`. Android exige `compileSdk` 37, desugaring e receivers no manifest.


## Pivô: launcher de produtividade (fases 0 a 6)
O Agoge é também um launcher Android (HOME) com áreas Treino, Trabalho, Estudos e Igreja. iOS compila com implementações no-op.

- **Banco (Drift v8)**: além das tabelas de treino, `Areas` (id `area_<key>`; treino, trabalho, estudos, igreja e hobby, este na v7), `Tasks` (+`projectId`), `Habits`, `HabitLogs`, `DayBlocks` (v6: `weekdays` "1,2,3,4,5" e `lock` null|distracoes|tudo), `ActivityEvents` (XP único por `kind+refId`), `InboxItems`, `ChurchNotes`, `LiturgyCache`, `Projects`, `Subjects`, `FocusSessions`, `Flashcards`, `DailyCheckins` (v8) e `RecoveryEvents` (v8, fora do backup).
- **Launcher** (`lib/data/launcher`, `lib/features/launcher`): `LauncherService` (MethodChannel `br.com.agoge/launcher`), modos Normal/Foco/Descanso/Dormir, gaveta (pastas automáticas por `folderFor`, inclusive Compras e Finanças por lista de pacotes, mais pastas criadas pelo usuário em `LauncherState.customFolders`/`customAssign`), dock.
- **Ajustes** (`lib/features/settings`): `/ajustes` reúne rotina, áreas, tela inicial (modo, dock, tela padrão), proteção, treino e dados, levando às telas que já fazem o trabalho. `/ajustes/rotina` edita os horários (mesmo editor de `/protecao/horarios`, com a mesma trava para horário em andamento) e os hábitos (novo, remover, sugestões dos modelos). Abre pelo ícone ao lado do relógio, pelo menu de segurar a tela inicial e pelo Perfil.
- **Proteção** (`lib/data/blocking`, `lib/features/protection`, Kotlin em `android/.../agoge`): Dart compila um snapshot JSON (`compileSnapshot`) que o `PolicyEvaluator` nativo avalia; `AgogeAccessibilityService` + `BlockActivity`, `AgogeVpnService` (DNS), `AgogeAdminReceiver`, `NotificationFilterService`, `FrictionState`. Canal `br.com.agoge/protection`. Ver ADR-015..018. Horários de bloqueio (ADR-024): cada bloco do snapshot leva `days`, `title`, `lock` e `allow` (liberados gerais `lockAllow` + apps da área do bloco); vale o bloqueio mais forte entre os blocos em vigor, com os liberados somados; o modo vem do bloco que começou por último. Tela `/protecao/horarios`. A VPN consulta os resolvedores em paralelo, com cache e SERVFAIL (ADR-023). Categorias de app: sempre bloqueado, distração, navegador, adulto, essencial (ADR-025); regras por pacote sobrevivem à desinstalação. A gaveta recarrega com o aviso `packagesChanged` do `LauncherChannel`. Brechas (ADR-030): `SettingsGuard` (telas dos Ajustes que desligam o Agoge), `vpn.distractionDomains` barrados quando `distractionsBlockedNow`, apps novos marcados sozinhos (`markNewApps`, `newlyMarkedAppsProvider`).
- **Igreja** (`lib/features/church`, `lib/data/church`): calendário litúrgico offline (puro), liturgia por API com cache, orações/terço, anotações, plano dos Evangelhos, lembretes via `ReminderService.scheduleAt`.
- **Trabalho/Estudos** (`lib/features/work`, `study`, `lib/data/work_study_state.dart`): projetos, Pomodoro (`FocusController`), metas semanais, cartões com revisão espaçada (serviço puro).
- **Bem-estar** (`lib/features/recovery`, `lib/features/checkin`, `data/repositories/wellbeing_repository.dart`): SOS (`/sos`), dias limpos opt-in (`recoveryEnabledProvider`), check-in (`/checkin/:period`), cartões da tela inicial (`CheckinCard`, `CleanDaysCard`), lembretes opcionais (`checkinRemindersProvider`) e rotinas `/rotina/:period` (`RoutineChecklistPage`). ADR-028/029/031. Noite protegida: `ProtectionConfig.night*` → bloco sintético `nightBlock`/`withNight`.
- **Revisão e backup**: `features/review`, `data/backup_service.dart`.
- **Serviços puros testáveis**: `liturgical_calendar`, `pomodoro`, `spaced_repetition`, `weekly_goals`, `weekly_review`, `bible_plan`, `policy`, `day_plan`, `recovery`, `checkin`.

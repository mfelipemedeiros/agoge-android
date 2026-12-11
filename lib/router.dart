import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'data/launcher/launcher_state.dart';
import 'data/providers.dart';
import 'features/backup/backup_page.dart';
import 'features/review/review_page.dart';
import 'features/church/presentation/church_page.dart';
import 'features/study/presentation/flashcards_page.dart';
import 'features/study/presentation/study_page.dart';
import 'features/work/presentation/focus_page.dart';
import 'features/work/presentation/work_page.dart';
import 'features/church/presentation/liturgy_page.dart';
import 'features/church/presentation/notes_page.dart';
import 'features/church/presentation/prayers_page.dart';
import 'features/launcher/app_drawer_page.dart';
import 'features/launcher/launcher_home_page.dart';
import 'features/home/app_shell.dart';
import 'features/home/splash_page.dart';
import 'features/home/today_page.dart';
import 'features/onboarding/welcome_page.dart';
import 'features/onboarding/onboarding_page.dart';
import 'features/exercise_library/exercise_detail_page.dart';
import 'features/exercise_library/exercise_library_page.dart';
import 'features/protection/presentation/disable_page.dart';
import 'features/protection/presentation/partner_page.dart';
import 'features/protection/presentation/protection_apps_page.dart';
import 'features/protection/presentation/lock_schedule_page.dart';
import 'features/protection/presentation/protection_page.dart';
import 'features/protection/presentation/short_form_page.dart';
import 'features/protection/presentation/usage_page.dart';
import 'features/profile/credits_page.dart';
import 'features/profile/profile_page.dart';
import 'features/progress/progress_page.dart';
import 'features/session/session_page.dart';
import 'features/settings/settings_page.dart';
import 'features/templates/plan_detail_page.dart';
import 'features/workout_builder/plan_edit_page.dart';
import 'features/templates/generator_page.dart';
import 'features/templates/workouts_page.dart';
import 'features/recovery/presentation/sos_page.dart';
import 'features/checkin/presentation/checkin_page.dart';
import 'features/checkin/presentation/routine_checklist_page.dart';

/// Abas principais (ordem = ordem na barra de navegação).
const mainTabs = <({String path, String label, IconData icon})>[
  (path: '/hoje', label: 'Hoje', icon: Icons.today),
  (path: '/treinos', label: 'Treinos', icon: Icons.fitness_center),
  (path: '/exercicios', label: 'Exercícios', icon: Icons.search),
  (path: '/progresso', label: 'Progresso', icon: Icons.show_chart),
  (path: '/perfil', label: 'Perfil', icon: Icons.person),
];

const _setupRoutes = {'/boas-vindas', '/onboarding', '/gerador'};

final appRouterProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(onboardedProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  final router = GoRouter(
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      final boot = ref.read(onboardedProvider);
      final onboarded = boot.value;
      // Carregando (ou erro): fica na splash, que mostra o estado.
      if (onboarded == null) return loc == '/splash' ? null : '/splash';
      if (!onboarded) return _setupRoutes.contains(loc) ? null : '/boas-vindas';
      if (loc == '/splash' || loc == '/boas-vindas') {
        return ref.read(launcherServiceProvider).isSupported ? '/inicio' : '/hoje';
      }
      return null;
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashPage()),
      GoRoute(path: '/inicio', builder: (_, _) => const LauncherHomePage()),
      GoRoute(
        path: '/gaveta',
        // A gaveta sobe de baixo, acompanhando o gesto de deslizar para cima.
        pageBuilder: (_, state) => CustomTransitionPage(
          key: state.pageKey,
          transitionDuration: const Duration(milliseconds: 240),
          reverseTransitionDuration: const Duration(milliseconds: 200),
          child: const AppDrawerPage(),
          transitionsBuilder: (_, anim, _, child) {
            final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
            return FadeTransition(
              opacity: curved,
              child: SlideTransition(
                position: Tween(begin: const Offset(0, 0.25), end: Offset.zero).animate(curved),
                child: child,
              ),
            );
          },
        ),
      ),
      GoRoute(path: '/igreja', builder: (_, _) => const ChurchPage()),
      GoRoute(path: '/revisao', builder: (_, _) => const ReviewPage()),
      GoRoute(path: '/backup', builder: (_, _) => const BackupPage()),
      GoRoute(path: '/trabalho', builder: (_, _) => const WorkPage()),
      GoRoute(path: '/estudos', builder: (_, _) => const StudyPage()),
      GoRoute(
          path: '/foco',
          builder: (_, st) => FocusPage(
              subjectId: st.uri.queryParameters['subject'], taskId: st.uri.queryParameters['task'])),
      GoRoute(
          path: '/estudos/cartoes/:subjectId',
          builder: (_, st) => FlashcardsPage(subjectId: st.pathParameters['subjectId']!)),
      GoRoute(path: '/igreja/liturgia', builder: (_, _) => const LiturgyPage()),
      GoRoute(path: '/igreja/oracoes', builder: (_, st) => PrayersPage(open: st.uri.queryParameters['abrir'])),
      GoRoute(path: '/igreja/terco', builder: (_, _) => const RosaryPage()),
      GoRoute(path: '/igreja/exame', builder: (_, _) => const ExamenPage()),
      GoRoute(
          path: '/igreja/notas/:kind',
          builder: (_, st) => ChurchNotesPage(kind: st.pathParameters['kind']!)),
      GoRoute(path: '/sos', builder: (_, _) => const SosPage()),
      GoRoute(
          path: '/rotina/:period',
          builder: (_, st) => RoutineChecklistPage(period: st.pathParameters['period'] ?? 'manha')),
      GoRoute(
          path: '/checkin/:period',
          builder: (_, st) => CheckinPage(period: st.pathParameters['period'] ?? 'manha')),
      GoRoute(path: '/ajustes', builder: (_, _) => const SettingsPage()),
      GoRoute(path: '/ajustes/rotina', builder: (_, _) => const RoutineSettingsPage()),
      GoRoute(path: '/protecao', builder: (_, _) => const ProtectionPage()),
      GoRoute(path: '/protecao/apps', builder: (_, _) => const ProtectionAppsPage()),
      GoRoute(path: '/protecao/horarios', builder: (_, _) => const LockSchedulePage()),
      GoRoute(path: '/protecao/videos-curtos', builder: (_, _) => const ShortFormPage()),
      GoRoute(path: '/protecao/parceiro', builder: (_, _) => const PartnerPage()),
      GoRoute(path: '/protecao/uso', builder: (_, _) => const UsagePage()),
      GoRoute(path: '/protecao/desligar', builder: (_, _) => const DisablePage()),
      GoRoute(path: '/boas-vindas', builder: (_, _) => const WelcomePage()),
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingPage()),
      GoRoute(path: '/gerador', builder: (_, _) => const GeneratorPage()),
      GoRoute(path: '/perfil/editar', builder: (_, _) => const OnboardingPage(editMode: true)),
      GoRoute(path: '/creditos', builder: (_, _) => const CreditsPage()),
      GoRoute(
        path: '/exercicio/:id',
        builder: (_, state) =>
            ExerciseDetailPage(exerciseId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/plano/:id',
        builder: (_, state) => PlanDetailPage(planId: state.pathParameters['id']!),
        routes: [
          GoRoute(
            path: 'editar',
            builder: (_, state) => PlanEditPage(planId: state.pathParameters['id']!),
          ),
        ],
      ),
      GoRoute(
        path: '/sessao/:planId/:dayId',
        builder: (_, state) => SessionPage(
          planId: state.pathParameters['planId']!,
          dayId: state.pathParameters['dayId']!,
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(path: '/hoje', builder: (_, _) => const TodayPage()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/treinos', builder: (_, _) => const WorkoutsPage()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/exercicios', builder: (_, _) => const ExerciseLibraryPage()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/progresso', builder: (_, _) => const ProgressPage()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/perfil', builder: (_, _) => const ProfilePage()),
          ]),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

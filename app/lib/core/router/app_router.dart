// Navegação declarativa (go_router) com as rotas do app e proteção por sessão.
//
// Rotas: /login, /signup, /dashboard, /workouts, /workouts/new, /social/feed,
// /social/compose, /social/search, /social/profile/edit, /social/u/:username,
// /profile.
//
// As 4 áreas principais (Início, Treinos, Social, Perfil) ficam dentro da
// AppShell (navegação inferior/lateral). Formulários e "Compartilhar" abrem em
// tela cheia, fora da casca.
//
// O roteador é um Provider porque o `redirect` depende da sessão
// (authControllerProvider): sem sessão, só /login e /signup são acessíveis;
// com sessão, /login e /signup levam ao /dashboard.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/auth_controller.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/signup_screen.dart';
import '../../features/dashboard/presentation/dashboard_screen.dart';
import '../../features/social/presentation/compose_post_screen.dart';
import '../../features/social/presentation/feed_screen.dart';
import '../../features/social/presentation/my_profile_screen.dart';
import '../../features/social/presentation/profile_screens.dart';
import '../../features/workouts/presentation/workout_form_screen.dart';
import '../../features/workouts/presentation/workout_history_screen.dart';
import '../../shared/widgets/app_shell.dart';
import '../../shared/widgets/loading_indicator.dart';
import 'app_routes.dart';

/// Telas abertas pela aba Perfil (`?from=profile`) voltam para ela; as
/// demais voltam para a Social.
String _backTo(GoRouterState state) =>
    state.uri.queryParameters['from'] == 'profile'
        ? AppRoutes.profile
        : AppRoutes.feed;

class _RouterRefresh extends ChangeNotifier {
  void notify() => notifyListeners();
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _RouterRefresh();
  ref.listen<AsyncValue<AuthState>>(
    authControllerProvider,
    (_, __) => refresh.notify(),
  );
  ref.onDispose(refresh.dispose);

  String? redirect(BuildContext context, GoRouterState state) {
    final auth = ref.read(authControllerProvider);
    final location = state.matchedLocation;

    // Ainda restaurando a sessão salva: segura numa tela de carregamento.
    if (auth.isLoading && !auth.hasValue) {
      return location == AppRoutes.splash ? null : AppRoutes.splash;
    }

    final authenticated = auth.valueOrNull?.isAuthenticated ?? false;
    final isPublic =
        location == AppRoutes.login || location == AppRoutes.signup;

    if (location == AppRoutes.splash) {
      return authenticated ? AppRoutes.dashboard : AppRoutes.login;
    }
    if (!authenticated && !isPublic) return AppRoutes.login;
    if (authenticated && isPublic) return AppRoutes.dashboard;
    return null;
  }

  return GoRouter(
    initialLocation: AppRoutes.dashboard,
    refreshListenable: refresh,
    redirect: redirect,
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (context, state) => const Scaffold(
          body: LoadingIndicator(message: 'Carregando...'),
        ),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.signup,
        builder: (context, state) => const SignupScreen(),
      ),
      // Tela cheia (fora da casca) — declaradas antes de /workouts.
      GoRoute(
        path: AppRoutes.newWorkout,
        builder: (context, state) => const WorkoutFormScreen(),
      ),
      GoRoute(
        path: '${AppRoutes.workouts}/:id/edit',
        redirect: (context, state) =>
            int.tryParse(state.pathParameters['id'] ?? '') == null
                ? AppRoutes.workouts
                : null,
        builder: (context, state) => WorkoutFormScreen(
          workoutId: int.parse(state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: AppRoutes.compose,
        builder: (context, state) => const ComposePostScreen(),
      ),
      GoRoute(
        path: AppRoutes.peopleSearch,
        builder: (context, state) => const PeopleSearchScreen(),
      ),
      GoRoute(
        path: AppRoutes.profileEdit,
        builder: (context, state) => ProfileEditScreen(backTo: _backTo(state)),
      ),
      GoRoute(
        path: '/social/u/:username',
        builder: (context, state) => PersonProfileScreen(
          username: state.pathParameters['username'] ?? '',
          backTo: _backTo(state),
        ),
      ),
      ShellRoute(
        builder: (context, state, child) => AppShell(
          location: state.matchedLocation,
          child: child,
        ),
        routes: [
          GoRoute(
            path: AppRoutes.dashboard,
            builder: (context, state) => const DashboardScreen(),
          ),
          GoRoute(
            path: AppRoutes.workouts,
            builder: (context, state) => const WorkoutHistoryScreen(),
          ),
          GoRoute(
            path: AppRoutes.feed,
            builder: (context, state) => const FeedScreen(),
          ),
          GoRoute(
            path: AppRoutes.profile,
            builder: (context, state) => const MyProfileScreen(),
          ),
        ],
      ),
    ],
  );
});

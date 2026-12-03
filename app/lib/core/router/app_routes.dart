// Caminhos de navegação centralizados (evita strings espalhadas pelo app).

/// Caminhos centralizados para não espalhar strings pelo app.
abstract final class AppRoutes {
  static const String splash = '/splash';
  static const String login = '/login';
  static const String signup = '/signup';
  static const String dashboard = '/dashboard';
  static const String workouts = '/workouts';
  static const String newWorkout = '/workouts/new';
  static String editWorkout(int id) => '/workouts/$id/edit';
  static const String feed = '/social/feed';
  static const String compose = '/social/compose';
  static const String peopleSearch = '/social/search';
  static const String profileEdit = '/social/profile/edit';
  static String person(String username) =>
      '/social/u/${Uri.encodeComponent(username)}';
  static const String profile = '/profile';

  /// Editar perfil e perfil público abertos pela aba Perfil voltam para ela.
  static const String profileEditFromProfile = '$profileEdit?from=profile';
  static String personFromProfile(String username) =>
      '${person(username)}?from=profile';
}

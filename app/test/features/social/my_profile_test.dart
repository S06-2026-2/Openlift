// Aba Perfil: próprio perfil (ADR-0012), ID público e conta.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlift/core/network/api_exception.dart';
import 'package:openlift/core/storage/secure_storage_service.dart';
import 'package:openlift/features/auth/data/auth_repository.dart';
import 'package:openlift/features/auth/data/nostr_identity_service.dart';
import 'package:openlift/features/dashboard/data/stats_repository.dart';
import 'package:openlift/features/social/data/nostr_relay_service.dart';
import 'package:openlift/features/social/data/profile_repository.dart';
import 'package:openlift/features/social/domain/profile_model.dart';
import 'package:openlift/features/workouts/data/workout_repository.dart';
import 'package:openlift/main.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_http_adapter.dart';
import '../../helpers/fake_nostr_relay_service.dart';
import '../../helpers/fake_profile_repository.dart';
import '../../helpers/fake_stats_repository.dart';
import '../../helpers/fake_workout_repository.dart';

class _App {
  _App({SocialProfile? mine}) : profiles = FakeProfileRepository(mine: mine);

  final FakeProfileRepository profiles;
  final MemorySecureStorage storage = MemorySecureStorage();
  final FakeAuthRepository auth = FakeAuthRepository(session: true);

  Future<void> openProfileTab(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final identity = await NostrIdentityService(storage: storage)
        .ensureIdentity(auth.userId);
    profiles.myPubkey = profiles.mine?.pubkey ?? identity.publicKeyHex;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          statsRepositoryProvider.overrideWithValue(FakeStatsRepository()),
          workoutRepositoryProvider.overrideWithValue(FakeWorkoutRepository()),
          secureStorageServiceProvider.overrideWithValue(storage),
          nostrRelayServiceProvider.overrideWithValue(FakeNostrRelayService()),
          profileRepositoryProvider.overrideWithValue(profiles),
        ],
        child: const OpenLiftApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Perfil'));
    await tester.pumpAndSettle();
  }
}

Finder _field(String label) => find.widgetWithText(TextFormField, label);

void main() {
  testWidgets('com perfil, mostra nome, bio, ID e a conta', (tester) async {
    final app = _App(
      mine: fakeProfile('ana.fit', displayName: 'Ana', bio: 'Treino cedo.'),
    );
    await app.openProfileTab(tester);

    expect(find.text('Perfil em breve'), findsNothing);
    expect(find.text('Ana'), findsOneWidget);
    expect(find.text('@ana.fit'), findsOneWidget);
    expect(find.text('Treino cedo.'), findsOneWidget);
    expect(find.text('ana.fit@api.test'), findsOneWidget);
    expect(find.text('Seu ID'), findsOneWidget);
    expect(find.byTooltip('Copiar ID'), findsOneWidget);
    expect(find.text('Configurações avançadas'), findsOneWidget);
    expect(find.text('Sair da conta'), findsOneWidget);
  });

  testWidgets('editar pelo Perfil salva e volta para o Perfil', (tester) async {
    final app = _App(mine: fakeProfile('ana.fit', displayName: 'Ana'));
    await app.openProfileTab(tester);

    await tester.tap(find.text('Editar perfil'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Editar perfil'), findsOneWidget);

    await tester.enterText(_field('Bio (opcional)'), 'Agachamento é vida.');
    await tester.tap(find.text('Salvar perfil'));
    await tester.pumpAndSettle();

    expect(app.profiles.saved.last.bio, 'Agachamento é vida.');
    expect(find.widgetWithText(AppBar, 'Perfil'), findsOneWidget);
    expect(find.text('Agachamento é vida.'), findsOneWidget);
    expect(find.text('Perfil atualizado.'), findsOneWidget);
  });

  testWidgets('voltar da edição sem salvar leva ao Perfil', (tester) async {
    final app = _App(mine: fakeProfile('ana.fit'));
    await app.openProfileTab(tester);

    await tester.tap(find.text('Editar perfil'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Perfil'), findsOneWidget);
    expect(app.profiles.saved, isEmpty);
  });

  testWidgets('sem perfil, convida a criar e mostra o perfil criado',
      (tester) async {
    final app = _App();
    await app.openProfileTab(tester);

    expect(find.text('Crie seu perfil'), findsOneWidget);
    expect(find.text('Sair da conta'), findsOneWidget);

    await tester.tap(find.text('Criar perfil'));
    await tester.pumpAndSettle();
    await tester.enterText(_field('Nome de usuário'), 'Bia.Fit');
    await tester.tap(find.text('Criar perfil'));
    await tester.pumpAndSettle();

    expect(app.profiles.mine?.username, 'bia.fit');
    expect(find.widgetWithText(AppBar, 'Perfil'), findsOneWidget);
    expect(find.text('Crie seu perfil'), findsNothing);
    expect(find.text('@bia.fit'), findsOneWidget);
  });

  testWidgets('ver perfil público abre a página e volta para o Perfil',
      (tester) async {
    final app = _App(mine: fakeProfile('ana.fit', displayName: 'Ana'));
    await app.openProfileTab(tester);

    await tester.tap(find.text('Ver perfil público'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, '@ana.fit'), findsOneWidget);
    expect(find.text('Nenhum treino publicado ainda.'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Perfil'), findsOneWidget);
  });

  testWidgets('falha ao carregar o perfil ainda deixa sair da conta',
      (tester) async {
    final app = _App(mine: fakeProfile('ana.fit'))
      ..profiles.error = const ApiException('Servidor fora do ar.');
    await app.openProfileTab(tester);

    expect(find.text('Servidor fora do ar.'), findsOneWidget);
    expect(find.text('Tentar novamente'), findsOneWidget);

    app.profiles.error = null;
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
    expect(find.text('@ana.fit'), findsOneWidget);

    await tester.tap(find.text('Sair da conta'));
    await tester.pumpAndSettle();
    expect(app.auth.session, isFalse);
    expect(find.text('Entrar'), findsOneWidget);
  });
}

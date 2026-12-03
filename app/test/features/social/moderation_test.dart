// IA-01 — Agente de moderação no app: o comentário só é assinado depois de
// a API aprovar; `block` mostra o motivo e não publica nada; a foto recusada
// pelo agente mostra o motivo dado por ele; a tela mostra "Analisando
// conteúdo…" enquanto o agente trabalha.

import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlift/core/network/api_client.dart';
import 'package:openlift/core/network/api_exception.dart';
import 'package:openlift/core/nostr/nostr_kinds.dart';
import 'package:openlift/core/nostr/nostr_signer.dart';
import 'package:openlift/core/storage/secure_storage_service.dart';
import 'package:openlift/features/auth/data/auth_repository.dart';
import 'package:openlift/features/auth/data/nostr_identity_service.dart';
import 'package:openlift/features/dashboard/data/stats_repository.dart';
import 'package:openlift/features/social/data/comment_service.dart';
import 'package:openlift/features/social/data/moderation_repository.dart';
import 'package:openlift/features/social/data/nostr_relay_service.dart';
import 'package:openlift/features/social/data/photo_picker.dart';
import 'package:openlift/features/social/data/post_service.dart';
import 'package:openlift/features/social/data/profile_repository.dart';
import 'package:openlift/features/social/domain/comment.dart';
import 'package:openlift/features/workouts/data/workout_repository.dart';
import 'package:openlift/main.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_http_adapter.dart';
import '../../helpers/fake_moderation_repository.dart';
import '../../helpers/fake_nostr_relay_service.dart';
import '../../helpers/fake_profile_repository.dart';
import '../../helpers/fake_stats_repository.dart';
import '../../helpers/fake_workout_repository.dart';

final _target = CommentTarget(
  eventId: 'e' * 64,
  pubkey: NostrSigner.generate().publicKey,
  kind: NostrKinds.workoutRecord,
);

const _blocked = ModerationVerdict(
  decision: ModerationDecision.block,
  categories: ['harassment'],
  reason: 'O comentário ofende outra pessoa.',
);

class _Picker implements PhotoPicker {
  @override
  Future<PickedPhoto?> pick() async =>
      PickedPhoto(bytes: Uint8List.fromList([1]), name: 'f.jpg');
}

void main() {
  group('ModerationVerdict', () {
    test('lê a resposta da API', () {
      final verdict = ModerationVerdict.fromJson({
        'decision': 'block',
        'categories': ['nudity', 'sexual'],
        'reason': ' A foto mostra nudez. ',
      });
      expect(verdict.blocked, isTrue);
      expect(verdict.categories, ['nudity', 'sexual']);
      expect(verdict.reason, 'A foto mostra nudez.');
    });

    test('decisão desconhecida vira revisão, nunca aprovação', () {
      final verdict = ModerationVerdict.fromJson({'decision': 'talvez'});
      expect(verdict.decision, ModerationDecision.review);
      expect(verdict.blocked, isFalse);
    });

    test('bloqueio sem motivo ganha uma frase padrão', () {
      expect(const ContentBlockedException().message,
          ContentBlockedException.defaultMessage);
    });
  });

  group('ModerationRepository e ApiException', () {
    late FakeHttpAdapter adapter;
    late ApiClient client;

    ApiClient build(RequestHandler handler) {
      adapter = FakeHttpAdapter(handler);
      final dio = Dio(BaseOptions(baseUrl: 'http://api.test/api/v1'))
        ..httpClientAdapter = adapter;
      return client =
          ApiClient(storage: MemorySecureStorage(access: 'a'), dio: dio);
    }

    tearDown(() => client.dispose());

    test('envia texto e evento para /moderation/text', () async {
      final repository = ModerationRepository(
        api: build((_) => jsonResponse({
              'decision': 'approve',
              'categories': <String>[],
              'reason': '',
            })),
      );

      final verdict = await repository.checkText('Boa!', eventId: 'e' * 64);

      final request = adapter.requests.single;
      expect(request.method, 'POST');
      expect(request.path, '/moderation/text');
      expect(request.data, {'text': 'Boa!', 'event_id': 'e' * 64});
      expect(verdict.decision, ModerationDecision.approve);
    });

    test('muitas checagens (429) viram mensagem humana', () async {
      final repository = ModerationRepository(
        api: build((_) =>
            jsonResponse({'detail': 'x', 'code': 'rate_limited'}, status: 429)),
      );

      await expectLater(
        repository.checkText('oi'),
        throwsA(isA<ApiException>()
            .having((e) => e.message, 'message', contains('Aguarde'))),
      );
    });

    test('foto recusada pelo agente mostra o motivo dele', () async {
      final repository = ProfileRepository(
        api: build((_) => jsonResponse({
              'detail': 'A foto mostra nudez.',
              'code': 'inappropriate_content',
            }, status: 422)),
      );

      await expectLater(
        repository.uploadPhoto(Uint8List(1), 'f.jpg', caption: 'legenda'),
        throwsA(isA<ApiException>()
            .having((e) => e.message, 'message', 'A foto mostra nudez.')
            .having((e) => e.code, 'code', 'inappropriate_content')),
      );
      final form = adapter.requests.single.data as FormData;
      expect(Map.fromEntries(form.fields)['caption'], 'legenda');
    });

    test('outros 422 continuam com a mensagem do app', () async {
      final repository = ProfileRepository(
        api: build((_) => jsonResponse(
            {'detail': 'Arquivo vazio', 'code': 'empty_file'},
            status: 422)),
      );

      await expectLater(
        repository.uploadPhoto(Uint8List(1), 'f.jpg'),
        throwsA(isA<ApiException>().having((e) => e.message, 'message',
            'Não deu para usar essa foto. Tente outra.')),
      );
      final form = adapter.requests.single.data as FormData;
      expect(form.fields.where((f) => f.key == 'caption'), isEmpty);
    });
  });

  group('CommentService com o agente', () {
    late FakeNostrRelayService relays;
    late FakeModerationRepository moderation;
    late CommentService service;

    Future<void> build() async {
      final storage = MemorySecureStorage();
      final auth = FakeAuthRepository(session: true);
      final identity = NostrIdentityService(storage: storage);
      await identity.ensureIdentity(auth.userId);
      relays = FakeNostrRelayService();
      moderation = FakeModerationRepository();
      service = CommentService(
        auth: auth,
        identity: identity,
        relays: relays,
        moderation: moderation,
      );
    }

    test('aprovado: analisa antes e depois publica', () async {
      await build();
      final stages = <PublishStage>[];

      await service.publish(_target, '  Monstro! ', onStage: stages.add);

      expect(moderation.checked.single, ('Monstro!', _target.eventId));
      expect(stages, [PublishStage.analyzing, PublishStage.publishing]);
      expect(relays.sent.single.single.kind, NostrKinds.comment);
    });

    test('revisão também publica', () async {
      await build();
      moderation.verdict =
          const ModerationVerdict(decision: ModerationDecision.review);

      await service.publish(_target, 'compre já');

      expect(relays.sent, hasLength(1));
    });

    test('bloqueado: nada é assinado nem publicado', () async {
      await build();
      moderation.verdict = _blocked;
      final stages = <PublishStage>[];

      await expectLater(
        service.publish(_target, 'texto ofensivo', onStage: stages.add),
        throwsA(isA<ContentBlockedException>().having(
            (e) => e.message, 'message', 'O comentário ofende outra pessoa.')),
      );
      expect(relays.sent, isEmpty);
      expect(stages, [PublishStage.analyzing]);
    });

    test('API fora do ar: não publica sem análise', () async {
      await build();
      moderation.error = const ApiException('Sem conexão.');

      await expectLater(
        service.publish(_target, 'oi'),
        throwsA(isA<ApiException>()),
      );
      expect(relays.sent, isEmpty);
    });
  });

  group('PostService com o agente', () {
    test('legenda vai para a análise e as etapas são avisadas', () async {
      final storage = MemorySecureStorage();
      final auth = FakeAuthRepository(session: true);
      final identity = NostrIdentityService(storage: storage);
      await identity.ensureIdentity(auth.userId);
      final profiles = FakeProfileRepository();
      final relays = FakeNostrRelayService();
      final service = PostService(
        profiles: profiles,
        auth: auth,
        identity: identity,
        relays: relays,
      );
      final stages = <PublishStage>[];

      await service.publish(
        PickedPhoto(bytes: Uint8List.fromList([1]), name: 'f.jpg'),
        'Peito pago',
        onStage: stages.add,
      );

      expect(profiles.captions, ['Peito pago']);
      expect(stages, [PublishStage.analyzing, PublishStage.publishing]);
    });
  });

  group('telas', () {
    late FakeNostrRelayService relays;
    late FakeProfileRepository profiles;
    late FakeModerationRepository moderation;

    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final storage = MemorySecureStorage();
      final auth = FakeAuthRepository(session: true);
      final own = await NostrIdentityService(storage: storage)
          .ensureIdentity(auth.userId);
      relays = FakeNostrRelayService();
      moderation = FakeModerationRepository();
      profiles = FakeProfileRepository(
        mine: fakeProfile('eu.mesmo', pubkey: own.publicKeyHex),
      )..myPubkey = own.publicKeyHex;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(auth),
            statsRepositoryProvider.overrideWithValue(FakeStatsRepository()),
            workoutRepositoryProvider
                .overrideWithValue(FakeWorkoutRepository()),
            secureStorageServiceProvider.overrideWithValue(storage),
            nostrRelayServiceProvider.overrideWithValue(relays),
            profileRepositoryProvider.overrideWithValue(profiles),
            photoPickerProvider.overrideWithValue(_Picker()),
            moderationRepositoryProvider.overrideWithValue(moderation),
          ],
          child: const OpenLiftApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Social'));
      await tester.pumpAndSettle();
    }

    Future<void> publishPhoto(WidgetTester tester) async {
      await tester.tap(find.text('Nova postagem'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Escolher foto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Publicar'));
      await tester.pumpAndSettle();
    }

    Finder field() => find.widgetWithText(TextField, 'Escreva um comentário');

    testWidgets('comentário bloqueado mostra o motivo e não publica',
        (tester) async {
      await open(tester);
      await publishPhoto(tester);
      final sentBefore = relays.sent.length;
      await tester.tap(find.byTooltip('Comentários'));
      await tester.pumpAndSettle();

      moderation.verdict = _blocked;
      moderation.gate = Completer<void>();
      await tester.enterText(field(), 'texto ofensivo');
      await tester.tap(find.byTooltip('Enviar comentário'));
      await tester.pump();

      expect(find.text('Analisando conteúdo…'), findsOneWidget);

      moderation.gate!.complete();
      await tester.pumpAndSettle();

      expect(find.text('O comentário ofende outra pessoa.'), findsOneWidget);
      expect(find.text('Analisando conteúdo…'), findsNothing);
      expect(relays.sent, hasLength(sentBefore));
      expect(find.text('Ninguém comentou ainda. Seja a primeira pessoa.'),
          findsOneWidget);
      // O texto fica no campo para a pessoa poder corrigir.
      expect(find.text('texto ofensivo'), findsOneWidget);
    });

    testWidgets('comentário aprovado é publicado', (tester) async {
      await open(tester);
      await publishPhoto(tester);
      await tester.tap(find.byTooltip('Comentários'));
      await tester.pumpAndSettle();

      await tester.enterText(field(), 'Esse shape tá monstro');
      await tester.tap(find.byTooltip('Enviar comentário'));
      await tester.pumpAndSettle();

      expect(moderation.checked.single.$1, 'Esse shape tá monstro');
      expect(relays.sent.last.single.kind, NostrKinds.comment);
    });

    testWidgets('foto recusada pelo agente mostra o motivo', (tester) async {
      await open(tester);
      profiles.blockReason = 'A foto mostra nudez.';

      await publishPhoto(tester);

      expect(find.text('A foto mostra nudez.'), findsOneWidget);
      expect(find.text('Foto publicada.'), findsNothing);
      expect(relays.sent, isEmpty);
    });
  });
}

// IA-01 — Agente de moderação (ADR-0013, proposto).
//
// Antes de assinar um comentário (`kind 1111`), o app pergunta à API se o
// texto pode ser publicado:
//   POST /moderation/text {text, event_id?} -> {decision, categories, reason}
//
// `block` não publica e mostra o motivo; `approve` e `review` publicam (o
// `review` fica registrado no servidor para alguém olhar depois). O
// comentário não passa pelo backend, então quem respeita o `block` é o app.

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import 'profile_repository.dart' show moderationTimeout;

enum ModerationDecision { approve, review, block }

class ModerationVerdict {
  const ModerationVerdict({
    required this.decision,
    this.categories = const [],
    this.reason = '',
  });

  factory ModerationVerdict.fromJson(Map<String, dynamic> json) {
    final decision = ModerationDecision.values.firstWhere(
      (d) => d.name == json['decision'],
      // Valor desconhecido nunca libera sem análise: trata como revisão.
      orElse: () => ModerationDecision.review,
    );
    return ModerationVerdict(
      decision: decision,
      categories: [
        for (final c in (json['categories'] as List? ?? const [])) '$c',
      ],
      reason: (json['reason'] as String? ?? '').trim(),
    );
  }

  final ModerationDecision decision;
  final List<String> categories;
  final String reason;

  bool get blocked => decision == ModerationDecision.block;
}

/// O agente recusou o conteúdo. A [message] é o motivo, pronta para a tela.
class ContentBlockedException implements Exception {
  const ContentBlockedException([String reason = ''])
      : message = reason == '' ? defaultMessage : reason;

  static const String defaultMessage =
      'Esse conteúdo não segue as regras da comunidade do OpenLift.';

  final String message;

  @override
  String toString() => message;
}

/// Etapas de uma publicação que passa pelo agente, para a tela mostrar.
enum PublishStage { analyzing, publishing }

extension PublishStageLabel on PublishStage {
  String get label => switch (this) {
        PublishStage.analyzing => 'Analisando conteúdo…',
        PublishStage.publishing => 'Publicando…',
      };
}

class ModerationRepository {
  ModerationRepository({required ApiClient api}) : _api = api;

  final ApiClient _api;

  static const Map<int, String> _errors = {
    422:
        'Esse texto não pode ser analisado. Confira o tamanho e tente de novo.',
    429: 'Muitos envios seguidos. Aguarde um instante e tente de novo.',
  };

  Future<ModerationVerdict> checkText(String text, {String? eventId}) async {
    try {
      final response = await _api.dio.post<dynamic>(
        '/moderation/text',
        data: {
          'text': text,
          if (eventId != null) 'event_id': eventId,
        },
        options: Options(receiveTimeout: moderationTimeout),
      );
      return ModerationVerdict.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDio(e, overrides: _errors);
    } on ApiException {
      rethrow;
    } on Object {
      throw const ApiException('Resposta inesperada do servidor.');
    }
  }
}

final moderationRepositoryProvider = Provider<ModerationRepository>(
  (ref) => ModerationRepository(api: ref.watch(apiClientProvider)),
);

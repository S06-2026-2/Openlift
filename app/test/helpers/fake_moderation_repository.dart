// Helper de teste: agente de moderação em memória (IA-01), sem rede. A
// decisão é programada pelo teste; [gate] segura a resposta para o teste
// ver o estado "Analisando conteúdo…".

import 'dart:async';

import 'package:openlift/core/network/api_exception.dart';
import 'package:openlift/features/social/data/moderation_repository.dart';

class FakeModerationRepository implements ModerationRepository {
  FakeModerationRepository({
    this.verdict =
        const ModerationVerdict(decision: ModerationDecision.approve),
  });

  ModerationVerdict verdict;

  /// Se definido, toda chamada falha com ele (ex.: API fora do ar).
  ApiException? error;

  /// Se definido, a resposta só sai quando ele completar.
  Completer<void>? gate;

  /// Textos analisados, com o evento comentado.
  final List<(String, String?)> checked = [];

  @override
  Future<ModerationVerdict> checkText(String text, {String? eventId}) async {
    checked.add((text, eventId));
    final wait = gate;
    if (wait != null) await wait.future;
    final failure = error;
    if (failure != null) throw failure;
    return verdict;
  }
}

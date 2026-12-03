// Perfis da rede social na API (ADR-0012) e envio de fotos.
//
// Contrato, base /api/v1:
//   GET  /me/profile                    -> ProfileOut | 404 (ainda sem perfil)
//   PUT  /me/profile {username, ...}    -> ProfileOut | 409 username_taken
//   GET  /profiles/availability?username -> {username, available}
//   GET  /profiles/search?q             -> [ProfileOut]
//   GET  /profiles?pubkeys=a&pubkeys=b  -> [ProfileOut]
//   GET  /profiles/{username}           -> ProfileOut | 404
//   POST /media (multipart "file", "caption") -> {url, mime_type, width, height, size_bytes, sha256}
//        | 422 inappropriate_content (o agente de moderação recusou; motivo em `detail`)

import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../domain/media_model.dart';
import '../domain/profile_model.dart';

/// Tempo de resposta para chamadas que passam pelo agente de moderação.
const Duration moderationTimeout = Duration(seconds: 30);

class ProfileRepository {
  ProfileRepository({required ApiClient api}) : _api = api;

  final ApiClient _api;

  static const Map<int, String> _errors = {
    404: 'Perfil não encontrado.',
    409: 'Esse nome de usuário já está em uso.',
    422: 'Confira o nome de usuário: 3 a 20 letras sem acento, números, '
        '_ ou ponto.',
  };

  static const Map<int, String> _mediaErrors = {
    413: 'A foto pode ter no máximo 5 MB.',
    415: 'Envie uma foto em JPEG, PNG ou WebP.',
    422: 'Não deu para usar essa foto. Tente outra.',
  };

  /// O próprio perfil, ou `null` se a pessoa ainda não criou.
  Future<SocialProfile?> fetchMine() {
    return _guard(() async {
      try {
        final response = await _api.dio.get<dynamic>('/me/profile');
        return SocialProfile.fromJson(response.data as Map<String, dynamic>);
      } on DioException catch (e) {
        if (e.response?.statusCode == 404) return null;
        rethrow;
      }
    });
  }

  Future<SocialProfile> saveMine(ProfileInput input) {
    return _guard(() async {
      final response = await _api.dio.put<dynamic>(
        '/me/profile',
        data: input.toJson(),
      );
      return SocialProfile.fromJson(response.data as Map<String, dynamic>);
    }, errors: {
      ..._errors,
      409: 'Esse nome de usuário já está em uso. Escolha outro.',
    });
  }

  Future<bool> isAvailable(String username) {
    return _guard(() async {
      final response = await _api.dio.get<dynamic>(
        '/profiles/availability',
        queryParameters: {'username': normalizeUsername(username)},
      );
      return (response.data as Map<String, dynamic>)['available'] == true;
    });
  }

  Future<List<SocialProfile>> search(String query) {
    return _guard(() async {
      final response = await _api.dio.get<dynamic>(
        '/profiles/search',
        queryParameters: {'q': query.trim()},
      );
      return _profiles(response.data);
    });
  }

  /// Perfis das chaves [pubkeys] (hex). Quem não tem perfil fica de fora.
  Future<List<SocialProfile>> byPubkeys(List<String> pubkeys) {
    if (pubkeys.isEmpty) return Future.value(const []);
    return _guard(() async {
      final profiles = <SocialProfile>[];
      for (var i = 0; i < pubkeys.length; i += 100) {
        final chunk = pubkeys.sublist(
          i,
          i + 100 > pubkeys.length ? pubkeys.length : i + 100,
        );
        final response = await _api.dio.get<dynamic>(
          '/profiles',
          queryParameters: {'pubkeys': chunk},
          options: Options(listFormat: ListFormat.multi),
        );
        profiles.addAll(_profiles(response.data));
      }
      return profiles;
    });
  }

  Future<SocialProfile> byUsername(String username) {
    return _guard(() async {
      final response = await _api.dio.get<dynamic>(
        '/profiles/${Uri.encodeComponent(normalizeUsername(username))}',
      );
      return SocialProfile.fromJson(response.data as Map<String, dynamic>);
    });
  }

  /// Envia a foto. A foto e a [caption] passam pelo agente de moderação
  /// (IA-01); se ele recusar, a [ApiException] traz o motivo dado por ele.
  Future<UploadedMedia> uploadPhoto(
    Uint8List bytes,
    String filename, {
    String? caption,
  }) {
    return _guard(() async {
      final clean = caption?.trim() ?? '';
      final response = await _api.dio.post<dynamic>(
        '/media',
        data: FormData.fromMap({
          'file': MultipartFile.fromBytes(bytes, filename: filename),
          if (clean.isNotEmpty) 'caption': clean,
        }),
        // A análise do agente leva alguns segundos além do envio.
        options: Options(receiveTimeout: moderationTimeout),
      );
      return UploadedMedia.fromJson(response.data as Map<String, dynamic>);
    }, errors: _mediaErrors);
  }

  static List<SocialProfile> _profiles(Object? data) {
    if (data is! List) throw const FormatException('Lista esperada');
    return [
      for (final item in data)
        SocialProfile.fromJson(item as Map<String, dynamic>),
    ];
  }

  Future<T> _guard<T>(
    Future<T> Function() action, {
    Map<int, String> errors = _errors,
  }) async {
    try {
      return await action();
    } on DioException catch (e) {
      throw ApiException.fromDio(e, overrides: errors);
    } on ApiException {
      rethrow;
    } on Object {
      throw const ApiException('Resposta inesperada do servidor.');
    }
  }
}

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepository(api: ref.watch(apiClientProvider)),
);

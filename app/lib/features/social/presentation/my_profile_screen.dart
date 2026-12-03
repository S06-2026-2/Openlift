// Aba Perfil: o próprio perfil da rede social (ADR-0012), o ID público e a
// conta (configurações avançadas e sair).
//
// - Sem perfil ainda: convite para criar (abre o mesmo formulário da Social);
// - Com perfil: cabeçalho (foto, nome, bio, NIP-05), Editar e Ver perfil
//   público;
// - Sempre: "Seu ID" e a seção Conta, mesmo se o perfil não carregar, para a
//   pessoa nunca ficar sem conseguir sair.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_routes.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/page_layout.dart';
import '../../../shared/widgets/theme_toggle_button.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../auth/presentation/widgets/import_identity_sheet.dart';
import '../domain/profile_model.dart';
import 'network_feed_controller.dart';
import 'network_workouts_view.dart';
import 'profile_controller.dart';
import 'profile_screens.dart';

class MyProfileScreen extends ConsumerWidget {
  const MyProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(myProfileProvider);
    final own = ref.watch(ownIdentityProvider).valueOrNull;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Perfil'),
        actions: const [ThemeToggleButton(), SizedBox(width: 8)],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) => ListView(
          padding: pagePadding(constraints, top: 24),
          children: [
            profile.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: LinearProgressIndicator(minHeight: 2),
              ),
              error: (error, _) => _ProfileError(
                message: profileErrorMessage(error),
                onRetry: () => ref.invalidate(myProfileProvider),
              ),
              data: (mine) => mine == null
                  ? const _CreateProfileCard()
                  : _OwnProfileHeader(profile: mine),
            ),
            if (own != null) ...[
              const SizedBox(height: 24),
              OwnIdentityCard(npub: own.npub),
            ],
            const SizedBox(height: 28),
            const SectionLabel('Conta'),
            const SizedBox(height: 12),
            const _AccountActions(),
          ],
        ),
      ),
    );
  }
}

class _OwnProfileHeader extends StatelessWidget {
  const _OwnProfileHeader({required this.profile});

  final SocialProfile profile;

  @override
  Widget build(BuildContext context) {
    return ProfileHeader(
      profile: profile,
      action: Wrap(
        spacing: 12,
        runSpacing: 8,
        children: [
          AppButton(
            label: 'Editar perfil',
            icon: Icons.edit_rounded,
            variant: AppButtonVariant.secondary,
            isFullWidth: false,
            onPressed: () => context.go(AppRoutes.profileEditFromProfile),
          ),
          AppButton(
            label: 'Ver perfil público',
            icon: Icons.public_rounded,
            variant: AppButtonVariant.secondary,
            isFullWidth: false,
            onPressed: () =>
                context.go(AppRoutes.personFromProfile(profile.username)),
          ),
        ],
      ),
    );
  }
}

class _CreateProfileCard extends StatelessWidget {
  const _CreateProfileCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Crie seu perfil', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Escolha um nome de usuário, foto e bio para postar, '
              'compartilhar treinos e ser encontrado na rede.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            AppButton(
              label: 'Criar perfil',
              icon: Icons.person_add_alt_rounded,
              isFullWidth: false,
              onPressed: () => context.go(AppRoutes.profileEditFromProfile),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileError extends StatelessWidget {
  const _ProfileError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message, style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: 12),
            AppButton(
              label: 'Tentar novamente',
              icon: Icons.refresh_rounded,
              variant: AppButtonVariant.secondary,
              isFullWidth: false,
              onPressed: onRetry,
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountActions extends ConsumerWidget {
  const _AccountActions();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // Caminho avançado (RF-04), propositalmente discreto (ADR-0005).
          ListTile(
            leading: const Icon(Icons.tune_rounded),
            title: const Text('Configurações avançadas'),
            subtitle: const Text('Usar uma identidade NOSTR que você já tem'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () async {
              final messenger = ScaffoldMessenger.of(context);
              final imported = await showImportIdentitySheet(context);
              if (imported == true) {
                ref.invalidate(ownIdentityProvider);
                messenger.showSnackBar(
                  const SnackBar(content: Text('Identidade NOSTR atualizada.')),
                );
              }
            },
          ),
          const Divider(height: 1),
          ListTile(
            leading: Icon(
              Icons.logout_rounded,
              color: Theme.of(context).colorScheme.error,
            ),
            title: const Text('Sair da conta'),
            onTap: () => ref.read(authControllerProvider.notifier).signOut(),
          ),
        ],
      ),
    );
  }
}

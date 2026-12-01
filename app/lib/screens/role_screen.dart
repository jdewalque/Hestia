import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../theme.dart';

/// Premier lancement : le téléphone sert-il au porteur du bijou, ou à un
/// proche qui reçoit ses alertes ?
class RoleScreen extends StatelessWidget {
  const RoleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final state = AppScope.of(context);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 40, 20, 20),
          children: [
            const Icon(Icons.favorite, size: 88, color: brand),
            const SizedBox(height: 20),
            Text(
              'Bienvenue',
              style: text.headlineMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              "Comment allez-vous utiliser l'application ?",
              style: text.bodyLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            _RoleCard(
              icon: Icons.diamond_outlined,
              title: 'Je porte le bijou',
              text: "Régler mon bijou et choisir qui prévenir si j'appuie sur son bouton.",
              onTap: () => state.chooseRole(Role.wearer),
            ),
            const SizedBox(height: 16),
            _RoleCard(
              icon: Icons.notifications_active,
              title: "Je veux recevoir les alertes d'un proche",
              text: "Je n'ai pas de bijou. Je serai prévenu sur ce téléphone si mon proche appuie sur le sien.",
              onTap: () => state.chooseRole(Role.caregiver),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({
    required this.icon,
    required this.title,
    required this.text,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Icon(icon, size: 48, color: brand),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.titleMedium),
                    const SizedBox(height: 4),
                    Text(text, style: theme.bodyMedium),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, size: 36, color: ink),
            ],
          ),
        ),
      ),
    );
  }
}

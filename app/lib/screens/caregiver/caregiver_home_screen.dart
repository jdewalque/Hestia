import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../caregiver_state.dart';
import '../../cloud/cloud_models.dart';
import '../../cloud/push.dart';
import '../../theme.dart';
import '../common.dart';
import 'alert_screen.dart';
import 'join_screen.dart';

/// Accueil d'un proche : personnes suivies et dernières alertes.
class CaregiverHomeScreen extends StatelessWidget {
  const CaregiverHomeScreen({super.key});

  static void openAlert(BuildContext context, CircleAlert alert) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => AlertScreen(alert: alert)),
    );
  }

  Future<void> _unfollow(BuildContext context, Followed person) async {
    final state = CaregiverScope.of(context);
    final ok = await confirm(
      context,
      title: 'Ne plus suivre ${person.name} ?',
      message: 'Vous ne recevrez plus ses alertes sur ce téléphone.',
      yes: 'Oui, ne plus suivre',
    );
    if (!ok) return;
    try {
      await state.unfollow(person);
    } catch (e) {
      if (context.mounted) showMessage(context, describeError(e));
    }
  }

  Future<void> _becomeWearer(BuildContext context) async {
    final app = AppScope.of(context);
    final ok = await confirm(
      context,
      title: 'Vous portez un bijou ?',
      message: 'Ce téléphone servira à régler votre bijou. Il ne recevra plus les alertes de vos proches.',
      yes: 'Oui, je porte un bijou',
    );
    if (!ok) return;
    try {
      await app.chooseRole(Role.wearer);
    } catch (e) {
      if (context.mounted) showMessage(context, describeError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final state = CaregiverScope.of(context);
    final unseen = state.unseenAlert;

    return Scaffold(
      appBar: AppBar(title: const Text('Mes proches')),
      body: PageBody(
        onRefresh: state.refresh,
        actions: [
          if (state.available)
            FilledButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const JoinScreen()),
              ),
              icon: const Icon(Icons.person_add),
              label: const Text('Ajouter un proche'),
            ),
        ],
        children: [
          if (!state.available) ...[
            const Notice(
              icon: Icons.cloud_off,
              color: warnOrange,
              text: "Cette version de l'application n'est pas reliée au service d'alertes : elle ne peut pas recevoir d'alertes.",
            ),
            const SizedBox(height: 16),
          ],
          if (unseen != null) ...[
            _AlertBanner(alert: unseen, onOpen: () => openAlert(context, unseen)),
            const SizedBox(height: 16),
          ],
          ..._notificationNotice(context, state),
          if (state.offline) ...[
            Text(
              'Pas de connexion : voici les dernières informations connues.',
              style: text.bodyMedium?.copyWith(color: warnOrange),
            ),
            const SizedBox(height: 16),
          ],
          if (state.followed.isEmpty)
            Text(
              "Vous ne suivez encore personne.\n\nDemandez à votre proche de vous inviter depuis son application Hestia : « Mes contacts d'urgence », puis « Inviter sur l'application ». Il vous enverra un code à saisir ici.",
              style: text.bodyLarge,
            )
          else ...[
            Text('Vous recevez les alertes de :', style: text.titleMedium),
            const SizedBox(height: 12),
            for (final person in state.followed) ...[
              _FollowedCard(
                person: person,
                onUnfollow: () => _unfollow(context, person),
              ),
              const SizedBox(height: 12),
            ],
          ],
          if (state.alerts.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Dernières alertes', style: text.titleMedium),
            const SizedBox(height: 12),
            for (final alert in state.alerts.take(10)) ...[
              _AlertTile(alert: alert, onTap: () => openAlert(context, alert)),
              const SizedBox(height: 12),
            ],
          ],
          const SizedBox(height: 12),
          Center(
            child: TextButton(
              onPressed: () => _becomeWearer(context),
              child: const Text('Je porte moi-même un bijou'),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _notificationNotice(BuildContext context, CaregiverState state) {
    final String message;
    Widget? action;
    switch (state.pushStatus) {
      case null || PushStatus.enabled:
        return const [];
      case PushStatus.denied:
        message = 'Les notifications sont bloquées : vous ne serez pas prévenu tout de suite. Autorisez-les dans les réglages du téléphone.';
        action = TextButton(
          onPressed: state.retryNotifications,
          child: const Text('Réessayer'),
        );
      case PushStatus.unavailable:
        message = "Ce téléphone ne peut pas encore recevoir les alertes en notification. Ouvrez l'application pour voir les dernières alertes. Votre proche vous prévient aussi par SMS.";
    }
    return [
      Notice(
        icon: Icons.notifications_off,
        color: warnOrange,
        text: message,
        action: action,
      ),
      const SizedBox(height: 16),
    ];
  }
}

class _AlertBanner extends StatelessWidget {
  const _AlertBanner({required this.alert, required this.onOpen});

  final CircleAlert alert;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final color = alert.test ? brand : alertRed;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                alert.test ? Icons.science : Icons.warning_rounded,
                size: 40,
                color: Colors.white,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  alert.test
                      ? 'Alerte de test de ${alert.wearer}'
                      : "${alert.wearer} a besoin d'aide",
                  style: text.titleLarge?.copyWith(color: Colors.white),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Alerte reçue ${describeTime(alert.receivedAt)}.',
            style: text.bodyLarge?.copyWith(color: Colors.white),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: onOpen,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: color,
            ),
            child: const Text("Voir l'alerte"),
          ),
        ],
      ),
    );
  }
}

class _FollowedCard extends StatelessWidget {
  const _FollowedCard({required this.person, required this.onUnfollow});

  final Followed person;
  final VoidCallback onUnfollow;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final since = person.since;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 8, 16),
        child: Row(
          children: [
            const Icon(Icons.person, size: 40, color: brand),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    person.name.isEmpty ? 'Votre proche' : person.name,
                    style: text.titleMedium,
                  ),
                  Text(
                    'Depuis le ${since.day.toString().padLeft(2, '0')}/'
                    '${since.month.toString().padLeft(2, '0')}/${since.year}',
                    style: text.bodyMedium,
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: onUnfollow,
              style: TextButton.styleFrom(foregroundColor: alertRed),
              child: const Text('Ne plus suivre'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AlertTile extends StatelessWidget {
  const _AlertTile({required this.alert, required this.onTap});

  final CircleAlert alert;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Row(
            children: [
              Icon(
                alert.test ? Icons.science : Icons.warning_rounded,
                size: 36,
                color: alert.test ? brand : alertRed,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      alert.test ? '${alert.wearer} (essai)' : alert.wearer,
                      style: text.titleMedium,
                    ),
                    Text(describeTime(alert.receivedAt), style: text.bodyMedium),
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

import 'package:material_ui/material_ui.dart';

import '../cloud/hestia_api.dart';
import '../jewel/jewel_link.dart';

/// Explique une erreur en français simple, avec ce qu'il faut faire.
String describeError(Object error) {
  if (error is CloudException) {
    return switch (error.error) {
      CloudError.network => "Pas de connexion à Internet. Vérifiez le Wi-Fi ou les données mobiles du téléphone, puis réessayez.",
      CloudError.invalidCode => "Ce code n'est pas valable. Il a peut-être expiré (il dure 7 jours) ou déjà servi : demandez-en un nouveau à votre proche.",
      CloudError.server => "Le service d'alertes ne répond pas correctement. Réessayez dans quelques minutes.",
    };
  }
  if (error is! JewelException) {
    return "Une erreur s'est produite. Veuillez réessayer.";
  }
  return switch (error.error) {
    JewelError.bluetoothOff => "Le Bluetooth de ce téléphone est éteint. Activez-le dans les réglages du téléphone, puis réessayez.",
    JewelError.permission => "L'application n'a pas l'autorisation d'utiliser le Bluetooth. Autorisez-la dans les réglages du téléphone, puis réessayez.",
    JewelError.notFound => "Aucun bijou trouvé. Vérifiez qu'il est allumé et tout près du téléphone, puis réessayez.",
    JewelError.notConnected =>
      "Le bijou est hors de portée. Approchez-le du téléphone, puis réessayez.",
    JewelError.timeout =>
      "Le bijou n'a pas répondu. Approchez-le du téléphone, puis réessayez.",
    JewelError.noNetwork => "Le bijou ne capte pas le réseau mobile. Déplacez-vous près d'une fenêtre ou à l'extérieur, puis réessayez.",
    JewelError.noContact => "Le bijou n'a encore aucun contact d'urgence. Ajoutez-en un, puis réessayez.",
    JewelError.sendFailed => "Le bijou n'a pas réussi à envoyer l'alerte. Déplacez-vous près d'une fenêtre ou à l'extérieur, puis réessayez.",
    JewelError.busy =>
      "Le bijou envoie déjà une alerte. Attendez une minute, puis réessayez.",
    JewelError.rejected =>
      "Le bijou n'a pas pu effectuer cette action. Veuillez réessayer.",
  };
}

/// Affiche un message qui reste à l'écran jusqu'à ce que l'utilisateur
/// appuie sur « OK » : il a tout le temps de le lire.
Future<void> showMessage(BuildContext context, String text) {
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      content: Text(text),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

/// Demande une confirmation avec deux gros boutons explicites.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String yes,
  String no = 'Annuler',
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      actions: [
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(yes),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(no),
            ),
          ],
        ),
      ],
    ),
  );
  return result ?? false;
}

/// « à l'instant », « il y a 5 min », « aujourd'hui à 14:05 », « hier à
/// 9:30 », « le 12/11 à 14:05 ».
String describeTime(DateTime time, {DateTime? now}) {
  now ??= DateTime.now();
  final elapsed = now.difference(time);
  if (elapsed < const Duration(minutes: 1)) return "à l'instant";
  if (elapsed < const Duration(hours: 1)) return 'il y a ${elapsed.inMinutes} min';
  final clock = '${time.hour}:${time.minute.toString().padLeft(2, '0')}';
  final day = DateTime(time.year, time.month, time.day);
  final days = DateTime(now.year, now.month, now.day).difference(day).inDays;
  if (days == 0) return "aujourd'hui à $clock";
  if (days == 1) return 'hier à $clock';
  final date = '${time.day.toString().padLeft(2, '0')}/${time.month.toString().padLeft(2, '0')}';
  return 'le $date à $clock';
}

/// « 7 min », « 1 h 05 », « 2 jours », comme les SMS du bijou.
String describeDuration(Duration d) {
  if (d < const Duration(minutes: 1)) return "moins d'une minute";
  if (d < const Duration(hours: 1)) return '${d.inMinutes} min';
  if (d < const Duration(days: 1)) {
    return '${d.inHours} h ${(d.inMinutes % 60).toString().padLeft(2, '0')}';
  }
  return d.inDays == 1 ? '1 jour' : '${d.inDays} jours';
}

/// Page standard : contenu défilant et boutons d'action fixés en bas.
/// Avec [onRefresh], tirer la page vers le bas la met à jour.
class PageBody extends StatelessWidget {
  const PageBody({
    super.key,
    required this.children,
    this.actions = const [],
    this.onRefresh,
  });

  final List<Widget> children;
  final List<Widget> actions;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    Widget list = ListView(
      physics: onRefresh == null ? null : const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      children: children,
    );
    if (onRefresh != null) {
      list = RefreshIndicator(onRefresh: onRefresh!, child: list);
    }
    return SafeArea(
      child: Column(
        children: [
          Expanded(child: list),
          if (actions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Column(
                children: [
                  for (final (i, action) in actions.indexed) ...[
                    if (i > 0) const SizedBox(height: 12),
                    action,
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Encadré d'avertissement ou d'information, avec une action facultative.
class Notice extends StatelessWidget {
  const Notice({
    super.key,
    required this.icon,
    required this.color,
    required this.text,
    this.action,
  });

  final IconData icon;
  final Color color;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1E0),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color, width: 1.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 34, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text, style: Theme.of(context).textTheme.bodyMedium),
                ?action,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

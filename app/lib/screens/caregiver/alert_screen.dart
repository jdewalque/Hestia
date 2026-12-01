import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../caregiver_state.dart';
import '../../cloud/cloud_models.dart';
import '../../theme.dart';
import '../common.dart';

/// Une alerte reçue : qui, quand, où, et que faire.
class AlertScreen extends StatefulWidget {
  const AlertScreen({super.key, required this.alert});

  final CircleAlert alert;

  @override
  State<AlertScreen> createState() => _AlertScreenState();
}

class _AlertScreenState extends State<AlertScreen> {
  bool _marked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_marked) return;
    _marked = true;
    final state = CaregiverScope.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) => state.markSeen(widget.alert));
  }

  Future<void> _open(Uri url, String failure) async {
    var opened = false;
    try {
      opened = await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Traité comme un échec ci-dessous.
    }
    if (!opened && mounted) await showMessage(context, failure);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final alert = widget.alert;
    final position = alert.position;
    final color = alert.test ? brand : alertRed;
    final message = alert.message.isEmpty
        ? "${alert.wearer} a appuyé sur son bouton d'urgence et a besoin d'aide."
        : alert.message;

    return Scaffold(
      appBar: AppBar(title: Text(alert.test ? 'Alerte de test' : 'Alerte')),
      body: PageBody(
        actions: [
          if (position != null)
            FilledButton.icon(
              onPressed: () => _open(
                position.mapUrl,
                "Impossible d'ouvrir la carte sur ce téléphone.",
              ),
              icon: const Icon(Icons.map),
              label: const Text('Voir sur la carte'),
            ),
          if (!alert.test)
            OutlinedButton.icon(
              onPressed: () => _open(
                Uri(scheme: 'tel', path: '112'),
                "Impossible d'appeler depuis ce téléphone. Composez le 112.",
              ),
              icon: const Icon(Icons.phone),
              label: const Text('Appeler les secours (112)'),
            ),
        ],
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                Icon(
                  alert.test ? Icons.science : Icons.warning_rounded,
                  size: 56,
                  color: Colors.white,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        alert.test
                            ? "Essai de ${alert.wearer}, pas d'urgence"
                            : "${alert.wearer} a besoin d'aide",
                        style: text.titleLarge?.copyWith(color: Colors.white),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Alerte reçue ${describeTime(alert.receivedAt)}',
                        style: text.bodyLarge?.copyWith(color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _Line(icon: Icons.chat_bubble_outline, text: message),
          const SizedBox(height: 16),
          _Line(icon: Icons.place, text: _describePosition(position)),
          if (alert.battery != null) ...[
            const SizedBox(height: 16),
            _Line(
              icon: alert.battery! <= 20 ? Icons.battery_alert : Icons.battery_full,
              text: 'Batterie du bijou : ${alert.battery} %',
            ),
          ],
        ],
      ),
    );
  }

  static String _describePosition(AlertPosition? position) {
    if (position == null) {
      return "Position inconnue : le bijou n'a pas pu se localiser.";
    }
    final accuracy = position.accuracy;
    final margin = accuracy == null
        ? ''
        : accuracy >= 1000
        ? ', à environ ${(accuracy / 1000).round()} km près'
        : ', à environ ${accuracy.round().clamp(1, 999)} m près';
    if (position.age > Duration.zero) {
      return "Dernière position connue, relevée ${describeDuration(position.age)} avant l'alerte$margin.";
    }
    return "Position au moment de l'alerte$margin.";
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 30, color: ink),
        const SizedBox(width: 12),
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.bodyLarge),
        ),
      ],
    );
  }
}

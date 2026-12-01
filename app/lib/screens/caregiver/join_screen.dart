import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../caregiver_state.dart';
import '../common.dart';

/// Saisie du code d'invitation reçu d'un proche.
class JoinScreen extends StatefulWidget {
  const JoinScreen({super.key});

  @override
  State<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends State<JoinScreen> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  bool _busy = false;

  static String _clean(String raw) =>
      raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final person = await CaregiverScope.of(context).join(_clean(_code.text));
      if (!mounted) return;
      await showMessage(
        context,
        "C'est fait : vous recevrez les alertes de ${person.name.isEmpty ? 'votre proche' : person.name} sur ce téléphone.",
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) await showMessage(context, describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Ajouter un proche')),
      body: Form(
        key: _formKey,
        child: PageBody(
          actions: [
            FilledButton(
              onPressed: _busy ? null : _join,
              child: Text(_busy ? 'Vérification…' : 'Valider'),
            ),
          ],
          children: [
            Text(
              'Entrez le code de 8 caractères que votre proche vous a envoyé.',
              style: text.bodyLarge,
            ),
            const SizedBox(height: 24),
            TextFormField(
              controller: _code,
              autofocus: true,
              enabled: !_busy,
              textAlign: TextAlign.center,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              enableSuggestions: false,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9\- ]')),
                LengthLimitingTextInputFormatter(11),
              ],
              style: const TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.w700,
                letterSpacing: 4,
              ),
              decoration: const InputDecoration(
                labelText: "Code d'invitation",
                hintText: 'K7MQ-2XPA',
              ),
              validator: (v) => _clean(v ?? '').length == 8
                  ? null
                  : 'Le code compte 8 lettres et chiffres, par exemple K7MQ-2XPA.',
              onFieldSubmitted: (_) => _join(),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:share_plus/share_plus.dart';

import '../app_state.dart';
import '../cloud/cloud_models.dart';
import '../models.dart';
import '../theme.dart';
import 'common.dart';

String? _countryOf(BuildContext context) =>
    View.of(context).platformDispatcher.locale.countryCode;

class ContactsScreen extends StatefulWidget {
  const ContactsScreen({super.key});

  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  bool _refreshed = false;

  /// Numéro du contact dont l'invitation est en préparation.
  String? _inviting;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_refreshed) return;
    _refreshed = true;
    // Un contact a peut-être rejoint depuis la dernière ouverture.
    AppScope.of(context).refreshCircle();
  }

  Future<void> _invite(BuildContext context, EmergencyContact contact) async {
    final state = AppScope.of(context);
    setState(() => _inviting = contact.phone);
    final Invitation invitation;
    try {
      invitation = await state.invite(contact);
    } catch (e) {
      if (context.mounted) await showMessage(context, describeError(e));
      return;
    } finally {
      if (mounted) setState(() => _inviting = null);
    }
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => _InvitationDialog(
        contact: contact,
        invitation: invitation,
        wearerName: state.config.wearerName,
      ),
    );
  }

  Future<void> _add(BuildContext context, EmergencyContact contact) async {
    final state = AppScope.of(context);
    final contacts = state.config.contacts;
    if (contacts.any((c) => c.phone == contact.phone)) {
      showMessage(context, 'Ce numéro est déjà dans votre liste.');
      return;
    }
    // Pas de message : le contact apparaît aussitôt dans la liste.
    await state.updateConfig(
      state.config.copyWith(contacts: [...contacts, contact]),
    );
  }

  Future<void> _remove(BuildContext context, EmergencyContact contact) async {
    final state = AppScope.of(context);
    final ok = await confirm(
      context,
      title: 'Retirer ${contact.name} ?',
      message: "Cette personne ne recevra plus vos alertes.",
      yes: 'Oui, retirer',
    );
    if (!ok) return;
    await state.updateConfig(
      state.config.copyWith(
        contacts: [
          for (final c in state.config.contacts)
            if (c.phone != contact.phone) c,
        ],
      ),
    );
  }

  Future<void> _pickFromAddressBook(BuildContext context) async {
    final country = _countryOf(context);
    final Contact? picked;
    try {
      final permission = await FlutterContacts.permissions.request(
        PermissionType.read,
      );
      if (permission != PermissionStatus.granted &&
          permission != PermissionStatus.limited) {
        if (context.mounted) {
          showMessage(
            context,
            "L'application n'a pas accès à votre répertoire. Vous pouvez saisir le numéro à la main.",
          );
        }
        return;
      }
      picked = await FlutterContacts.native.showPicker(
        properties: {ContactProperty.name, ContactProperty.phone},
      );
    } on PlatformException {
      if (context.mounted) {
        showMessage(
          context,
          "Impossible d'ouvrir le répertoire. Saisissez le numéro à la main.",
        );
      }
      return;
    }
    if (picked == null || !context.mounted) return;

    final name = picked.displayName ?? '';
    final phones = {
      for (final p in picked.phones)
        ?normalizePhone(p.number, countryCode: country),
    }.toList();
    if (phones.isEmpty) {
      showMessage(context, "$name n'a pas de numéro de téléphone valide.");
      return;
    }
    final phone = phones.length == 1
        ? phones.first
        : await _choosePhone(context, name, phones);
    if (phone == null || !context.mounted) return;
    await _add(context, EmergencyContact(name: name, phone: phone));
  }

  Future<String?> _choosePhone(
    BuildContext context,
    String name,
    List<String> phones,
  ) {
    return showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Quel numéro utiliser pour $name ?',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              for (final phone in phones) ...[
                OutlinedButton(
                  onPressed: () => Navigator.pop(context, phone),
                  child: Text(formatPhone(phone)),
                ),
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _typeNumber(BuildContext context) async {
    final contact = await Navigator.push(
      context,
      MaterialPageRoute<EmergencyContact>(
        builder: (_) => const _ManualContactScreen(),
      ),
    );
    if (contact != null && context.mounted) await _add(context, contact);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final state = AppScope.of(context);
    final contacts = state.config.contacts;
    final full = contacts.length >= maxContacts;
    final cloud = state.api != null;
    const intro =
        'Ces personnes recevront un message avec votre position quand vous appuierez sur le bouton du bijou.';
    final appIntro = cloud
        ? "\n\nInvitez-les sur l'application Hestia : elles recevront aussi une notification."
        : '';

    return Scaffold(
      appBar: AppBar(title: const Text("Contacts d'urgence")),
      body: PageBody(
        actions: full
            ? const []
            : [
                FilledButton.icon(
                  onPressed: () => _pickFromAddressBook(context),
                  icon: const Icon(Icons.contacts),
                  label: const Text('Choisir dans mon répertoire'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _typeNumber(context),
                  icon: const Icon(Icons.dialpad),
                  label: const Text('Saisir un numéro'),
                ),
              ],
        children: [
          Text(
            contacts.isEmpty
                ? '$intro\n\nAjoutez votre premier contact avec les boutons ci-dessous.'
                : '$intro$appIntro',
            style: text.bodyLarge,
          ),
          const SizedBox(height: 20),
          for (final contact in contacts) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 8, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.person, size: 40, color: brand),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(contact.name, style: text.titleMedium),
                              Text(
                                formatPhone(contact.phone),
                                style: text.bodyLarge,
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: () => _remove(context, contact),
                          style: TextButton.styleFrom(
                            foregroundColor: alertRed,
                          ),
                          child: const Text('Retirer'),
                        ),
                      ],
                    ),
                    if (cloud)
                      _AppStatus(
                        joined: state.members.any(
                          (m) => m.phone == contact.phone,
                        ),
                        inviting: _inviting == contact.phone,
                        onInvite: _inviting == null
                            ? () => _invite(context, contact)
                            : null,
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (full)
            Text(
              'Vous avez atteint le maximum de $maxContacts contacts. Retirez-en un pour en ajouter un autre.',
              style: text.bodyMedium,
            ),
        ],
      ),
    );
  }
}

/// Sous un contact : reçoit-il les alertes sur l'application ?
class _AppStatus extends StatelessWidget {
  const _AppStatus({
    required this.joined,
    required this.inviting,
    required this.onInvite,
  });

  final bool joined;
  final bool inviting;
  final VoidCallback? onInvite;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    if (joined) {
      return Padding(
        padding: const EdgeInsets.only(top: 10, right: 12),
        child: Row(
          children: [
            const Icon(Icons.phone_iphone, size: 28, color: okGreen),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                "Reçoit aussi les alertes sur l'application",
                style: style?.copyWith(
                  color: okGreen,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: TextButton.icon(
        onPressed: onInvite,
        icon: const Icon(Icons.send_to_mobile, size: 28),
        label: Text(inviting ? 'Préparation…' : "Inviter sur l'application"),
      ),
    );
  }
}

/// Code d'invitation à transmettre au contact, à voix haute ou par message.
class _InvitationDialog extends StatelessWidget {
  const _InvitationDialog({
    required this.contact,
    required this.invitation,
    required this.wearerName,
  });

  final EmergencyContact contact;
  final Invitation invitation;
  final String wearerName;

  String get _shareText =>
      'Bonjour ${contact.name}, pour être prévenu sur votre téléphone si '
      "j'appuie sur le bouton de mon bijou Hestia : installez l'application "
      "Hestia, choisissez « Je veux recevoir les alertes d'un proche », puis "
      'entrez ce code : ${invitation.displayCode}. Il est valable 7 jours.'
      '${wearerName.isEmpty ? '' : '\n$wearerName'}';

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AlertDialog(
      title: Text('Invitation pour ${contact.name}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "${contact.name} doit installer l'application Hestia, choisir « Je veux recevoir les alertes d'un proche », puis entrer ce code :",
          ),
          const SizedBox(height: 16),
          Center(
            child: SelectableText(
              invitation.displayCode,
              style: const TextStyle(
                fontSize: 36,
                fontWeight: FontWeight.w700,
                letterSpacing: 4,
                color: brand,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Valable 7 jours, pour un seul téléphone.',
            style: text.bodyMedium,
          ),
        ],
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      actions: [
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FilledButton.icon(
              onPressed: () =>
                  SharePlus.instance.share(ShareParams(text: _shareText)),
              icon: const Icon(Icons.share),
              label: Text('Envoyer le code à ${contact.name}'),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Fermer'),
            ),
          ],
        ),
      ],
    );
  }
}

class _ManualContactScreen extends StatefulWidget {
  const _ManualContactScreen();

  @override
  State<_ManualContactScreen> createState() => _ManualContactScreenState();
}

class _ManualContactScreenState extends State<_ManualContactScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(
      context,
      EmergencyContact(
        name: _name.text.trim(),
        phone: normalizePhone(_phone.text, countryCode: _countryOf(context))!,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const fieldStyle = TextStyle(fontSize: 24);
    return Scaffold(
      appBar: AppBar(title: const Text('Nouveau contact')),
      body: Form(
        key: _formKey,
        child: PageBody(
          actions: [
            FilledButton(onPressed: _save, child: const Text('Enregistrer')),
          ],
          children: [
            const SizedBox(height: 8),
            TextFormField(
              controller: _name,
              style: fieldStyle,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Nom de la personne',
              ),
              validator: (v) => (v ?? '').trim().isEmpty
                  ? 'Indiquez le nom de la personne.'
                  : null,
            ),
            const SizedBox(height: 24),
            TextFormField(
              controller: _phone,
              style: fieldStyle,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Numéro de téléphone portable',
              ),
              validator: (v) =>
                  normalizePhone(v ?? '', countryCode: _countryOf(context)) ==
                      null
                  ? "Ce numéro ne semble pas correct. Pour un numéro étranger, commencez par l'indicatif du pays, par exemple +33."
                  : null,
              onFieldSubmitted: (_) => _save(),
            ),
          ],
        ),
      ),
    );
  }
}

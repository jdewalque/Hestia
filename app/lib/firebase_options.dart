// Réglages Firebase de l'application.
//
// CE FICHIER EST REMPLACÉ par la commande « flutterfire configure », lancée
// dans le dossier app/ (voir docs/notifications.md). Tant qu'il ne l'est pas,
// l'application fonctionne normalement, sans notifications push.
import 'package:firebase_core/firebase_core.dart';

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform => throw UnsupportedError(
    "Firebase n'est pas encore configuré : lancez « flutterfire configure » "
    'dans le dossier app/.',
  );
}

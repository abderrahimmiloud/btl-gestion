# BTL Gestion

Application Android et Windows pour gérer **BTL Training Center** :
élèves, groupes, emploi du temps, présences, paiements avec reçus PDF,
enseignants (pourcentage des encaissements), prospects et statistiques.

- Interface : français
- Application : Flutter (Dart)
- Base de données : Supabase (PostgreSQL)

## Contenu

| Dossier / fichier | Rôle |
|---|---|
| `supabase/schema.sql` | Tables, vues, sécurité. À exécuter une fois dans Supabase. |
| `lib/` | Code de l'application. |
| `lib/config.dart` | Adresse Supabase, clé publique, infos imprimées sur les reçus. |
| `assets/` | Logo BTL et police des reçus. |
| `.github/workflows/build.yml` | Construit l'APK Android et l'installateur Windows sur GitHub. |
| `tool/installer.iss` | Installateur Windows (Inno Setup). |
| `tool/configure_android.py` | Réglages Android (Internet, nom de l'app). |
| `android-signing/debug.keystore` | Clé de signature fixe pour pouvoir mettre à jour l'app sans la désinstaller. |

## 1. Préparer Supabase (une seule fois)

1. Supabase → **SQL Editor** → **New query** → coller tout `supabase/schema.sql` → **Run**.
2. **Authentication → Users → Add user → Create new user** : votre e-mail et un mot de passe,
   cocher **Auto Confirm User**.
3. **Authentication → Sign In / Providers** : désactiver **Allow new users to sign up**
   (personne d'autre ne peut créer de compte).

## 2. Construire l'APK sur GitHub

1. Créer un dépôt **privé** (ex. `btl-gestion`) et y mettre tous les fichiers de ce dossier.
2. Onglet **Actions** → **Construire l'application** → **Run workflow** (ou automatiquement à chaque envoi).
3. Après ~10 minutes, ouvrir l'exécution terminée → **Artifacts** → `BTL-Gestion-Android`.
4. Décompresser, envoyer `BTL-Gestion.apk` sur le téléphone, l'installer
   (autoriser « sources inconnues » si Android le demande).

## 3. Windows

Le même workflow construit aussi la version ordinateur (artefact `BTL-Gestion-Windows`) :

- `BTL-Gestion-Setup.exe` : installateur (menu Démarrer + icône sur le bureau) ;
- `BTL-Gestion-Windows-portable.zip` : version sans installation.

Sur une grande fenêtre, l'application affiche un menu latéral à gauche et
centre les fiches et formulaires.

## Ordre conseillé pour commencer

1. Plus → **Formations** (tarifs, mensuel ou prix total)
2. Plus → **Enseignants** (pourcentage) et **Salles**
3. **Groupes** → créer un groupe, ajouter son emploi du temps
4. **Élèves** → ajouter, inscrire dans un groupe, encaisser, imprimer le reçu

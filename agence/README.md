# Born To Leave — Gestion

Application Android et Windows pour gérer l'agence **Born To Leave DZ** :
clients, dossiers (étapes, documents, rendez-vous), paiements avec reçus PDF,
prospects et statistiques. Interface en français.

Même projet Supabase et **même compte** que BTL Gestion.

## Installation de la base (une fois)

Supabase → **SQL Editor** → **New query** → coller tout `supabase/agence_schema.sql` → **Run**.
Le script crée les tables `ag_…` et trois prestations de départ
(Entrée express Canada, Études en France, Études à l'étranger) avec leurs étapes
et documents. Les prix sont à 0 : à compléter dans **Plus → Prestations**.

## Construction

Le workflow GitHub `.github/workflows/build.yml` construit les deux applications :
artefacts `BornToLeave-Gestion-Android` (APK) et `BornToLeave-Gestion-Windows`
(installateur + version portable).

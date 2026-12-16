# Guide de A à Z : Créer votre APK Android gratuitement (depuis un téléphone)

Ce guide explique comment configurer la base de données gratuite **Supabase**, envoyer ce projet sur **GitHub** et télécharger votre fichier **`.apk`** compilé automatiquement par **GitHub Actions**, sans aucun logiciel payant ni ordinateur requis.

---

## Étape 1 — Créer la base de données gratuite (Supabase)

1. Ouvrez [https://supabase.com](https://supabase.com) dans votre navigateur Chrome Android et créez un compte gratuit (avec GitHub ou e-mail).
2. Cliquez sur **New Project**.
   - Choisissez un nom (ex. `gestion-eglise`).
   - Créez un mot de passe fort pour la base de données (notez-le en lieu sûr).
   - Sélectionnez le plan **Free**.
   - Attendez environ 2 minutes que le projet soit prêt.
3. Dans le menu gauche, ouvrez **SQL Editor** → **New query**.
4. Exécutez dans cet ordre exact (copier-coller puis cliquer **Run**) :
   1. `supabase/migrations/0001_initial_schema.sql`
   2. `supabase/migrations/0002_complete_schema_and_security.sql`
   3. `supabase/storage_policies.sql`
   4. *(Optionnel pour tester)* `supabase/seed_demo.sql` (crée Église A — `MEV2026` et Église B — `ASG2026`).
5. Récupérez vos 2 identifiants publics dans **Project Settings** → **API** :
   - **Project URL** (`https://xxxx.supabase.co`)
   - **anon public key** (NE JAMAIS prendre la clé `service_role` !)
6. Vérifiez que **Authentication** → **Providers** → **Email** est activé.
   - *(Astuce test rapide)* : vous pouvez désactiver temporairement *Confirm email* pendant vos tests pour créer des comptes immédiatement.

---

## Étape 2 — Mettre le projet sur GitHub

1. Ouvrez [https://github.com](https://github.com) et connectez-vous.
2. Créez un nouveau dépôt privé ou public : cliquez **+** → **New repository** (ex. `gestion-eglise-app`).
3. Décompressez `gestion_eglise_final.zip` sur votre téléphone ou ouvrez un espace **GitHub Codespaces** depuis le dépôt.
4. Importez tous les fichiers et dossiers du dossier `gestion_eglise/` à la racine de votre dépôt GitHub (vérifiez bien la présence du dossier caché `.github/workflows/build-apk.yml`).

---

## Étape 3 — Configurer les Secrets GitHub Actions

1. Dans votre dépôt GitHub, ouvrez **Settings** → **Secrets and variables** → **Actions**.
2. Cliquez **New repository secret** et créez ces deux secrets :
   - Nom : `SUPABASE_URL` → Valeur : votre *Project URL* Supabase
   - Nom : `SUPABASE_ANON_KEY` → Valeur : votre *anon public key* Supabase

---

## Étape 4 — Compiler et télécharger l'APK

1. Dans votre dépôt GitHub, ouvrez l'onglet **Actions**.
2. Cliquez sur **Build Android APK** à gauche.
3. Cliquez sur **Run workflow** → **Run workflow**.
4. Patientez 5 à 10 minutes : GitHub exécute automatiquement :
   - génération du dossier natif `android/`
   - `flutter pub get`
   - `flutter analyze`
   - `flutter test`
   - `flutter build apk --release`
5. Une fois la coche verte affichée, cliquez sur le nom du workflow terminé.
6. En bas de page, sous **Artifacts**, téléchargez **`gestion-eglise-release-apk`**.
7. Décompressez le ZIP téléchargé sur votre téléphone Android, appuyez sur `app-release.apk` et autorisez l'installation depuis cette source.

---

## Étape 5 — Premier démarrage de l'application

1. Ouvrez l'application **Gestion Église**.
2. Cliquez sur **Je suis pasteur : créer mon Église**.
3. Renseignez :
   - Nom de l'Église (ex. *Mission Évangélique de la Victoire*)
   - Code unique (ex. *MEV2026*)
   - Initiales (ex. *MEV*)
   - Terme pour vos cellules (ex. *Cellule* ou *Groupe de maison*)
   - Mode des dîmes (*Nominatif* ou *Anonyme*)
   - Votre nom, e-mail et mot de passe.
4. Votre espace est créé immédiatement avec votre matricule pasteur (`MEV-01-0001`).
5. Ouvrez **Identité visuelle & Paramètres** pour ajouter votre logo et vos couleurs, puis **Organisation & Nominations** pour créer vos départements, cellules et sessions de responsabilité.

---

## Étape 6 — Audit sécurité obligatoire (avant ouverture aux membres)

Dans Supabase **SQL Editor**, exécutez `supabase/verify_rls_and_security.sql` et vérifiez que :
- `rls_active = true` sur toutes les tables métier.
- Aucun membre n'est dans 2 cellules différentes.
- Aucune dîme en mode `anonyme` ne contient un `member_membership_id`.
- Aucune absence excusée (`E`) n'existe sans motif.

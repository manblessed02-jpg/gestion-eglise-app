# Gestion Église — Application Mobile Multi-Églises (Flutter + Supabase)

Application mobile Android (et architecture prête pour iOS) complète, sécurisée et **100 % basée sur des outils gratuits/open source** permettant à plusieurs Églises indépendantes de gérer leurs membres, départements, cellules, présences, nouveaux venus, finances, plannings, annonces, rapports, discussions en temps réel et documents PDF.

## Ce qui est inclus dans ce projet final

- **Architecture multi-Églises strictement isolée** (`church_id` + politiques PostgreSQL Row Level Security).
- **Identité visuelle dynamique par Église** : logo, couleur principale, secondaire, boutons, menus, icônes, éléments actifs et arrière-plans modifiables par le pasteur avec aperçu en direct. Photo personnelle du pasteur séparée du logo.
- **Double parcours de connexion** :
  - `Session membre`
  - `Session responsabilité` (authentification personnelle obligatoire + code session ex. `MEV-DEP-001`)
  - Création autonome d'une nouvelle Église par un pasteur directement dans l'application.
- **Matricules atomiques sécurisés en PostgreSQL** (`[INITIALES]-[ROLE]-[NUMERO]`, numéro stable conservé même en cas de changement de rôle).
- **Gestion des membres anti-doublon**, consentement des données facultatives, règle stricte **1 seule cellule par membre** avec demande de transfert validée uniquement par le pasteur.
- **Notes pastorales confidentielles** accessibles uniquement au pasteur via RLS.
- **Tous les espaces métier** : Pasteur, Secrétaire, Responsable de Département, Responsable de Cellule, Ordre & Accueil (sans droit de relance visiteur), Trésorier (dîmes en mode **nominatif** ou **anonyme** strictement imposé par trigger SQL), Responsable de suivi des nouveaux (fiches provisoires, seuil de régularité configurable, conversion sans doublon) et Membre.
- **Présences doubles** : comptage global des cultes (`Hommes / Femmes / Enfants / Visiteurs`) et pointage nominatif `P / A / E` avec motif obligatoire pour `E`, historique des corrections et relances gratuites **WhatsApp (`wa.me`)** et **SMS (`sms:`)**.
- **Annonces avec archivage automatique**, **Planning (`Date | Dirigeant | Prédicateur`)**, **Rapports & validation pastorale**, **Discussions Supabase Realtime** (liens YouTube / Drive), **Notifications** (sans anniversaires) et **Journal d'audit**.
- **Génération et partage de PDF brandés** (logo + couleurs de l'Église) pour les bilans financiers, listes de membres, rapports d'activité et fréquentation des cultes.
- **Compilation automatique d'APK Android** via GitHub Actions (`.github/workflows/build-apk.yml`).

## Structure du projet

```text
gestion_eglise/
├── .github/workflows/build-apk.yml   # Compilation automatique APK Release
├── .env.example                      # Modèle de configuration (sans clé secrète)
├── GUIDE_DEPLOIEMENT_A_Z.md          # Guide pas à pas depuis un téléphone Android
├── pubspec.yaml                      # Dépendances Flutter
├── lib/
│   ├── main.dart
│   ├── core/                         # Thème dynamique par Église, constantes, MaterialApp
│   ├── models/                       # Modèles Dart typés
│   ├── services/                     # Supabase, PDF, WhatsApp/SMS, cache local
│   ├── widgets/                      # Composants UI Android réutilisables
│   └── screens/                      # Tous les écrans métier (15 modules)
├── supabase/
│   ├── migrations/
│   │   ├── 0001_initial_schema.sql
│   │   └── 0002_complete_schema_and_security.sql
│   ├── storage_policies.sql          # Règles bucket privé "church-assets"
│   ├── seed_demo.sql                 # Données fictives (Église A & Église B)
│   └── verify_rls_and_security.sql   # Script SQL d'audit sécurité & intégrité
└── test/
    └── models_and_logic_test.dart    # Tests unitaires automatisés
```

## Limites techniques connues et transparence

- **Icône native Android** : une application APK unique ne peut pas changer automatiquement son icône sur l'écran d'accueil pour chaque Église. Le logo personnalisé remplace le logo générique dans toute l'application et dans les PDF générés.
- **Compilation Flutter** : l'APK final est compilé gratuitement par **GitHub Actions** (qui exécute `flutter create --platforms=android`, `flutter pub get`, `flutter analyze`, `flutter test` et `flutter build apk --release`).
- **Sécurité** : ne placez **jamais** la clé `service_role` de Supabase dans l'application mobile ou sur GitHub. Utilisez uniquement `SUPABASE_URL` et `SUPABASE_ANON_KEY`.

Consultez **`GUIDE_DEPLOIEMENT_A_Z.md`** pour créer votre APK pas à pas.

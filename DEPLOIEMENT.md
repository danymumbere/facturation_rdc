# Mise en place définitive : Facturation REGIDESO / SNEL

Architecture : **PWA Flutter** (GitHub Pages) ⇄ **Worker Cloudflare + base D1** (comptes, rôles, synchronisation, Mobile Money).
Tout se fait une seule fois, dans l'ordre ci-dessous.

## 1. Déployer le serveur (Cloudflare)

Prérequis : un compte Cloudflare gratuit, Node.js installé.

```bash
cd worker
npm i -g wrangler
wrangler login
wrangler d1 create facturation
```
Copiez le `database_id` affiché dans `worker/wrangler.toml` (ligne `database_id`). Puis :

```bash
wrangler d1 execute facturation --remote --file=schema.sql
# Trois secrets : chacun demande de coller une valeur
wrangler secret put JWT_SECRET          # générez-la : openssl rand -base64 48   (ou 48 caractères aléatoires)
wrangler secret put SETUP_CODE          # code à usage unique pour créer le 1er administrateur
wrangler secret put MM_CALLBACK_SECRET  # openssl rand -hex 24
wrangler deploy
```
Notez l'adresse affichée (ex. `https://facturation-api.VOTRE-COMPTE.workers.dev`), puis vérifiez :
`https://…workers.dev/health` doit répondre `{"ok":true}`.

Si D1 avait déjà été initialisé avec l'ancien schéma (version de test) :
`wrangler d1 execute facturation --remote --command "DROP TABLE IF EXISTS docs"` puis relancez la commande `--file=schema.sql`.

## 1bis. Mise à jour d'un serveur déjà déployé

Si le Worker existe déjà (version précédente) : `cd worker`, puis
`wrangler d1 execute facturation --remote --file=schema.sql` (sans danger : ajoute seulement les nouvelles tables),
`wrangler d1 execute facturation --remote --file=backfill.sql` (une seule fois : reprend les données existantes), puis `wrangler deploy`.

## 2. Créer le premier administrateur

**Méthode simple (dans l'application)** : ouvrez l'application, sur l'écran de connexion un bloc « Première installation : créer l'administrateur » apparaît tant que le serveur n'a aucun administrateur. Saisissez le code d'installation (le secret `SETUP_CODE`), votre nom, un identifiant et un mot de passe : vous êtes connecté. Le bloc disparaît ensuite.

**Méthode manuelle (équivalente)** :

```bash
curl -X POST https://VOTRE-WORKER.workers.dev/auth/bootstrap \
  -H "Content-Type: application/json" \
  -d '{"setup_code":"LE_CODE_CHOISI","username":"admin","name":"Administrateur","password":"UN_MOT_DE_PASSE_LONG"}'
```
Réponse attendue : `{"ok":true}`. Ensuite supprimez le code : `wrangler secret delete SETUP_CODE`.
Comptes ensuite : l'administrateur crée les chefs d'agence et recouvreurs (menu ⋮ → *Comptes utilisateurs*) ; le chef crée les recouvreurs et les accès abonnés (fiche de l'abonné → *Créer / réinitialiser l'accès*, identifiant = n° client).

Rôles appliqués **par le serveur** :
| Action | Abonné | Recouvreur | Chef | Admin |
|---|---|---|---|---|
| Voir ses factures / payer en Mobile Money | oui | – | – | – |
| Créer abonnés, relevés, factures, encaisser espèces/banque | – | oui | oui | oui |
| Modifier catégorie / n° client / type de compteur d'un abonné | – | non | oui | oui |
| Proposer une coupure ; confirmer une coupure validée | – | oui | oui | oui |
| Valider/refuser une coupure, facturer et ordonner le rétablissement | – | non | oui | oui |
| Demander une correction de relevé | – | oui | oui | oui |
| Approuver une correction, annuler une facture, pénalités | – | non | oui | oui |
| Plans d'apurement, tarifs, taux, mentions légales | – | non | oui | oui |
| Créer des comptes chef/admin | – | – | non | oui |

## 2bis. Obtenir l'APK Android

1. Dépôt GitHub → onglet *Actions* → workflow **Build APK Android** → *Run workflow* (la variable `API_URL` doit exister, voir ci-dessous).
2. Quand il est vert (≈ 8 à 12 min), ouvrez l'exécution → section *Artifacts* → téléchargez **facturation-apk** (zip contenant `app-release.apk`).
3. Envoyez l'APK sur les téléphones (WhatsApp, USB, Drive) ; sur chaque téléphone : ouvrir le fichier → autoriser « installer des applications inconnues » → installer.
4. Autre possibilité : créer un tag `v1.0` (`git tag v1.0 && git push --tags`) : l'APK est alors joint à une *Release* GitHub téléchargeable directement depuis le téléphone.
Construction locale (Windows/Linux/macOS avec Android Studio) : `flutter create . --platforms android --project-name facturation_rdc`, `python tool/android_setup.py`, `flutter pub get`, `flutter build apk --release --dart-define=API_URL=https://VOTRE-WORKER.workers.dev`. L'APK est dans `build/app/outputs/flutter-apk/`.

## 3. Déployer l'application (GitHub Pages)

1. Créez un dépôt GitHub public et poussez-y **tout le contenu du dossier** (branche `main`).
2. Dépôt → *Settings → Pages* → Source : **GitHub Actions**.
3. Dépôt → *Settings → Secrets and variables → Actions → onglet Variables* → nouvelle variable **`API_URL`** = l'adresse du Worker (sans slash final).
4. Dépôt → *Actions* → relancez le workflow si besoin. L'application est publiée sur `https://VOTRE-COMPTE.github.io/NOM-DU-DEPOT/`.
5. Dans `worker/wrangler.toml`, remplacez `ALLOWED_ORIGIN = "*"` par `https://VOTRE-COMPTE.github.io` puis `wrangler deploy`.
6. Sur téléphone : ouvrir l'adresse, menu du navigateur → *Ajouter à l'écran d'accueil*.

Test en local : `flutter create . --platforms web --project-name facturation_rdc && flutter pub get && flutter run -d chrome --dart-define=API_URL=https://VOTRE-WORKER.workers.dev`

## 4. Saisir les données officielles (chef d'agence)

Menu ⋮ → *Paramètres, tarifs, mentions légales* :
- **Tarifs** : seule la grille REGIDESO « Domestique » vient de votre facture. Remplacez TOUTES les autres (SNEL, commercial, industriel, borne-fontaine, administration) par les grilles officielles en vigueur.
- **Taux de change** : à mettre à jour chaque jour (l'accueil affiche un avertissement au-delà de 36 h).
- **Mentions légales** (REGIDESO / SNEL) : vérifiez/complétez raison sociale, adresse, Id. nationale, NIF, RCCM, N° TVA, capital, avis de paiement. Les valeurs REGIDESO viennent de la facture fournie ; celles de la SNEL sont vides.
- Frais de rétablissement, délai de paiement, pénalité, seuil de coupure, location de compteur, abonnement SNEL.

## 5. Mobile Money réel (FlexPay)

Le Worker est livré en mode **simulation** (`MM_PROVIDER = "mock"` : tout paiement est confirmé au bout de 5 s, sans débit). À utiliser pour tester le circuit complet.

Passage en réel :
1. Ouvrez un compte marchand chez FlexPay (flexpaie.com) ; obtenez le **code marchand** et le **jeton d'API**. Demandez-leur la documentation à jour : adresses d'API de paiement et de vérification, et signification des codes de statut.
2. Dans `wrangler.toml`, mettez `MM_PROVIDER = "flexpay"` et, si FlexPay vous donne d'autres adresses que celles par défaut, renseignez `FLEXPAY_PAY_URL` et `FLEXPAY_CHECK_URL`.
3. `wrangler secret put FLEXPAY_TOKEN` et `wrangler secret put FLEXPAY_MERCHANT`, puis `wrangler deploy`.
4. L'adresse de rappel (webhook) est envoyée automatiquement avec chaque demande : `https://VOTRE-WORKER/mm/callback?ref=…&k=SECRET`. Si FlexPay exige de l'enregistrer dans son portail, donnez-leur `https://VOTRE-WORKER/mm/callback`.
5. Testez avec un petit montant réel. Le webhook n'est jamais cru sur parole : le Worker interroge FlexPay avant de créditer, et la crédite une seule fois.
Autre agrégateur (CinetPay, Maishapay…) : seules les fonctions `mmInitiate` et `mmVerify` de `worker/src/index.js` sont à adapter.

## 6. Photo du compteur et GPS

Fonctionne tel quel : l'application demande l'accès à l'appareil photo et à la localisation (le HTTPS de GitHub Pages est requis). L'agent doit **autoriser** la localisation pour le site. Sans GPS, le relevé est possible après confirmation mais signalé « GPS indisponible ».
Les photos (réduites à ~900 px) sont stockées dans D1 (limite gratuite 500 Mo ≈ 4 000 photos). Pour purger les anciennes (> 6 mois) :
`wrangler d1 execute facturation --remote --command "DELETE FROM docs WHERE kind='photo' AND updated_at < strftime('%s','now','-6 months')*1000"`
À grande échelle, migrez les photos vers Cloudflare R2.

## 7. Impression

- **A4 / PDF** : bouton *Imprimer / PDF (A4)* sur chaque facture (impression ou enregistrement en PDF).
- **Ticket 80 mm** : bouton *Ticket 80 mm* (PDF largeur 80 mm).
- **Mini-imprimante thermique Bluetooth** : impossible directement depuis une PWA (surtout iPhone). Deux solutions :
  1. *Android + application RawBT* (gratuite) : installez RawBT, jumelez l'imprimante, choisissez RawBT comme service d'impression Android ; le bouton *Ticket 80 mm* imprime alors dessus.
  2. *Application Android native* : `flutter create . --platforms android`, `flutter pub add print_bluetooth_thermal esc_pos_utils_plus`, puis envoyez le ticket (lignes de texte de 32 caractères) à l'imprimante jumelée. Cette version se construit avec `flutter build apk` et s'installe hors PWA.

## 8. Ce qui reste hors de portée du code

- **Compteurs prépayés SNEL (STS/Cashpower)** : l'application sait marquer un abonné « prépayé » (pas de relevé ni de facture mensuelle, exclu des coupures). La vente de crédit réelle exige le contrat et l'API du fournisseur du système de vente de la SNEL (génération de jetons de 20 chiffres) : demandez-la à la SNEL, puis ajoutez un point d'accès `/prepaid/vend` au Worker.
- **Conformité DGI** : la facture PDF porte les mentions habituelles (vendeur, identifiants fiscaux, client, détail, base, TVA, total, échéance, code-barres du n° de facture). Faites **valider le modèle** par la DGI et par l'entreprise (et, si la réglementation l'exige, le dispositif de facturation normalisée).
- **Rapprochement bancaire / comptabilité**, **sauvegardes** : exportez la base chaque semaine : `wrangler d1 export facturation --remote --output=sauvegarde.sql` (D1 conserve aussi un historique de restauration).

## 9. Bon à savoir

- Session : 7 jours (le travail hors-ligne continue ; reconnexion nécessaire après expiration). 5 mots de passe faux → compte verrouillé 10 minutes.
- Un appareil ne garde que les données de **son** utilisateur : changer d'utilisateur sur un même téléphone efface les données locales (refusé tant que des modifications ne sont pas synchronisées).
- Un abonné ne reçoit que ses propres données.
- Horloges : le conflit se règle par « dernière modification gagnante » ; gardez l'heure automatique activée sur les téléphones.

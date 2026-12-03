# Guide du projet de groupe : de l'énoncé à la présentation

## 0. Comprendre ce que vous voyez à l'écran

- **Écran avec « Abonné / Recouvreur / Chef »** : c'est le **mode démonstration local**. Il apparaît quand l'application est lancée **sans adresse de serveur** (`flutter run` sans `--dart-define=API_URL=…`). Aucune vraie authentification : on choisit un profil et on tape un nom. Pratique pour tester.
- **Écran « Identifiant / Mot de passe »** : c'est le **mode réel** (serveur configuré, comme sur GitHub Pages et dans l'APK). Il faut un compte, créé comme ci-dessous.

### Devenir chef d'agence et créer les autres comptes
1. **Administrateur** (une fois) : sur l'écran de connexion, le bloc *Première installation* (visible tant que le serveur n'a pas d'administrateur) → code d'installation (`SETUP_CODE`) + nom + identifiant + mot de passe.
2. **L'administrateur crée le chef d'agence** : menu ⋮ (en haut à droite) → *Comptes utilisateurs* → *Nouveau compte* → rôle « chef ». Un mot de passe est généré et affiché une seule fois : notez-le.
3. **Le chef se connecte** avec ce compte (il peut ensuite changer son mot de passe : ⋮ → *Changer mon mot de passe*). Le chef :
   - crée les **recouvreurs** : ⋮ → *Comptes utilisateurs* ;
   - crée l'**accès d'un abonné** : *Abonnés* → fiche de l'abonné → *Créer / réinitialiser l'accès de l'abonné* (identifiant = n° client) ;
   - saisit tarifs, taux du jour, mentions légales : ⋮ → *Paramètres…* ; peut générer des **données de démonstration** pour la présentation.
4. Pour la présentation : créez **un compte par membre du groupe** (un chef, des recouvreurs) et 2-3 comptes abonnés, puis générez les données de démonstration.

## 1. Énoncé → ce qui est livré

| Exigence de l'énoncé | Où c'est dans le projet |
|---|---|
| App mobile Flutter | `lib/` ; **APK** via le workflow *Build APK Android* (voir `DEPLOIEMENT.md` §2bis) |
| Backend API REST + base propre | `worker/` : Worker Cloudflare (JavaScript) + base **D1 (SQLite)** ; `worker/schema.sql` |
| Authentification, plusieurs rôles | JWT + mots de passe hachés (PBKDF2) ; rôles abonné / recouvreur / chef / administrateur ; **règles appliquées côté serveur** (`check()` dans `worker/src/index.js`) |
| Ajout, consultation, modification, suppression | Voir tableau CRUD ci-dessous |
| Recherche et filtres | Abonnés (nom, n° client, compteur, fournisseur), factures (n°, nom, impayées/soldées) ; côté API : `/api/subscribers?q=&utility=`, `/api/invoices?status=&q=` |
| Tableau de bord avec statistiques | Écran *Accueil* : KPI, taux de recouvrement, graphique facturé/encaissé sur 6 mois, impayés par fournisseur, encaissements par mode, principaux débiteurs ; côté API : `/api/stats` (SQL) |
| Export / rapport PDF | *Rapport PDF* de recouvrement (accueil) + **facture PDF** (A4 et ticket 80 mm) |
| Fonctionnalités innovantes | voir §3 |

### CRUD par entité
| Entité | Créer | Consulter | Modifier | Supprimer |
|---|---|---|---|---|
| Abonnés | formulaire | liste + recherche + fiche | formulaire (champs sensibles : chef) | **Supprimer l'abonné** (chef ; archivage, refusé s'il reste une dette) |
| Relevés / factures | saisie du relevé (photo + GPS) → facture auto | liste, détail, historique | **demande de correction** → validation du chef | **Annulation** de facture (chef, journalisée : on n'efface jamais une pièce comptable) |
| Paiements | espèces / banque / Mobile Money | détail facture, accueil | non modifiables (traçabilité) | – |
| Coupures | proposition / ordre | onglet Coupures | validation, confirmation, rétablissement | refus (annulation) |
| Comptes utilisateurs | chef / admin | liste | réinitialiser mot de passe, activer/désactiver | **Supprimer le compte** |
| Plans d'apurement | chef | fiche abonné | – | annulation |

## 2. Architecture (à savoir expliquer)

```
Application Flutter (APK / PWA)  ── HTTPS + JWT ──►  Worker Cloudflare (API REST)  ──►  D1 (SQLite)
   · stockage local (Hive/IndexedDB)                    · /auth/*  connexion, comptes
   · hors-ligne : file des modifications                 · /sync    synchronisation + contrôle des rôles
   · PDF, photo, GPS                                     · /api/*   consultation + statistiques SQL
                                                         · /mm/*    Mobile Money (FlexPay)
```
- **Pourquoi hors-ligne d'abord ?** Les releveurs travaillent souvent sans réseau. Chaque modification est enregistrée localement puis envoyée (`dirty`, `updated_at`) ; en cas de conflit, la version la plus récente gagne. Les paiements ne sont jamais modifiés, donc ne rentrent pas en conflit.
- **Base de données** : table `docs` (documents synchronisés, source de vérité de la synchro) + **tables relationnelles** `subscribers`, `invoices`, `payments`, `readings`, `users`, `mm_tx` avec index, alimentées à chaque synchronisation. L'API REST et les statistiques interrogent ces tables en SQL (jointures, agrégats, pagination). `schema.sql` est le document de référence.
- **Sécurité** : JWT HS256 (7 jours), PBKDF2-SHA256, verrouillage 10 min après 5 échecs, matrice de rôles côté serveur (une application modifiée ne peut pas dépasser ses droits), un abonné ne reçoit que ses données, identité de l'auteur imposée par le serveur (anti-usurpation), paiements Mobile Money créés uniquement par le serveur après vérification auprès de l'opérateur, webhook protégé par secret et idempotent, CORS restreignable.
- **Facturation** : tranches progressives, location de compteur (REGIDESO) ou abonnement fixe (SNEL), TVA 16 %, pénalités, échéances.

## 3. Fonctionnalités innovantes à mettre en avant
1. **Preuve de relevé** : photo du compteur obligatoire + GPS + horodatage, vérifiables par le chef.
2. **Hors-ligne complet** avec synchronisation automatique.
3. **Paiement Mobile Money** depuis l'espace abonné, crédité automatiquement.
4. **Détection d'anomalies** : index inférieur, consommation > 2× la moyenne, compteur bloqué/maison fermée → estimation.
5. **Flux de validation** : coupures proposées par le recouvreur / validées par le chef ; corrections de relevé validées par le chef.
6. **Plans d'apurement** qui suspendent la coupure tant que l'abonné est à jour.
7. **Rapport PDF** de recouvrement et facture imprimable (A4 / ticket).
8. **Journal d'audit** de toutes les actions sensibles.

## 4. Scénario de démonstration (8 à 10 minutes)
1. Connexion **chef** : tableau de bord (stats, graphiques) → *Rapport PDF*.
2. *Abonnés* : recherche, filtre REGIDESO/SNEL, fiche, **création** d'un abonné, **suppression** d'un abonné sans dette.
3. Connexion **recouvreur** (2ᵉ téléphone) : *Relevés* → relevé avec **photo + GPS** → facture générée → **impression PDF**.
4. Encaissement **espèces**, puis changement de téléphone : le chef voit le paiement (synchronisation).
5. Un recouvreur **demande une correction** → le chef l'**approuve** depuis l'accueil.
6. Onglet *Coupures* : le recouvreur **propose**, le chef **valide** ; fiche d'abonné → **plan d'apurement**.
7. Connexion **abonné** : ses factures, **paiement Mobile Money** (mode simulation) → facture soldée.
8. Mode avion sur un téléphone : saisir un relevé, remettre le réseau, montrer la synchronisation.
9. *Journal d'audit* et menu *Comptes utilisateurs*.

## 5. Répartition du travail (adaptez au nombre de membres)
| Pôle | Fichiers principaux | Question type |
|---|---|---|
| Backend & API | `worker/src/index.js`, `schema.sql` | Comment fonctionne `/sync` ? Quelles tables ? |
| Sécurité & rôles | `check()`, `login`, `authenticate` | Que se passe-t-il si un recouvreur envoie une annulation de facture ? |
| Synchronisation & hors-ligne | `lib/store.dart` (`sync`, `mark`, `dirty`) | Comment sont résolus les conflits ? |
| Facturation & métier | `store.dart` (`computeLines`, `createReading`, plans, coupures) | Comment est calculée une facture ? |
| Interface & UX | `lib/screens*.dart`, `ui.dart`, `theme.dart`, `charts.dart` | Comment est construit le tableau de bord ? |
| Paiements, PDF, capture | `mm*` (Worker et `screens_b.dart`), `pdf_invoice.dart`, `report_pdf.dart`, `capture.dart` | Comment un paiement Mobile Money est-il crédité ? |

**Règle pour la cotation individuelle** : chacun doit savoir expliquer tout le projet. Organisez 3 séances de « visite guidée » où chaque pôle explique son code aux autres, puis un oral blanc où l'on tire une question au hasard.

## 6. Questions probables du jury (réponses courtes)
- *Pourquoi Cloudflare Workers + D1 plutôt que Laravel/Node classique ?* API REST gratuite, rapide, HTTPS inclus, base SQLite relationnelle ; adapté à un déploiement sans serveur à gérer.
- *Une application piratée peut-elle contourner les droits ?* Non : chaque écriture est vérifiée par le serveur selon le rôle du jeton.
- *Que fait-on en cas de conflit hors-ligne ?* Dernière modification gagnante ; paiements immuables ; montant payé recalculé à partir des paiements.
- *Pourquoi ne supprime-t-on pas une facture ?* Pièce comptable : on l'annule avec traçabilité (audit).
- *Les tarifs SNEL sont-ils réels ?* Ce sont des valeurs d'exemple à remplacer par le chef avec les grilles officielles.
- *Le Mobile Money est-il réel ?* Livré en simulation ; le passage en réel demande un compte marchand FlexPay (voir `DEPLOIEMENT.md` §5).

## 7. Liste de contrôle avant le jour J
- [ ] Worker déployé, `schema.sql` (+ `backfill.sql` si besoin) exécutés, secrets configurés
- [ ] Variable GitHub `API_URL` définie ; APK construit et téléchargé
- [ ] APK installé sur le téléphone de **chaque** membre ; un compte par membre
- [ ] Données de démonstration générées (Paramètres → *Générer des données de démonstration*)
- [ ] Tarifs / taux / mentions légales saisis ; test d'un PDF, d'une photo, du GPS (autorisations accordées)
- [ ] Répétition du scénario de démonstration avec et sans réseau ; batterie et données mobiles prévues

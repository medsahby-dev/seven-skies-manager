# Échéancier client — justification des évolutions du schéma (0.11)

## Besoin
Une prestation n'avait qu'un seul champ `events.deposit` (montant reçu). Une troupe reçoit pourtant souvent plusieurs versements : acompte à la réservation, complément, solde le jour J. Sans historique daté, impossible de savoir quand et comment chaque somme a été reçue, ni de prévoir et relancer les échéances.

## Tables ajoutées (strictement additives)

| Table | Rôle |
|---|---|
| `client_payments` | Encaissements datés : montant (> 0), mode (espèces, virement, chèque, autre), note, date. Colonnes `cancelled` et `cancel_reason` ajoutées par `ALTER TABLE … ADD COLUMN` après un test de présence |
| `client_installments` | Échéances prévues (date, montant, note). Simple plan, sans argent : une échéance peut être retirée |

Les deux tables sont créées par `CREATE TABLE IF NOT EXISTS` et reliées à `events` par `ON DELETE CASCADE` (aucune prestation n'est jamais supprimée par l'application). Aucune table ni colonne existante n'est modifiée, et **aucune donnée existante n'est réécrite ni recopiée**.

## Règles de cohérence
- `events.deposit` **reste la seule source du montant reçu**, utilisée partout (solde, Finances, Documents, tableau de bord) :
  - un encaissement l'augmente ;
  - une annulation d'encaissement le diminue ;
  - un remboursement le diminue, comme avant.
  Chaque opération se fait dans une transaction.
- Un encaissement n'est jamais supprimé : une erreur s'annule avec un motif obligatoire, et la ligne reste visible, barrée.
- Une prestation créée avec un acompte reçoit l'encaissement « Acompte à la réservation » dans la même transaction.
- **Prestations antérieures :** la ligne « Acompte enregistré avant l'échéancier » est **calculée** (acompte reçu − encaissements actifs + remboursements). Elle n'est jamais stockée, donc les anciennes bases restent intactes.
- Dès qu'une prestation a un encaissement ou une échéance, son acompte ne se modifie plus que par « Encaissements » (refus dans `updateEvent`).
- Le dépassement du solde est accepté seulement avec une confirmation explicite (option A des trop-perçus).

## Compatibilité
Une version antérieure qui rouvre la base ignore ces deux tables. `events.deposit` y garde exactement la même signification, de sorte que les soldes affichés restent corrects.

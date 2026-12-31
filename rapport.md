# Rapport technique
| Contrainte | Réalisation |
|---|---|
| Niveaux | `level` 0, 1, 2 ; un ERC-721 par lot |
| Échange | troc de même niveau (`acceptSwap`), conversion 3 vers 1 |
| Limite de 4 | contrôlée dans `_update` |
| Cooldown 5 min | par utilisateur : déclaration, don, troc (les deux parties), demande de certification |
| Lock 10 min | par lot, après toute acquisition |
| IPFS | document + JSON de métadonnées (Pinata) |
| Métadonnées | name, variety (type), grams (value), docHash (hash), historique, dates |

## Choix de conception
- `_update` est le point de passage unique : `transferFrom` ne contourne pas les règles.
- Le JSON IPFS est immuable (état initial) ; historique et dates à jour sont lus on-chain.
- Membres autorisés : sinon la limite se contourne avec plusieurs portefeuilles.
- Une offre devient caduque si l'un des lots a changé de mains.
- Le labo ne peut brûler que les lots d'une demande faite par leur propriétaire.

## Limites
L'administrateur et le laboratoire sont des tiers de confiance. La qualité physique des graines n'est pas vérifiable on-chain. Les CID ne sont pas validés par le contrat. La liste des lots est lue un par un (prévoir un indexeur à grande échelle).

## Lancer
`npm install`, `npm test`, `npm run coverage`, puis `npm run node`, `npm run deploy` et `npm run web` (MetaMask sur le réseau local, chain id 31337).

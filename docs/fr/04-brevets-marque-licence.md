# Brevets, marque et licence

*Décision de décembre 2026. Recherche, pas conseil juridique.*

## La réponse courte

- **Brevet : non.** Il serait refusé ou inutile, coûteux, et contraire au projet. Publier nous protège mieux, gratuitement.
- **Marque : oui, plus tard**, quand le nom sera définitif et l'association créée. C'est le nom qui a besoin d'être protégé.
- **Licence : MPL 2.0** pour le code, CC BY-SA 4.0 pour les images et les sons.

## Pourquoi pas de brevet

1. **Rien à breveter.** En France et en Europe, un [programme pris isolément](https://www.inpi.fr/realiser-demarches/propriete-intellectuelle/cas-particulier-logiciels) et une [règle de jeu](https://www.labase-lextenso.fr/ouvrages/droit-de-la-propriete-intellectuelle-9782275157269/2-les-elements-exclus-du-droit-des-brevets-9782275157269-222) sont exclus. Il faudrait une invention technique nouvelle. Des modules et des paramètres n'en sont pas une.
2. **C'est cher et sans fin.** D'après [la grille de l'INPI](https://www.inpi.fr/tarifs) : 26 € de dépôt, 520 € de rapport de recherche et 90 € de délivrance (moitié prix pour un particulier), puis une redevance chaque année, soit 5 910 € au tarif normal jusqu'à la vingtième. Pour la France seulement, et sans compter le spécialiste qui rédige.
3. **Un brevet ne sert qu'à interdire.** Or tout le monde doit pouvoir utiliser ce travail.
4. **Le code est public.** Une invention [divulguée avant le dépôt, même par son auteur](https://www.inpi.fr/realiser-demarches/propriete-intellectuelle/criteres-de-brevetabilite), n'est plus nouvelle : elle n'est plus brevetable. Ni par nous, ni par personne d'autre, et c'est tout l'intérêt.

## Ce qui nous protège vraiment

- **L'antériorité.** Chaque commit public est daté. Si quelqu'un brevetait une de nos idées, ce serait la preuve qu'elle existait. Cela marche : au Japon, une demande de brevet liée à l'affaire Palworld a été [refusée parce que des jeux plus anciens faisaient déjà la même chose](https://www.gamesradar.com/games/pokemon/the-japanese-patent-office-has-officially-had-enough-of-nintendo-rejecting-a-patent-attached-to-the-palworld-lawsuit-with-rarely-seen-sass/), dont un jeu de fans.
- **Une copie chez un tiers.** [Software Heritage](https://www.softwareheritage.org) archive gratuitement les codes sources publics avec leur date.
- **La licence.** La MPL 2.0 oblige chaque contributeur à donner le droit d'utiliser ses éventuels brevets sur ce qu'il apporte, et retire ses droits à qui attaque le projet avec un brevet.
- **L'Open Invention Network.** [S'y inscrire est gratuit](https://openinventionnetwork.com/join-now) pour un petit projet : ses membres, dont de très grandes entreprises, s'engagent à ne pas s'attaquer sur les logiciels libres couverts. À faire au nom de l'association.

## Le nom

« Open-source Super-game » est un nom de travail. Avant de choisir le vrai :

1. Le chercher dans la [base des marques de l'INPI](https://data.inpi.fr), sur Steam, sur GitHub, et comme nom de domaine.
2. Réserver le domaine et les comptes le jour même.
3. Déposer la marque **au nom de l'association** : [190 € pour une classe, 40 € par classe en plus](https://www.inpi.fr/tarifs), pour dix ans. La classe 9 couvre les logiciels et la 41 les services de jeu en ligne, soit 230 €.

Pourquoi au nom de l'association : la personne qui possède le nom tient le projet. C'est arrivé à d'autres projets libres, qui ont dû changer de nom après une dispute.

## Pourquoi la MPL 2.0

La licence décide de ce que « totalement open source » veut dire dans dix ans.

| | Une entreprise peut-elle refermer notre code ? | Boutiques (Steam, consoles) | Mélanger avec du code non libre |
| --- | --- | --- | --- |
| MIT, Apache 2.0 | oui | oui | oui |
| **MPL 2.0** | **non, fichier par fichier** | **oui** | **oui, dans des fichiers séparés** |
| GPL 3, AGPL 3 | non, pour tout le programme | [difficile avec Steam](https://partner.steamgames.com/doc/sdk/uploading/distributing_opensource) | non |

- Nos fichiers restent libres pour toujours, y compris les changements faits par d'autres quand ils les distribuent.
- Chacun peut ajouter **ses** modules avec la licence de son choix : le système de branches garde tout son sens.
- Le jeu peut aller sur toutes les boutiques.

Sa limite : quelqu'un peut modifier le *serveur* et le faire tourner sans publier ses changements. L'AGPL l'interdirait, mais éloignerait des studios et des boutiques. Nous préférons le jeu répandu.

**Pas de cession de droits.** Chacun garde ses droits d'auteur et signe seulement le [DCO](https://developercertificate.org/). Conséquence voulue : pour changer de licence, il faudrait l'accord de tous. Avant la première contribution extérieure, le choix peut encore être revu ; après, il est presque définitif. **C'est donc maintenant qu'il faut le relire.**

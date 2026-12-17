# Open-source Super-game

**Un jeu à la première personne que tout le monde peut changer.** Aujourd'hui, une taverne à gérer seul ou entre amis. Demain, le monde autour.

[![CI](../../actions/workflows/ci.yml/badge.svg)](../../actions/workflows/ci.yml) [English](README.md) · [Feuille de route](ROADMAP.md) · [Contribuer](CONTRIBUTING.md) · [Les décisions, en français](docs/fr)

| Taverne des héros | Bar Néon |
| --- | --- |
| ![Une taverne médiévale le soir, avec les commandes au-dessus des clients](docs/images/hero.jpg) | ![La même salle en bar néon](docs/images/neon.jpg) |

Ces deux images montrent le même lieu, au même endroit, dans le même jeu : seule la *branche* change.

## Un jeu, plusieurs branches

Personne n'est d'accord sur ce que doit être un jeu de rôle : des héros à quatre capacités, ou des attributs, des talents et des implants ? Ici, personne n'a besoin de gagner.
Chaque règle est un paramètre, chaque système peut être remplacé, et une **branche** est un ensemble de choix qui porte un nom et que l'on choisit dans le menu :

| Branche | Ce que c'est |
| --- | --- |
| Taverne classique | Une auberge médiévale, des clients qui ont soif, pas de pouvoirs |
| Taverne des héros | Un RPG façon MOBA : un héros, quatre capacités, du mana, une ultime au niveau 6 |
| Bar Néon | Un RPG façon cyberpunk : attributs, talents, implants qui coûtent de l'humanité, prix qui bougent |
| Taverne tranquille | Pas de loyer, pas de colère. Pour découvrir, ou pour jouer avec un enfant |
| Coup de feu | Les héros, mais la salle déborde et personne n'attend |
| *La vôtre* | Changez quelques paramètres dans le menu, donnez-leur un nom : c'est fait |

Déjà 143 paramètres, avec recherche, limites et explications. La plupart se changent en pleine partie, même le système RPG entier, et rien n'est perdu.

![Le menu des paramètres](docs/images/settings.jpg)

## Jouer

Les versions à télécharger seront sur la [page des versions](../../releases). Depuis les sources, il faut cinq minutes :

1. Installez le [SDK .NET](https://dotnet.microsoft.com/download) (10, ou 8) et téléchargez [Godot 4.7](https://godotengine.org/download), version standard. Placez Godot dans ce dossier ou juste à côté.
2. Lancez `play.cmd` sous Windows, `./play.sh` sous Linux et macOS.

On marche avec ZQSD, on utilise avec E ou la souris, on ouvre le registre avec G et son personnage avec Tab.
Préparez ce que demandent les clients, apportez-le avant qu'ils perdent patience, nettoyez les tables, embauchez, agrandissez, et payez le loyer.

**Entre amis :** l'un de vous démarre un serveur, les autres écrivent son adresse dans le menu.

```
dotnet run --project server -c Release -- --public --profile hero --admin-key quelque-chose-de-secret --save saves/amis.json
```

Sur un réseau local, c'est tout. Par Internet, ouvrez le port 7777 ou lisez d'abord [SECURITY.md](SECURITY.md) : la version 0.1 est faite pour des gens qui se font confiance.

## Créer sa branche

1. **Sans fichier :** dans le menu principal, choisissez une branche, ouvrez les paramètres, changez ce que vous voulez. Un champ apparaît en bas de la fenêtre : écrivez un nom, appuyez sur *En faire une branche*. Elle est dans le menu.
2. **Pour la partager :** ce bouton a écrit un petit fichier dans `profiles/`. Envoyez-le dans une *pull request*, il sera dans la prochaine version du jeu.

```json
{
  "name": "Fête au village",
  "description": { "fr": "De grandes tablées et des clients patients.", "en": "Big groups and patient guests." },
  "extends": "hero",
  "set": { "guests.group_max": 6, "guests.patience": 90 }
}
```

3. **Pour aller plus loin :** clients, plats, héros, implants, décors et cartes sont aussi de simples fichiers texte, et un nouveau système complet tient en vingt lignes de C#. Tout est dans [Create a branch](docs/create-a-branch.md) (en anglais, avec des exemples à copier).

## Comment c'est fait

- **Les règles** sont en C# pur, sans aucune dépendance, dans un serveur séparé, même quand on joue seul.
- **Le client** est fait avec Godot 4 et dessine seulement ce que le serveur décrit. Aucun fichier d'image, de modèle ou de son : tout est calculé, en attendant les artistes.
- **Le protocole** entre les deux est fait de [quelques messages JSON](docs/protocol.md). Un client tient en quinze lignes, dans n'importe quel langage.

Le moteur peut donc changer sans perdre le jeu : [pourquoi ce choix](docs/fr/01-choix-du-moteur.md). L'[architecture](docs/architecture.md) dit le reste, avec ses mesures et ses limites.

## Où en est-on

Version 0.1 : la taverne est complète, jouable du premier jour jusqu'au moment où toutes les tables sont à vous, seul ou à plusieurs.
Deux systèmes RPG, une économie vivante, deux univers, cinq branches, français et anglais, une trentaine de tests automatiques, dont des robots qui jouent à chaque branche.

Ce que ce n'est pas encore : un monde ouvert. La [feuille de route](ROADMAP.md) dit comment nous comptons y arriver, étape par étape, et ce qui pourrait nous arrêter.

## Venez

Programmeurs, artistes, musiciens, traducteurs, concepteurs de niveaux, testeurs, ou gens qui ont une idée et une soirée : [CONTRIBUTING.md](CONTRIBUTING.md) est pour vous, et vous pouvez écrire en français.
Un nouveau héros, une clientèle ou une carte est un fichier texte.

La première version a été écrite par une IA (Claude) dirigée par un humain, et nous préférons le dire. La suite appartient à celles et ceux qui viendront.
Nos [règles sur l'IA](CONTRIBUTING.md#artificial-intelligence) sont simples : on comprend et on teste ce que l'on envoie, et l'art est fait par des gens.

## Licence

Code et données : [MPL 2.0](LICENSE). Images et sons : CC BY-SA 4.0. Jouez-y, changez-le, vendez-le, partagez-le ; les changements faits à nos fichiers restent libres. [Détails](NOTICE.md).
Personne ne possède le projet : [GOVERNANCE.md](GOVERNANCE.md) explique qui décide de quoi et où ira l'argent.

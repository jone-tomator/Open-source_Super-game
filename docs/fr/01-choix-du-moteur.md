# Choix du moteur

*Décision de décembre 2026. Elle peut être rediscutée : ouvrez un ticket avec des faits nouveaux.*

## La question

Le projet doit vivre des années. Si le moteur évolue, change de direction ou disparaît, il ne doit jamais falloir refaire le jeu.
Faut-il prendre Godot 4, MonoGame, un autre moteur, ou partir de zéro ?

## La réponse courte

**Aucun moteur n'est sûr pour dix ans. Donc le jeu n'est pas écrit dans un moteur.**

- Les règles (taverne, clients, économie, RPG, sauvegardes, paramètres) sont en C# pur, sans aucune dépendance, dans un programme séparé : le serveur.
- Godot 4 sert uniquement de *client* : il affiche ce que le serveur décrit et transmet les touches.
- Les deux se parlent par de [petits messages JSON](../protocol.md).

Si Godot 5 casse tout, si le projet Godot s'arrête ou si un meilleur moteur arrive, il faut réécrire l'affichage, et rien d'autre. Un test automatique vérifie que le mot « Godot » n'apparaît jamais dans les règles.

## Ce que coûterait un changement de moteur, en chiffres

| Partie | Lignes environ | Si l'on change de moteur |
| --- | --- | --- |
| Règles, serveur, modules, robots, tests (C#) | 3 400 | rien à faire |
| Données : paramètres, cartes, thèmes, textes (JSON) | 1 000 | rien à faire |
| Client Godot (GDScript et shaders) | 3 600 | à réécrire |

Les lignes du client sont les plus faciles à refaire : elles n'apprennent rien sur le jeu, elles le montrent. La part des règles, elle, grandira le plus vite : c'est là que vont les métiers, les quêtes, les combats. Les images, modèles et sons, eux, se réutilisent partout s'ils sont gardés dans des formats ouverts (glTF, PNG, Ogg), ce que demande [CONTRIBUTING](../../CONTRIBUTING.md).

## Les choix comparés

| | Pour | Contre |
| --- | --- | --- |
| **Godot 4** *(choisi pour le client)* | Libre (MIT), sans redevance, grande communauté, éditeur complet, excellent pour débuter. Les contributeurs potentiels le connaissent déjà. | Deux à trois versions par an, avec parfois des changements à suivre. Les très grands mondes demandent du travail. |
| **Stride** | Moteur 3D complet en C#, MIT. | Petite communauté : recruter est plus difficile. |
| **MonoGame** | Stable depuis des années, C#, très libre. | Ce n'est pas un moteur mais une boîte à outils : scène 3D, lumière, animations, interface et éditeur seraient à faire nous-mêmes. |
| **Partir de zéro** | Contrôle total. | Des années avant la première taverne, et personne n'a envie de contribuer à un moteur sans jeu. |
| **Unity, Unreal** | Très puissants. | Non libres : leur propriétaire peut changer les conditions. Incompatible avec « totalement open source ». |

## Ce que d'autres projets ont vécu

- **Thrive** a changé de moteur pour Godot : l'équipe raconte [deux mois pour réécrire tout le jeu](https://www.revolutionarygamesstudio.com/devblog-24-and-godot-arrived). C'est possible, mais douloureux quand les règles et l'affichage sont mêlés.
- **Space Station 14** avait adopté Godot en 2018, puis [l'a abandonné en mai 2019](https://spacestation14.com/post/19-05-12-progress-report-15/) pour son [propre moteur en C#](https://github.com/space-wizards/RobustToolbox). Le jeu continue aujourd'hui sur cette base.
- **Luanti** (ex-Minetest) montre l'autre chemin : un moteur à soi, en C++, et des jeux entiers écrits par la communauté sous forme de modules. Cela marche, après plus de quinze ans de travail.

La leçon commune : ce n'est pas le choix du moteur qui protège, c'est la séparation.

## Comment suivre Godot sans jamais subir

1. **Un cran derrière.** On utilise une version seulement après son premier correctif (4.8.1, pas 4.8.0). Aujourd'hui : 4.7.2. [Godot 4.8](https://godotengine.org/download/archive/) est sorti le 10 décembre 2026 ; on y passera quand 4.8.1 existera.
2. **GDScript dans le client, C# dans les règles.** Le client n'a pas besoin de la version .NET de Godot, plus lourde à installer, et [sans export web](https://docs.godotengine.org/en/4.8/tutorials/scripting/c_sharp/c_sharp_basics.html).
3. **Le minimum de fonctions propres à Godot.** Formes, textures et sons sont calculés par du code simple. Les interfaces sont décrites par le serveur.
4. **Pas de Godot 5 sans raison.** Aucune date n'est annoncée, et [chaque version reçoit des correctifs](https://docs.godotengine.org/en/4.8/about/release_policy.html) pendant un temps. Rester sur une version qui marche n'est pas un drame.

## Et .NET ?

La même question se pose pour le langage des règles. Les réponses sont bonnes :

- .NET est libre (MIT), et C# est aussi le langage de Stride, MonoGame, Unity et Godot .NET : les règles pourraient même être *intégrées* à l'un d'eux au lieu de tourner à côté (avec des adaptations pour Unity, qui suit les versions de C# avec retard).
- [.NET 10 est maintenu jusqu'en novembre 2028](https://dotnet.microsoft.com/platform/support/policy), et passer d'une version à la suivante demande en général de changer une ligne. L'intégration continue compile et teste le projet avec .NET 8 et .NET 10.
- Les règles n'utilisent aucune bibliothèque extérieure : rien ne peut disparaître.

## Ce que ce choix coûte

Rien n'est gratuit, autant le dire :

- Tout passe par des messages : ajouter une fonction touche souvent deux endroits, le serveur et le client.
- Le client ne peut pas tricher avec les règles, même quand ce serait plus simple.
- Pour un combat très nerveux, il faudra soigner la prédiction côté client. Les déplacements le font déjà.

En échange : multijoueur dès le premier jour, robots de test qui jouent vraiment, triche difficile, et la liberté de changer d'avis.

## Quand rediscuter

- Une licence change.
- Deux versions de Godot de suite demandent chacune plus d'un mois de travail.
- Quelqu'un arrive avec un autre client qui marche. Les deux peuvent vivre côte à côte : c'est exactement ce que permet le protocole.

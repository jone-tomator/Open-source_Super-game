# Open-source Super-game

**A first-person game that anyone can change.** Today, a tavern to run alone or with friends. Tomorrow, the world around it.

[![CI](../../actions/workflows/ci.yml/badge.svg)](../../actions/workflows/ci.yml) [Français](README.fr.md) · [Roadmap](ROADMAP.md) · [Contribute](CONTRIBUTING.md) · [Create a branch](docs/create-a-branch.md)

| Tavern of heroes | Neon bar |
| --- | --- |
| ![A medieval tavern in the evening, with orders above the guests](docs/images/hero.jpg) | ![The same room as a neon bar](docs/images/neon.jpg) |

These two pictures are the same place, at the same spot, in the same game: only the *branch* is different.

## One game, many branches

People never agree on what a role-playing game should be: heroes with four abilities, or attributes, perks and implants? Here, nobody has to win.
Every rule is a setting, every system can be replaced, and a **branch** is a named set of choices that you pick in the menu:

| Branch | What it is |
| --- | --- |
| Classic tavern | A medieval inn, thirsty guests, no powers |
| Tavern of heroes | MOBA-style RPG: a hero, four abilities, mana, an ultimate at level 6 |
| Neon bar | Cyberpunk-style RPG: attributes, perks, implants that cost humanity, prices that move |
| Quiet tavern | No rent, no anger. To discover, or to play with a child |
| Rush hour | The heroes, but the room overflows and nobody waits |
| *Yours* | Change some settings in the menu, give them a name: it is done |

143 settings already, with search, limits and explanations. Most can be changed while playing, even the whole RPG system, and nothing is lost.

![The settings menu](docs/images/settings.jpg)

## Play

Downloadable versions will be on the [releases page](../../releases). From the sources, it takes five minutes:

1. Install the [.NET SDK](https://dotnet.microsoft.com/download) (10, or 8) and download [Godot 4.7](https://godotengine.org/download), standard version. Put Godot in this folder or next to it.
2. Start `play.cmd` on Windows, `./play.sh` on Linux and macOS.

Walk with WASD (ZQSD on a French keyboard), use with E or the mouse, open the ledger with G, your character with Tab.
Prepare what the guests ask, bring it before they lose patience, clean the tables, hire, expand, and pay the rent.

**With friends:** one of you starts a server, the others write its address in the menu.

```
dotnet run --project server -c Release -- --public --profile hero --admin-key something-secret --save saves/friends.json
```

On a local network, that is all. Through the Internet, open port 7777 or read [SECURITY.md](SECURITY.md) first: version 0.1 is made for people who trust each other.

## How it is made

- **The rules** are plain C# without any dependency, running in their own server process, even when you play alone.
- **The client** is made with Godot 4 and only draws what the server describes. No picture, model or sound file: everything is computed, until artists join us.
- **The protocol** between them is [a few JSON messages](docs/protocol.md). A client fits in fifteen lines, in any language.

So the engine can change without losing the game. [Architecture](docs/architecture.md) tells the rest, with its measures and its limits.

## Where we are

Version 0.1: the tavern is complete, playable from the first day to the moment when you own every table, alone or with others.
Two RPG systems, a living economy, two worlds, five branches, French and English, about thirty automatic tests, including bots that play every branch.

What it is not yet: an open world. The [roadmap](ROADMAP.md) says how we intend to get there, step by step, and what could stop us.

## Join us

Programmers, artists, musicians, translators, level designers, testers, or people with an idea and an evening: [CONTRIBUTING.md](CONTRIBUTING.md) is for you.
A new hero, a kind of guest or a map is a text file.

The first version was written by an AI (Claude) directed by a human, and we prefer to say it. What comes next belongs to the people who come.
Our [rules about AI](CONTRIBUTING.md#artificial-intelligence) are simple: you understand and test what you submit, and art is made by people.

## Licence

Code and data: [MPL 2.0](LICENSE). Pictures and sounds: CC BY-SA 4.0. Play it, change it, sell it, share it; changes made to our files stay free. [Details](NOTICE.md).
Nobody owns the project: [GOVERNANCE.md](GOVERNANCE.md) explains who decides what, and where the money will go.

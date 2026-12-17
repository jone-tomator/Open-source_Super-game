# Architecture

Three ideas hold the whole project:

1. **The rules know no engine.** They are plain C# without a single dependency, running in their own process. Changing the engine means writing a new client, not a new game.
2. **There is only one way to play: on a server.** Playing alone starts a server on the same computer. Multiplayer is not a feature to add later, it is how the game works.
3. **Everything is a setting, and everything that happens changes settings.** This is what allows very different games to live together.

```mermaid
flowchart LR
  subgraph server["Server process (.NET)"]
    core["core/<br>world, settings, effects, maps"]
    modules["modules/<br>tavern, RPG systems, economy, themes"]
    profiles["profiles/<br>the branches"]
    profiles --> core
    modules --> core
  end
  godot["clients/godot<br>first-person client"] <-- "WebSocket, JSON<br>docs/protocol.md" --> server
  bot["clients/bot<br>players without a screen"] <--> server
  other["your client<br>any engine"] <-.-> server
```

## Folders

| Folder | Contents |
| --- | --- |
| `core/` | The engine-free foundation: settings (`Parameters.cs`), data files (`GameData.cs`), maps and path finding (`Zone.cs`), the world (`World.cs`), what players see (`Views.cs`), the protocol (`GameHost.cs`), the data checker (`Checker.cs`) |
| `modules/` | Everything that makes the game, one folder each: data, code or both. See [Create a branch](create-a-branch.md) |
| `profiles/` | One file per branch |
| `server/` | Command line, WebSocket, saves. Nothing about the rules |
| `clients/godot/` | The game that people see. GDScript, no rule, no asset file: shapes, textures and sounds are computed |
| `clients/bot/` | A player driven by 150 lines of code: tests, load tests, and the shortest example of a client |
| `tests/` | A test runner without any dependency: `dotnet run --project tests [-- part of a name]` |

## One step of the world

Twenty times per second, on a single thread:

1. The messages received are applied: moves, buttons, settings. A refused move sends the player back.
2. `World.Tick` advances time, forgets the effects that have ended, then lets each active system live.
3. Each entity is described once per language, and compared with the previous step: only the changed fields are sent.
4. Each player also receives what is personal: HUD, opened window, sentence under the crosshair.

A bug in one message is logged and does not stop the world. The save is written to a temporary file first, every minute, and when the last player leaves.

## Settings

A value is looked up through layers, the highest wins: `Default` (declared by the module) < `Profile` (the branch) < `File` (the changes of the player, the save)
< `CommandLine` (`--set`) < `Live` (changed while playing).

Then come the *modifiers*. `w.Number("player.move_speed", player)` returns the setting changed by every active effect: first all the additions, then all the multiplications, then the limits declared with the setting.
A MOBA ability, a cyberpunk implant, a copper tap and a rainy day are the same thing for the rest of the code. Systems therefore combine without knowing each other.

The menu, the limits, the translations, the documentation (`--list-settings`) and the checks all come from the same declaration in `modules/*/params/*.json`.

## Systems and slots

A *slot* is a place where one implementation among several can work: `rpg`, `economy`, `activity`. It is a setting like any other, so a branch chooses it, and an administrator can change it in the middle of a game.
The system that leaves saves its state on a shelf and finds it again when it comes back. Experience and money belong to the world: they survive every change.

## The Godot client

`main.gd` goes from the menu to the game. `local_server.gd` starts the server and reads its answers. `game.gd` receives the messages and keeps the facts about each entity.
`zone_view.gd` builds the walls, the roof, the furniture and the street from the characters of the map. `models.gd` draws objects with simple shapes, `look.gd` gives them the materials of the theme and merges them, so that a character costs a few draw calls.
`hud.gd`, `panel_view.gd` and `settings_view.gd` draw what the server describes.

Pictures can be taken without anybody at the keyboard, which is also how the interface is tested. The scenario is a JSON file, see [docs/images/pictures.json](images/pictures.json) and the header of `pictures.gd`:

```
godot --path clients/godot -- --pictures ../../docs/images
```

## Tests

`dotnet run --project tests` runs in about a minute and checks, among others, that:

- every branch can be played for two days by bots using only the protocol, without one refused move;
- every button of every window can be pressed in any order;
- the same seed gives exactly the same game;
- a client that follows the changes knows the same world as one that has just arrived;
- random messages never break the server, and cheating is refused;
- every declared setting is used, every used setting is declared, every text exists in both languages;
- no file of the rules mentions an engine.

`dotnet run --project tests -- --balance 1 6` prints the economy of each branch with one player for six days.

`tests/client.sh` does the same for the interface: without a screen, it clicks in the menus, plays every branch in the real Godot client,
changes the RPG system in the middle of a game, leaves and comes back. The scenario is [`tests/client/pictures.json`](../tests/client/pictures.json).
The version that players download goes through the same test before it is offered (`tools/package.sh`, `.github/workflows/release.yml`).

## What is measured, and what is missing

One server with 100 simulated players in the same room uses 42% of one core of a desktop computer and 65 MB of memory; each player receives about 10 KiB per second in a full tavern.
The Godot client shows a full room at about 90 frames per second on a GTX 1650 in 1600×900, every effect on.

Known limits, in the order in which the road to the open world will meet them (see the [roadmap](../ROADMAP.md)):

- A world is one map, entirely sent to everybody. A large world needs several zones, and to send only what is near.
- A world is one thread. Several zones mean several worlds side by side, which the code allows (nothing is static), but travelling between them does not exist yet.
- Movement is trusted within limits (speed, walls). Combat will need the server to simulate it fully.
- There are no accounts and no encryption: a reverse proxy can add the second, the first is to be designed.

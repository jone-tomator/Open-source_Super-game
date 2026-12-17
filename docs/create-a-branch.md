# Create a branch of the game

A *branch* is a version of the game with its own rules: the tavern with heroes, the bar with implants, the one where nobody is ever angry…
All of them live in the same repository and are chosen in the menu. They are **not** Git branches: nothing ever has to be merged,
and an improvement of the tavern benefits every branch at once.

There are four ways to make one, from the easiest to the most powerful. Each needs the previous ones and nothing more.

| You want to… | You write | Programming |
| --- | --- | --- |
| [Change the rules](#1-change-the-rules) | nothing, the menu is enough | no |
| [Mix and share](#2-a-branch-is-a-file) | one file in `profiles/` | no |
| [Add guests, dishes, heroes, looks, maps](#3-add-content) | JSON files in `modules/<name>/` | no |
| [Invent a system](#4-write-a-system) | C# in `modules/<name>/code/` | yes |

Whatever you do, one command finds the mistakes: it checks every file, then plays two days in every branch.

```
dotnet run --project server -- --check
```

## 1. Change the rules

In the main menu, choose a branch, open the settings and change what you want. As soon as something is different, a field appears
at the bottom of the window: write a name, press **Make it a branch**, and it is in the menu. While you host a game, the same window
changes the world immediately, for everybody.

## 2. A branch is a file

The button above writes a file like this one in `profiles/`. The name of the file is the id of the branch.

```json
{
  "name": { "en": "Village feast", "fr": "Fête au village" },
  "description": { "en": "Big groups, patient guests, heroes.", "fr": "De grandes tablées, des clients patients, des héros." },
  "extends": "hero",
  "order": 10,
  "set": {
    "guests.group_max": 6,
    "guests.patience": 90
  }
}
```

- `extends`: the branch to start from. Only write what is different.
- `set`: any setting. `dotnet run --project server -- --list-settings` prints them all; a misspelled name is refused with a suggestion.
- `order`: the place in the menu.
- Every text can be written in several languages, or be a single string when it is the same in all of them. Comments (`//`) are allowed in every JSON file.

The most important settings choose whole systems: `rpg.system` (`none`, `hero`, `implants`), `economy.system` (`none`, `market`),
`world.activity`, `world.theme`, `world.zone`, `tavern.catalog`. They can all be mixed: heroes in the neon bar work without any code.

Try it: `play.cmd --play village_feast` (`./play.sh` on Linux and macOS).
Send it to everybody: open a pull request with this one file.

## 3. Add content

Content lives in modules. A module is a folder of `modules/` with a `module.json`; everything else is optional, and files are found by themselves.

```
modules/pirates/
  module.json
  catalogs/pirates.json    dishes, guests, employees, upgrades
  themes/pirates.json      colours, surfaces, light, sky
  zones/ship.json          a map
  params/pirates.json      new settings
  strings.json             texts used by the code
  data/*.json              anything the code of the module reads
  code/*.cs                see part 4
```

```json
{
  "id": "pirates",
  "version": "0.1.0",
  "name": { "en": "Pirates", "fr": "Pirates" },
  "description": { "en": "A tavern on a ship.", "fr": "Une taverne sur un bateau." },
  "license": "MPL-2.0",
  "requires": ["tavern"]
}
```

[`modules/neon`](../modules/neon) is a complete example without a single line of code.

### Dishes, guests and upgrades

Copy [`modules/tavern/catalogs/medieval.json`](../modules/tavern/catalogs/medieval.json) and change it.

- `items`: `station` is the id of a station of the map. `shape` is `mug`, `glass`, `bowl`, `plate` or `can`.
- `folks`: `weight` is how often they come, `min_reputation` when they start coming. `patience`, `tip` and `speed` multiply the settings of the branch.
- `look`: `skin`, `top`, `bottom`, `hair` (colours), `hat` (`none`, `cap`, `straw`, `feather`, `helmet`, `hood`, `wizard`, `crown`, `scarf`, `mohawk`, `antenna`),
  `beard`, `height`, `width`, `robe`, `apron`, `cape`, `strip` (light on the clothes), `visor`. A list means "one of these"; two numbers mean "between these".
- `upgrades`: what the ledger sells. `effects` is explained below.

### Looks

Copy a file of `themes/`. Surfaces have a `style`: `planks`, `plaster`, `stone`, `shingles`, `grass`, `cobble`, `tiles`, `panels`, `concrete`, `asphalt`, `windows`.
`models` is `rustic` or `tech`, `roof_shape` is `gable` or `flat`, `tree` is `round` or `tower`, `weather` is `none` or `rain`.
`sky` gives the light at noon, at dusk and at night.

### Maps

A map is a drawing made of characters, one per square metre:

```json
{
  "name": { "en": "Tiny tavern", "fr": "Taverne minuscule" },
  "legend": { "A": { "spot": "station", "id": "ale" }, "B": { "spot": "counter" }, "L": { "spot": "ledger" } },
  "rows": [
    ",,,,,,,,,,,,,",
    ",,#########,,",
    ",,#A......#,,",
    ",,#.......#,,",
    ",,#BBL....#,,",
    ",,#.......#,,",
    ",,W.oTo...W,,",
    ",,#.oTo...#,,",
    ",,#.......#,,",
    ",,####D####,,",
    ",,,,,,=,,,,,,",
    "============="
  ],
  "spawns": { "player": [[6.5, 8.5]], "guest": [[0.5, 11.5], [12.5, 11.5]], "door": [[6.5, 10.5]] },
  "props": [ { "type": "chandelier", "x": 6.5, "z": 5.5 }, { "type": "barrel", "x": 9.4, "z": 2.5 } ]
}
```

`#` wall, `W` window, `D` door, `.` floor, `,` grass, `=` street, `T` table, `o` seat (it must touch a table), space: nothing.
The `legend` adds the symbols of this map: `station`, `counter`, `ledger`, `fireplace`.
`props` are decoration: `shelf`, `barrel`, `crate`, `sack`, `chandelier`, `rug`, `armchair`, `painting`, `banner`, `lantern`, `sign`, `lamp_post`, `bench`, `well`,
with `x`, `z`, and optionally `y` (height), `r` (degrees), `s` (scale).

The check says which seat cannot be reached, and which dish has no station.

### New settings

```json
{
  "category": { "en": "Pirates", "fr": "Pirates" },
  "params": [
    { "key": "pirates.swell", "type": "number", "default": 0.3, "min": 0, "max": 2, "step": 0.1, "unit": "m",
      "label": { "en": "Swell", "fr": "Houle" }, "help": { "en": "0 = flat calm.", "fr": "0 = calme plat." } }
  ]
}
```

Types: `number`, `integer`, `bool`, `choice`, `text`. The setting is in the menu at once, with its slider, its limits and its search.
`"client": true` makes it personal (field of view, sensitivity…), `"restart": true` means that it only applies to the next game.
The tests refuse a setting that nothing reads.

### Effects

Upgrades, abilities, perks and implants all use the same vocabulary. This is why they can be written without code, and why systems that know nothing about each other work together.

```json
{ "type": "modifier", "param": "player.move_speed", "mult": [1.3, 1.4, 1.5], "duration": 6, "scope": "self" }
```

| `type` | Fields | What happens |
| --- | --- | --- |
| `modifier` | `param`, `add`, `mult`, `duration`, `scope` | Changes **any numeric setting of the world**, for this player (`self`) or for everybody (`all`). Without `duration`, as long as the upgrade or the perk is owned. |
| `calm` | `amount`, `radius` | Gives patience back to the guests who wait. 0.5 is half of it. |
| `serve` | `count`, `radius` | Serves the most impatient guests at once. |
| `clean` | `radius` | Cleans the seats around. |
| `attract` | `count` | Brings groups of guests. |
| `gold` | `amount` | Adds money. |
| `reputation` | `amount` | Adds reputation. |

A number can be a list: one value per rank. The same modifier from the same source never adds up with itself; different sources do: first every `add`, then every `mult`.

With [`modules/rpg_hero/data/heroes.json`](../modules/rpg_hero/data/heroes.json) or
[`modules/rpg_implants/data/implants.json`](../modules/rpg_implants/data/implants.json) open next to this table, a new hero or a new implant takes ten minutes.

## 4. Write a system

Some settings are *slots*: `rpg`, `economy` and `activity`. A module can provide another implementation, and it appears in the menu.
Here is a complete one, `modules/economy_happy_hour`. Add to its `module.json`:

```json
"requires": ["tavern"],
"provides": { "economy": { "happy_hour": { "en": "Happy hour", "fr": "Heure joyeuse" } } }
```

Declare `happy_hour.end` (19) and `happy_hour.price` (0.5) in `params/`, as above. Then, in `code/HappyHour.cs`:

```csharp
using SuperGame.Core;
using SuperGame.Modules.Tavern;

namespace SuperGame.Modules.EconomyHappyHour;

/// <summary>Cheap and crowded early in the evening.</summary>
[Slot("economy", "happy_hour")]
public sealed class HappyHour : ISystem, IPricing
{
    private static bool Now(World w) => w.Hour < w.Number("happy_hour.end");

    public double Price(World w, string itemId, double basePrice) => Now(w) ? basePrice * w.Number("happy_hour.price") : basePrice;
    public void Sold(World w, string itemId) { }

    public void Tick(World w, double dt)
    {
        if (Now(w)) w.Params.Modifiers.Put(new Modifier("guests.arrival_interval", 0, 0.6, "happy_hour", Until: w.Time + 1));
    }
}
```

`dotnet build`, then `play.cmd --play classic --set economy.system=happy_hour`.

`ISystem` ([core/World.cs](../core/World.cs)) has one method per moment of the game, all optional: `Start`, `Stop`, `Tick`, `PlayerJoined`, `PlayerLeft`, `LevelUp`,
`Command` (a button or a key), `Hud`, `Panel`, `Save`, `Load`, `Check`. `Hud` and `Panel` say *what* to show, never how:
a new system has its bars, its abilities and its windows in every client without touching any of them.
[`MarketEconomy.cs`](../modules/economy_market/code/MarketEconomy.cs) (40 lines) is the shortest real example, [`HeroRpg.cs`](../modules/rpg_hero/code/HeroRpg.cs) the most complete.

Four habits keep the branches compatible:

1. **No number in the code.** Read a setting with `w.Number("…", player)`: passing the player applies the effects that belong to this player.
2. **No other module by name**, except those listed in `requires`. Act on settings, or ask for a service: `w.Get<IPricing>()`.
3. **Save everything you need** in `Save`. Systems can be switched in the middle of a game; their state waits on a shelf until they come back.
4. **`w.Rng` for chance**, never `Random`: the same seed must replay the same game.

A new kind of slot is a setting too: declare a `choice` with `"slot": "weather"`, and modules can provide `"weather"`.
New effects are one line in `Start`: `w.EffectOps["storm"] = (world, player, effect, rank, power, source) => { … };`.

## Publish it

Open a pull request. A branch is accepted when the check and the tests pass, when its texts exist in French and in English (ask for help, it is fine),
and when somebody, probably you, is ready to look after it. It does not have to please everyone: this is what branches are for.

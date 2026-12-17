# Contributing

Welcome! You do not need to be a programmer: a branch, a guest, a hero, a map or a translation is a text file.
*Vous pouvez écrire en français ou en anglais, dans les tickets comme dans les pull requests.*

## Start in five minutes

1. Install the [.NET SDK](https://dotnet.microsoft.com/download) (10 is the target, 8 works) and [Godot 4.7](https://godotengine.org/download), standard version.
2. Fork and clone the repository.
3. Run `play.cmd` (Windows) or `./play.sh` (Linux, macOS).

Before opening a pull request:

```
dotnet run --project tests
dotnet run --project server -- --check
```

If you changed the Godot client, `GODOT=/path/to/godot tests/client.sh` (Git Bash on Windows) also plays every branch without a screen, in one minute.
All three run automatically on every pull request. Godot is not needed to work on the rules, and knowing .NET is not needed to work on the client.

## Where to begin

- Issues marked **good first issue** are small and explained.
- [Create a branch](docs/create-a-branch.md) covers content and new systems, [Architecture](docs/architecture.md) the rest, [Protocol](docs/protocol.md) the messages.
- For anything large, open an issue first. Nobody should lose a week on something that another person is already doing.

## The rules of the code

1. **The rules never reference an engine.** Nothing in `core/`, `modules/` or `server/` may know Godot. This is the one thing that is never negotiable.
2. **No number in the code** when somebody could want another one: declare a setting. There is no limit to their number.
3. **The client decides nothing.** If a player could gain something by changing it, it belongs to the server.
4. **No dependency** without a discussion. Each one is a thing that can break, disappear or change its licence.
5. Short files, names that say what they do, comments that say *why*. Code, identifiers and commits in English; texts for players in French and English.
6. A bug fix comes with the test that would have found it.

## Translations

Every text is in the JSON files of `modules/` and `profiles/`, in several languages side by side: `{ "fr": "Jouer", "en": "Play" }`.
To add Spanish, write `"es": "Jugar"` next to them. The language appears in the menu as soon as `ui.play` (`modules/base/strings.json`) is translated,
and what is missing is shown in English, so a translation can arrive little by little. Keep the words between braces: `{count}`.

## Pictures, models, music, sounds

They are very welcome: today everything is drawn and played by code because the project has no artist yet.
**No programming is needed:** a file with the right name takes the place of what the code makes.

| | Where | Names |
| --- | --- | --- |
| Models (glTF binary) | `clients/godot/models/rustic/mug.glb`, and `models/tech/` for the neon world | Dishes: `mug`, `glass`, `bowl`, `plate`, `can`. Furniture: `chair`, `ledger`, `station_ale`, `station_wine`, `station_pot`, `station_oven`. [Decoration](docs/create-a-branch.md#maps): `barrel`, `crate`, `armchair`… |
| Sounds (Ogg Vorbis) | `clients/godot/sounds/coin.ogg` | `coin`, `take`, `start`, `clean`, `miss`, `step`, `open`, `level`, `cast`, and the ambiences `fire` and `rain` |

One unit is one metre. Objects stand on the ground, in the middle of their place, and face the +Z axis. The shapes of [`models.gd`](clients/godot/scripts/models.gd) give the sizes.
Tables, counters, walls and characters are still only made by code: open an issue if you want to draw them, and we will open the door together.

- Keep your source files (`.blend`, `.kra`, project files) next to the result, so that others can continue your work.
- Licence: [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/), or something more permissive (CC0, CC BY). Say where each file comes from.
- Nothing from another game, no real brand, no name that belongs to somebody else.

## Artificial intelligence

The first version of this project was written with the help of an AI (Claude, by Anthropic) under human direction. We say it because you have the right to know, and these are the rules for everybody since then:

- **You are the author.** You have read, understood and tested everything that you submit, and you can explain it. "The AI wrote it" answers no question.
- **Say it** in the pull request when an AI wrote a significant part.
- **No generated pictures, voices or music.** Their origin cannot be checked, and this place is kept for artists.
- **No generated issues, reviews or discussions.** People talk to people here. Translating your own words with a tool is fine.

## Licence and signature

The code is under the [Mozilla Public License 2.0](LICENSE). You keep your copyright: there is nothing to sign away, and nobody can ever close the project, its founder included.

Each commit carries a line that certifies that you have the right to give this work (the [Developer Certificate of Origin](https://developercertificate.org/)). Git adds it with `-s`:

```
git commit -s -m "Add a pirate tavern"
```

## Pull requests

Small ones are read quickly, large ones wait. Explain what changes for the player and how you checked it; a picture is worth a paragraph.
Somebody answers within a week. If nobody does, say so in the issue: it is our mistake, not yours.

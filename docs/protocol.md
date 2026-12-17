# Protocol, version 1

Everything a client needs to know. The server owns the rules; a client draws what it is told and sends what its player does.
The Godot client, the test bots and the fifteen lines at the end of this page all use these messages and nothing else,
so a client can be written with any engine or any language.

- Transport: WebSocket, one JSON object per text message, UTF‑8. Default address `ws://127.0.0.1:7777`.
- The field `t` is the type of the message. Ignore unknown types and unknown fields: they may come from a newer server.
- Units: metres, seconds, radians. The ground is the plane x/z, `y` is the height. A yaw of 0 looks towards −z, a positive yaw turns left.
- Texts arrive already translated into the language given in `hello`.

## Connection

1. The client sends `hello`. Anything sent before is ignored.
2. The server answers `welcome`, once, then one `snap` per step (20 per second by default, setting `server.tick_rate`).

A refused connection is closed with the code 1008 and a reason: `protocol 1 required`, `server full`, `too slow`, `message too long`, `too many messages`.
Web pages are refused unless the server was started with `--allow-origin <url>`.

Limits: 16 KiB per message, 120 messages per second.

## From the client to the server

| `t` | Fields | Meaning |
| --- | --- | --- |
| `hello` | `v`, `name`, `save`, `lang`, `key` | `v` is 1. `save` is a random identifier that the client keeps, so that the server finds the character again: treat it like a password. `lang` is one of the `languages` of `info`; what is not translated comes in English. `key` is the administrator key, if there is one. |
| `move` | `x`, `y`, `z`, `yaw`, `pitch`, `look` | Where the player is. `look` is the id of the entity in front of the eyes, 0 for none. About 20 times per second is enough. |
| `use` | | Uses the entity given by the last `look`. |
| `act` | `a`, `arg` | Presses a button or an ability key, for example `{"t":"act","a":"rpg.cast","arg":"1"}`. The possible actions come from panels and from the HUD. |
| `panel` | `id` | Opens a window (`tavern`, `rpg`…). The server sends it again when it changes. `""` closes it. |
| `chat` | `m` | Says something to everybody, 200 characters at most, once per second. |
| `set` | `k`, `v` | Administrators only: changes a setting of the world. A null `v` gives back the value of the branch. |

## From the server to the client

### `welcome`

```json
{ "t": "welcome", "v": 1, "id": 9, "admin": true, "profile": "hero", "pos": [15, 0, 12.4],
  "zone": { }, "info": { }, "values": { "guests.max": 24 },
  "items": { "ale": { "name": "Ale", "shape": "mug", "color": "#d9932f" } } }
```

- `id`: the entity of this player. `admin`: whether `set` is allowed.
- `zone`: the map, exactly as in [`modules/*/zones`](create-a-branch.md#maps). Everything solid is in it, collisions are the work of the client.
- `info`: `languages`, `modules`, `profiles`, `params` (every setting with its type, limits, label and help), `strings` (texts of the interface, `ui.*`), `themes`, `zones`.
  `SuperGame.Server --describe en` prints the same object without starting a game.
- `values`: the current value of every setting. Settings marked `"client": true` belong to each player: the server never reads them.
- Modules may add fields. `items` comes from the tavern.

### `snap`

```json
{ "t": "snap", "h": 17.17, "d": 1, "x": [12],
  "e": [ { "id": 10, "k": "guest", "p": [21.11, 0, 16.34], "r": 1.25, "label": "Perrine", "sub": "Farmer", "look": { "skin": "#f0c8a0" } },
         { "id": 4, "ready": 2, "progress": null } ],
  "hud": { }, "you": { }, "prompt": "Prepare Ale (1)", "panel": { } }
```

`h` is the hour (25 is one in the morning), `d` the day. **Everything else only contains what has changed:**

- `e`: new entities, complete, and the changed fields of those already known. A null field has disappeared. The first snapshot describes the whole world.
- `x`: ids that no longer exist.
- `hud`, `you`, `prompt`, `panel`: replace the previous value when present. A null `panel` means that the window must be closed.

Every entity has `id`, `k` (its kind), `p` (position `[x, y, z]`) and `r` (yaw). The other fields depend on the kind:

| `k` | Fields |
| --- | --- |
| `player` | `label`, `level`, `pitch`, `carry` (items in hand) |
| `guest` | `label`, `sub` (what kind of person), `look`, `sit`, `order` and `left` (patience, 1 to 0) while waiting, `item` while eating, `says` |
| `staff` | `label`, `sub`, `look`, `carry` |
| `station` | `label`, `item`, `station`, `price`, `ready` (portions waiting), `progress` (0 to 1 while cooking) |
| `table` | none: the furniture is drawn from the map, and shown where a table exists |
| `mess`, `ledger` | `label` for the ledger |

Show an unknown kind as a simple box with its `label`: a new module must never break an old client.

**`you`**: `carry`, `carry_max`, `speed`, `sprint` (×), `jump` (height), `gravity`, `reach`, `eye` (height), `level`. They change during the game: an ability that makes the player faster changes `speed`.

**`hud`** describes permanent information. The client chooses where and how to draw it.

```json
{ "stats":     [ { "id": "gold", "label": "Gold", "value": "60" } ],
  "bars":      [ { "id": "xp", "label": "Level 1", "value": 8, "max": 40, "color": "#d8b04a" } ],
  "abilities": [ { "key": "1", "name": "Dance step", "rank": 1, "cd": 0, "cdmax": 15, "cost": "35", "ready": true } ],
  "tasks":     [ { "text": "Ale for Borin", "left": 0.8 } ] }
```

An ability is used with `{"t":"act","a":"rpg.cast","arg":"<key>"}`. An empty `key` is a passive ability.

**`panel`** describes a window, without saying anything about its look:

```json
{ "id": "tavern", "title": "Tavern ledger", "sections": [ { "title": "Expand", "text": "", "rows": [
  { "label": "Tables", "help": "Four more seats.", "value": "", "rank": 3, "max": 6, "cost": "45",
    "action": "tavern.table", "arg": "", "button": "Buy", "enabled": true } ] } ] }
```

A row with an `action` has a button, which sends `{"t":"act","a":action,"arg":arg}`. `rank` and `max` go together, `cost` is optional.

### Others

| `t` | Fields | Meaning |
| --- | --- | --- |
| `event` | `kind`, `text`, `arg`, `at` | Something has just happened, at `[x, z]` when `at` is present. Kinds: `join`, `leave`, `level`, `info`, `chat` (`arg` is the name), `cast`, and from the tavern `open`, `coin`, `miss`, `bankrupt`, `panel` (open the window `arg`). Show the text of an unknown kind. |
| `param` | `k`, `v` | A setting of the world has changed. |
| `correct` | `pos` | The last move was refused: too fast, or through a wall. Go back there. |
| `error` | `text` | What the player asked is impossible, with a sentence to show. |

## What the server checks

The server trusts nobody: it limits the distance walked, refuses to cross walls, checks the reach of `use`, the price and the conditions of every `act`.
Furniture is the exception: only the client stops at tables and chairs, so a modified client can walk through them, and that is all it gains.

There is no encryption and no account in version 1. On the Internet, put the server behind a reverse proxy that provides `wss://` (see [SECURITY](../SECURITY.md)).

## A client in fifteen lines

Start a server with `dotnet run --project server -- --local-admin`, then `node client.mjs` (Node 22 or later, nothing to install):

```js
const socket = new WebSocket("ws://127.0.0.1:7777");
const send = message => socket.send(JSON.stringify(message));
const things = new Map();

socket.onopen = () => send({ t: "hello", v: 1, name: "Mini", save: "a-random-text", lang: "en" });
socket.onclose = event => console.log("closed:", event.reason);
socket.onmessage = ({ data }) => {
  const m = JSON.parse(data);
  if (m.t === "welcome") send({ t: "act", a: "tavern.open" });
  if (m.t === "event") console.log(m.kind, m.text);
  if (m.t !== "snap") return;
  for (const e of m.e) things.set(e.id, { ...things.get(e.id), ...e });
  for (const id of m.x) things.delete(id);
  if (m.hud) console.log(`day ${m.d}, ${things.size} things,`, m.hud.stats.map(s => `${s.label} ${s.value}`).join(", "));
};
```

## Changing the protocol

Adding a message or a field keeps version 1. Changing or removing one needs a new version number (`GameHost.ProtocolVersion`),
the same change in the three clients of this repository, and this page.

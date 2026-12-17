using System.Text.Json;
using System.Text.Json.Nodes;
using SuperGame.Core;

namespace SuperGame.Bot;

/// <summary>
/// A player without a screen. It only knows the messages of docs/protocol.md, which makes it three things at once:
/// the player of the automatic tests, a load test, and the shortest example of a client for this game.
/// </summary>
public sealed class Autopilot(string name, Action<string> send, int seed = 1, string adminKey = "")
{
    /// <summary>Buttons that destroy progress. Pressed only when <see cref="Reckless"/> is set, to test them too.</summary>
    private static readonly string[] Destructive = ["tavern.fire", "rpg.change", "rpg.reset", "rpg.remove"];

    private readonly Dictionary<int, JsonElement> _things = [];
    private readonly Rng _rng = new((ulong)seed);
    private Zone? _zone;
    private List<Vec2> _path = [];
    private int _target;
    private double _waitToUse, _waitToShop = 2, _waitToCast;
    private JsonElement _you, _hud;

    public bool Reckless { get; init; }
    public int Id { get; private set; }
    public bool Admin { get; private set; }
    public Vec2 Position { get; private set; }
    public int Level => (int)_you.Num("level");
    public int Corrections { get; private set; }
    public List<string> Errors { get; } = [];
    public Dictionary<string, int> Events { get; } = [];
    public HashSet<string> Pressed { get; } = [];

    public string Stat(string id) => _hud.Items("stats").Where(s => s.Str("id") == id).Select(s => s.Str("value")).FirstOrDefault("");

    /// <summary>Half of the bots speak French, so that both languages are always tested.</summary>
    public string Lang => seed % 2 == 0 ? "fr" : "en";

    public void Connect() => Send(new() { ["t"] = "hello", ["v"] = GameHost.ProtocolVersion, ["name"] = name, ["save"] = "bot-" + name, ["lang"] = Lang, ["key"] = adminKey });

    public void Receive(string json)
    {
        using var doc = JsonDocument.Parse(json);
        var m = doc.RootElement;
        switch (m.Str("t"))
        {
            case "welcome":
                (Id, Admin) = ((int)m.Num("id"), m.Flag("admin"));
                _zone = new Zone("remote", m.Get("zone")!.Value.Clone());
                Position = Place(m, "pos");
                break;
            case "snap":
                foreach (var e in m.Items("e")) Learn(e);
                foreach (var x in m.Items("x")) _things.Remove(x.GetInt32());
                if (m.Get("you") is { } you) _you = you.Clone();
                if (m.Get("hud") is { } hud) _hud = hud.Clone();
                if (m.Get("panel") is { } panel) PressSomething(panel);
                break;
            case "correct": Position = Place(m, "pos"); Corrections++; _path = []; break;
            case "error": Errors.Add(m.Str("text")); break;
            case "event": Events[m.Str("kind")] = Events.GetValueOrDefault(m.Str("kind")) + 1; break;
        }
    }

    /// <summary>Everything that this client knows about the world, by entity.</summary>
    public IReadOnlyDictionary<int, JsonElement> Things => _things;

    /// <summary>The server only sends the fields that have changed, and null for those that disappeared.</summary>
    private void Learn(JsonElement changes)
    {
        var all = _things.TryGetValue((int)changes.Num("id"), out var known) ? known.EnumerateObject().ToDictionary(f => f.Name, f => f.Value) : [];
        foreach (var field in changes.EnumerateObject())
            if (field.Value.ValueKind == JsonValueKind.Null) all.Remove(field.Name);
            else all[field.Name] = field.Value;
        _things[(int)changes.Num("id")] = JsonSerializer.SerializeToElement(all);
    }

    /// <summary>Thinks, walks and uses things, like a player would during this time.</summary>
    public void Step(double dt)
    {
        if (_zone is null || _you.ValueKind != JsonValueKind.Object) return;
        (_waitToUse, _waitToShop, _waitToCast) = (_waitToUse - dt, _waitToShop - dt, _waitToCast - dt);

        int target = ChooseTarget();
        if (target != _target && _things.TryGetValue(target, out var goal)) _path = _zone.FindPath(Position, _zone.Approach(Place(goal, "p"), Position));
        _target = target;

        double left = _you.Num("speed") * _you.Num("sprint", 1) * dt;
        while (left > 0 && _path.Count > 0)
        {
            double distance = Position.DistanceTo(_path[0]);
            if (distance > left) { Position += (_path[0] - Position) * (left / distance); break; }
            (Position, left) = (_path[0], left - distance);
            _path.RemoveAt(0);
        }

        bool known = _things.TryGetValue(_target, out var thing);
        double yaw = known ? Position.YawTo(Place(thing, "p")) : 0;
        Send(new() { ["t"] = "move", ["x"] = Json.Round(Position.X, 3), ["y"] = 0, ["z"] = Json.Round(Position.Z, 3), ["yaw"] = Json.Round(yaw), ["pitch"] = 0, ["look"] = _target });
        if (known && _path.Count == 0 && _waitToUse <= 0 && thing.Get("progress") is null)
        {
            _waitToUse = 0.25;
            Send(new() { ["t"] = "use" });
        }

        if (_waitToCast <= 0)
        {
            _waitToCast = _rng.Range(1, 4);
            var ready = _hud.Items("abilities").Where(a => a.Flag("ready") && a.Str("key") != "").ToList();
            if (ready.Count > 0) Act("rpg.cast", _rng.Pick(ready).Str("key"));
        }
        if (_waitToShop <= 0)
        {
            _waitToShop = _rng.Range(3, 8);
            Send(new() { ["t"] = "panel", ["id"] = _rng.Chance(0.5) ? "rpg" : "tavern" });
        }
    }

    public void Set(string key, JsonNode value) => Send(new() { ["t"] = "set", ["k"] = key, ["v"] = value });
    public void Act(string action, string arg = "") { Pressed.Add(action); Send(new() { ["t"] = "act", ["a"] = action, ["arg"] = arg }); }

    /// <summary>Serve what is in hand, otherwise fetch what is wanted, otherwise clean.</summary>
    private int ChooseTarget()
    {
        var carried = _you.Items("carry").Select(c => c.GetString()!).ToList();
        var waiting = _things.Where(t => t.Value.Str("order") != "").OrderBy(t => t.Value.Num("left")).ThenBy(t => t.Key).ToList();
        foreach (var (id, guest) in waiting) if (carried.Contains(guest.Str("order"))) return id;
        if (carried.Count > 0) Act("tavern.drop");
        if (carried.Count < _you.Num("carry_max"))
            foreach (var (_, guest) in waiting)
                foreach (var (id, station) in _things)
                    if (station.Str("k") == "station" && station.Str("item") == guest.Str("order")) return id;
        return _things.Where(t => t.Value.Str("k") == "mess").Select(t => t.Key).FirstOrDefault();
    }

    /// <summary>Buys and learns at random, without knowing anything about the rules: panels say by themselves what is possible.</summary>
    private void PressSomething(JsonElement panel)
    {
        var buttons = panel.Items("sections").SelectMany(s => s.Items("rows")).Where(r => r.Flag("enabled") && (Reckless || !Destructive.Contains(r.Str("action")))).ToList();
        if (buttons.Count > 0) { var row = _rng.Pick(buttons); Act(row.Str("action"), row.Str("arg")); }
        Send(new() { ["t"] = "panel", ["id"] = "" });
    }

    private void Send(JsonObject message) => send(message.Write());

    /// <summary>Positions are [x, height, z].</summary>
    private static Vec2 Place(JsonElement e, string field) => e.Get(field) is { } p ? new(p[0].GetDouble(), p[2].GetDouble()) : default;
}

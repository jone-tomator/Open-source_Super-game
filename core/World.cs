using System.Text.Json;
using System.Text.Json.Nodes;

namespace SuperGame.Core;

/// <summary>Anything that exists in the world and that players can see. Clients draw it from <see cref="Describe"/>.</summary>
public abstract class Entity
{
    public int Id { get; internal set; }
    public abstract string Kind { get; }
    public Vec2 Position;
    public double Height;
    public double Yaw;

    /// <summary>Adds what a client needs to draw this entity. A client that does not know the kind shows a plain box with the label.</summary>
    public virtual void Describe(World w, JsonObject o, string lang) { }
    /// <summary>What "use" would do for this player now, or null when nothing is possible.</summary>
    public virtual Text? Prompt(World w, Player p) => null;
    public virtual void Use(World w, Player p) { }
}

public sealed class Player : Entity
{
    public override string Kind => "player";
    public required string Name { get; init; }
    /// <summary>Anonymous identifier chosen by the client, only used to find a saved character again.</summary>
    public required string SaveKey { get; init; }
    public string Lang { get; set; } = Text.Fallback;
    public bool Admin { get; init; }
    public double Pitch;
    public int LookAt;
    public double Xp;
    public int Level = 1;
    /// <summary>Items in hand, by id.</summary>
    public List<string> Carried { get; } = [];
    /// <summary>Distance the player may still cover, refilled over time. Stops speed cheats.</summary>
    public double MoveBudget;

    public override void Describe(World w, JsonObject o, string lang)
    {
        o["label"] = Name;
        o["level"] = Level;
        o["pitch"] = Json.Round(Pitch);
        if (Carried.Count > 0) o["carry"] = new JsonArray([.. Carried.Select(c => (JsonNode)c)]);
    }
}

/// <summary>Follows a path on the map. Used by every character that is not a player.</summary>
public sealed class Walker
{
    private List<Vec2> _path = [];
    private int _next;

    public bool Arrived => _next >= _path.Count;

    public void GoTo(Zone zone, Entity e, Vec2 target)
    {
        _path = e.Position.DistanceTo(target) < 0.05 ? [] : zone.FindPath(e.Position, target);
        _next = 0;
    }

    public void Step(Entity e, double speed, double dt)
    {
        double left = speed * dt;
        while (left > 0 && !Arrived)
        {
            Vec2 target = _path[_next];
            double distance = e.Position.DistanceTo(target);
            if (distance > 0.01) e.Yaw = e.Position.YawTo(target);
            if (distance <= left) { e.Position = target; left -= distance; _next++; }
            else { e.Position += (target - e.Position) * (left / distance); return; }
        }
    }
}

/// <summary>
/// A part of the rules that can be replaced: the activity (tavern), the RPG layer, the economy...
/// Every method is optional.
/// </summary>
public interface ISystem
{
    void Start(World w) { }
    void Stop(World w) { }
    void Tick(World w, double dt) { }
    void PlayerJoined(World w, Player p) { }
    void PlayerLeft(World w, Player p) { }
    void LevelUp(World w, Player p) { }
    /// <summary>Adds what a client must know once, when it connects: how to draw each item, for example.</summary>
    void Welcome(World w, JsonObject message, string lang) { }
    /// <summary>Handles a button or a key. Returns false when the action belongs to another system.</summary>
    bool Command(World w, Player p, string action, string arg) => false;
    void Hud(World w, Player p, Hud hud) { }
    PanelView? Panel(World w, Player p, string id) => null;
    JsonObject? Save(World w) => null;
    void Load(World w, JsonObject state) { }
    /// <summary>Mistakes in the data that this system uses. Called by "--check", never while playing.</summary>
    IEnumerable<string> Check(World w) => [];
}

/// <summary>Something that just happened. Clients decide how to show it.</summary>
public sealed record GameEvent(string Kind, Text Text, Player? To = null, Vec2? At = null, string Arg = "");

/// <summary>An effect written in JSON, such as { "type": "modifier", "param": "player.move_speed", "mult": 1.3, "duration": 5 }.</summary>
public delegate void EffectOp(World w, Player p, JsonElement effect, int rank, double power, string source);

/// <summary>The running game: pure rules, no drawing, no network, no engine.</summary>
public sealed class World
{
    private readonly Dictionary<int, Entity> _entities = [];
    private readonly List<(string Param, string Name, ISystem System)> _systems = [];
    private readonly Dictionary<string, JsonObject> _savedPlayers = [];
    /// <summary>State of the systems that are not active now, so that switching back and forth between branches loses nothing.</summary>
    private readonly Dictionary<string, JsonObject> _shelf = [];
    private int _nextId = 1;

    public GameData Data { get; }
    public ParamSet Params { get; }
    public string ProfileId { get; }
    public Zone Zone { get; }
    public Rng Rng { get; }
    public ulong Seed { get; }
    /// <summary>Seconds simulated since the world was created.</summary>
    public double Time { get; private set; }
    public int Day { get; private set; } = 1;
    /// <summary>Hour of the day, from the wake-up hour to the same hour of the next day (so 25 is one in the morning).</summary>
    public double Hour { get; private set; }
    /// <summary>Money shared by all the players of this world.</summary>
    public double Gold;
    public Dictionary<string, EffectOp> EffectOps { get; } = [];
    public event Action<GameEvent>? Happened;

    public IEnumerable<Entity> Entities => _entities.Values;
    public IEnumerable<Player> Players => _entities.Values.OfType<Player>();
    public Entity? Find(int id) => _entities.GetValueOrDefault(id);
    /// <summary>The active system that offers a service, if there is one.</summary>
    public T? Get<T>() where T : class => Systems.OfType<T>().FirstOrDefault();
    public IEnumerable<ISystem> Systems => _systems.Select(s => s.System);
    public Text T(string key) => Data.T(key);
    public double Number(string key, Player? owner = null) => Params.Number(key, owner?.Id ?? 0);

    public World(GameData data, ParamSet settings, string profileId)
    {
        (Data, Params, ProfileId) = (data, settings, profileId);
        int seed = Params.Int("world.seed");
        Seed = seed != 0 ? (ulong)seed : (ulong)Random.Shared.NextInt64(1, int.MaxValue);
        Rng = new Rng(Seed);
        string zone = Params.Choice("world.zone");
        Zone = new Zone(zone, data.Pack("zones", zone));
        Hour = Number("time.wake_hour");
        EffectOps["modifier"] = ApplyModifier;
        foreach (var p in Params.Definitions.Where(p => p.Slot != "").ToList()) StartSlot(p);
        Params.Changed += p => { if (p.Slot != "") StartSlot(p); };
    }

    public T Add<T>(T entity) where T : Entity
    {
        entity.Id = _nextId++;
        _entities[entity.Id] = entity;
        return entity;
    }

    public void Remove(Entity entity)
    {
        _entities.Remove(entity.Id);
        Params.Modifiers.RemoveOwner(entity.Id);
    }

    public void Emit(string kind, Text text, Player? to = null, Vec2? at = null, string arg = "") => Happened?.Invoke(new GameEvent(kind, text, to, at, arg));

    public void Tick(double dt)
    {
        Time += dt;
        Hour += dt / Number("time.seconds_per_hour");
        if (Hour >= Number("time.wake_hour") + 24) NextDay();
        Params.Modifiers.Expire(Time);
        foreach (var s in _systems.ToArray()) s.System.Tick(this, dt);
    }

    public void SkipTo(double hour) => Hour = Math.Max(Hour, hour);
    public void NextDay() { Day++; Hour = Number("time.wake_hour"); }

    // ---- Slots -------------------------------------------------------------------------------------------------

    /// <summary>Starts, or replaces while the game runs, the implementation chosen for a slot.</summary>
    private void StartSlot(ParamDef param)
    {
        int at = _systems.FindIndex(s => s.Param == param.Key);
        if (at >= 0)
        {
            Shelve(_systems[at].Name, _systems[at].System);
            _systems[at].System.Stop(this);
            _systems.RemoveAt(at);
        }
        string name = $"{param.Slot}/{Params.Choice(param.Key)}";
        if (Data.Create(param.Slot, Params.Choice(param.Key)) is not { } system) return;
        _systems.Insert(at >= 0 ? at : _systems.Count, (param.Key, name, system));
        system.Start(this);
        if (_shelf.TryGetValue(name, out var state)) system.Load(this, state);
        foreach (var p in Players.ToList()) system.PlayerJoined(this, p);
    }

    private void Shelve(string name, ISystem system)
    {
        // Through text, so that a system reads exactly what it would read from a file.
        if (system.Save(this) is { } state) _shelf[name] = JsonNode.Parse(state.ToJsonString())!.AsObject();
    }

    // ---- Players -----------------------------------------------------------------------------------------------

    public Player Join(string name, string saveKey, string lang, bool admin)
    {
        var spawns = Zone.Spawns("player");
        var p = Add(new Player { Name = name, SaveKey = saveKey, Lang = lang, Admin = admin, Position = spawns.Count > 0 ? spawns[Players.Count() % spawns.Count] : new Vec2(Zone.Width / 2.0, Zone.Depth / 2.0) });
        if (_savedPlayers.TryGetValue(saveKey, out var saved)) (p.Xp, p.Level) = (saved.Num("xp"), (int)saved.Num("level", 1));
        foreach (var s in _systems) s.System.PlayerJoined(this, p);
        Emit("join", T("event.join").With("name", name));
        return p;
    }

    public void Leave(Player p)
    {
        RememberPlayer(p);
        foreach (var s in _systems) s.System.PlayerLeft(this, p);
        Remove(p);
        Emit("leave", T("event.leave").With("name", p.Name));
    }

    /// <summary>Lets the players walk for this many real seconds, even when "time.speed" slows down or accelerates the rest.</summary>
    public void AllowMoves(double realSeconds)
    {
        foreach (var p in Players) p.MoveBudget = Math.Min(p.MoveBudget + MaxSpeed(p) * realSeconds, MaxSpeed(p) * 0.6 + 0.5);
    }

    private double MaxSpeed(Player p) => Number("player.move_speed", p) * Number("player.sprint_mult", p) * Number("server.speed_tolerance");

    /// <summary>Moves a player if the distance is possible and no wall is crossed. Returns false when the client must be corrected.</summary>
    public bool TryMove(Player p, Vec2 to, double height)
    {
        double distance = p.Position.DistanceTo(to);
        if (!double.IsFinite(distance) || !double.IsFinite(height) || distance > p.MoveBudget) return false;
        for (double d = 0.25; d < distance; d += 0.25)
            if (Zone.IsWall(p.Position + (to - p.Position) * (d / distance))) return false;
        if (Zone.IsWall(to)) return false;
        p.MoveBudget -= distance;
        p.Position = to;
        p.Height = Math.Clamp(height, -1, 20);
        return true;
    }

    public Entity? UsableTarget(Player p) =>
        Find(p.LookAt) is { } e && e != p && e.Position.DistanceTo(p.Position) <= Number("player.reach", p) + 0.6 ? e : null;

    public void Use(Player p)
    {
        if (UsableTarget(p) is { } target && target.Prompt(this, p) is not null) target.Use(this, p);
    }

    public void Command(Player p, string action, string arg)
    {
        foreach (var s in _systems.ToArray()) if (s.System.Command(this, p, action, arg)) return;
    }

    public double XpForLevel(int level)
    {
        double total = 0, step = Number("xp.first_level");
        for (int i = 1; i < level; i++, step *= Number("xp.growth")) total += step;
        return total;
    }

    /// <summary>Gives the experience of a "xp.*" setting. The total is kept outside the RPG systems, so switching between them loses nothing.</summary>
    public void GrantXp(Player p, string param, double times = 1)
    {
        p.Xp += Number(param, p) * Number("xp.multiplier", p) * times;
        while (p.Level < Params.Int("xp.max_level") && p.Xp >= XpForLevel(p.Level + 1))
        {
            p.Level++;
            foreach (var s in _systems) s.System.LevelUp(this, p);
            Emit("level", T("event.level").With("level", p.Level), p);
        }
    }

    // ---- Effects ----------------------------------------------------------------------------------------------

    /// <summary>Runs effects written in JSON. This is how content authors create abilities, perks, implants and upgrades without code.</summary>
    public void RunEffects(Player p, IEnumerable<JsonElement> effects, int rank, string source, double power = 1)
    {
        int index = 0;
        foreach (var effect in effects)
            if (EffectOps.TryGetValue(effect.Str("type", "modifier"), out var op)) op(this, p, effect, rank, power, $"{source}#{index++}");
    }

    private static void ApplyModifier(World w, Player p, JsonElement fx, int rank, double power, string source)
    {
        double add = (fx.Ranked("add", rank) ?? 0) * power;
        double mult = 1 + ((fx.Ranked("mult", rank) ?? 1) - 1) * power;
        double until = fx.Ranked("duration", rank) is { } d ? w.Time + d : double.PositiveInfinity;
        w.Params.Modifiers.Put(new Modifier(fx.Str("param"), add, mult, source, fx.Str("scope", "self") == "all" ? 0 : p.Id, until));
    }

    // ---- Views ------------------------------------------------------------------------------------------------

    public Hud HudFor(Player p)
    {
        var hud = new Hud(p.Lang);
        foreach (var s in _systems) s.System.Hud(this, p, hud);
        return hud;
    }

    public PanelView? PanelFor(Player p, string id)
    {
        foreach (var s in _systems) if (s.System.Panel(this, p, id) is { } panel) return panel;
        return null;
    }

    // ---- Saves ------------------------------------------------------------------------------------------------

    public const int SaveVersion = 1;

    private void RememberPlayer(Player p)
    {
        if (!_savedPlayers.TryGetValue(p.SaveKey, out var o)) _savedPlayers[p.SaveKey] = o = [];
        (o["xp"], o["level"]) = (p.Xp, p.Level);
    }

    public JsonObject Save()
    {
        foreach (var p in Players) RememberPlayer(p);
        foreach (var s in _systems) Shelve(s.Name, s.System);
        return new JsonObject
        {
            ["version"] = SaveVersion, ["profile"] = ProfileId, ["day"] = Day, ["hour"] = Hour, ["gold"] = Gold,
            ["settings"] = Params.Export(ParamLayer.File),
            ["players"] = new JsonObject(_savedPlayers.Select(s => KeyValuePair.Create(s.Key, (JsonNode?)s.Value.DeepClone()))),
            ["systems"] = new JsonObject(_shelf.Select(s => KeyValuePair.Create(s.Key, (JsonNode?)s.Value.DeepClone()))),
        };
    }

    public void Load(JsonObject save)
    {
        if ((int)save.Num("version") > SaveVersion) throw new GameDataException("This save comes from a newer version of the game.");
        (Day, Hour, Gold) = ((int)save.Num("day", 1), save.Num("hour", Number("time.wake_hour")), save.Num("gold"));
        if (save["players"] is JsonObject players)
            foreach (var (key, value) in players) if (value is JsonObject o) _savedPlayers[key] = (JsonObject)o.DeepClone();
        if (save["systems"] is JsonObject systems)
            foreach (var (name, value) in systems) if (value is JsonObject o) _shelf[name] = (JsonObject)o.DeepClone();
        foreach (var s in _systems) if (_shelf.TryGetValue(s.Name, out var state)) s.System.Load(this, state);
    }
}

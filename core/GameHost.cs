using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace SuperGame.Core;

/// <summary>One connected client, whatever carries the messages (WebSocket today, anything tomorrow, plain memory in the tests).</summary>
public interface IClientLink
{
    /// <summary>True when the client runs on the same computer as the server.</summary>
    bool IsLocal { get; }
    void Send(string json);
    void Close(string reason);
}

/// <summary>
/// Translates between the world and the clients. All messages are small JSON objects whose "t" field is the type:
/// they are documented in docs/protocol.md, which is enough to write a client with any engine or language.
/// Not thread safe: call everything from the same thread.
/// </summary>
public sealed class GameHost(World world, Func<IClientLink, string, bool> isAdmin)
{
    public const int ProtocolVersion = 1;

    private sealed class Session(IClientLink link)
    {
        public readonly IClientLink Link = link;
        public Player? Player;
        /// <summary>False until the first snapshot, which describes everything. The next ones only tell what has changed.</summary>
        public bool UpToDate;
        public string Panel = "", LastPanel = "", LastHud = "", LastYou = "", LastPrompt = "";
        public double ChatAllowedAt;
    }

    private readonly List<Session> _sessions = [];
    /// <summary>What was sent in the previous step, by language, then by entity.</summary>
    private Dictionary<string, Dictionary<int, JsonObject>> _sent = [];
    private bool _listening;

    public World World { get; } = world;
    public int PlayerCount => _sessions.Count(s => s.Player != null);

    public void Attach(IClientLink link)
    {
        if (!_listening) { World.Happened += OnEvent; World.Params.Changed += OnParam; _listening = true; }
        _sessions.Add(new Session(link));
    }

    public void Detach(IClientLink link)
    {
        if (_sessions.FirstOrDefault(s => s.Link == link) is not { } session) return;
        _sessions.Remove(session);
        if (session.Player is { } p) World.Leave(p);
    }

    public void Receive(IClientLink link, string message)
    {
        if (_sessions.FirstOrDefault(s => s.Link == link) is not { } s) return;
        JsonElement m;
        try { using var doc = JsonDocument.Parse(message); m = doc.RootElement.Clone(); }
        catch (JsonException) { return; } // A broken message must never stop the world for the others.
        if (m.ValueKind != JsonValueKind.Object) return;
        try
        {
            if (s.Player is not { } p) { if (m.Str("t") == "hello") Hello(s, m); return; }
            switch (m.Str("t"))
            {
                case "move": Move(s, p, m); break;
                case "use": World.Use(p); break;
                case "act": World.Command(p, Clean(m.Str("a"), 60), Clean(m.Str("arg"), 60)); break;
                case "panel": (s.Panel, s.LastPanel) = (Clean(m.Str("id"), 40), ""); break;
                case "chat": Chat(s, p, Clean(m.Str("m"), 200)); break;
                case "set": SetParam(s, p, m); break;
            }
        }
        catch (GameDataException e) { Send(s, new JsonObject { ["t"] = "error", ["text"] = e.Message }); }
    }

    /// <summary>Advances the world by some real time, then tells every client what changed.</summary>
    public void Step(double realSeconds)
    {
        World.AllowMoves(realSeconds);
        World.Tick(realSeconds * World.Number("time.speed"));
        var sent = new Dictionary<string, Dictionary<int, JsonObject>>();
        foreach (var readers in _sessions.Where(s => s.Player != null).GroupBy(s => s.Player!.Lang).ToList())
        {
            // Written once per language, whatever the number of players.
            var now = sent[readers.Key] = World.Entities.ToDictionary(e => e.Id, e => DescribeEntity(e, readers.Key));
            var before = _sent.GetValueOrDefault(readers.Key) ?? [];
            string changes = Entities(now.Select(e => Changes(before.GetValueOrDefault(e.Key), e.Value)), before.Keys.Where(id => !now.ContainsKey(id)));
            string? everything = null;
            foreach (var s in readers.ToList())
            {
                var p = s.Player!;
                var json = new StringBuilder($"{{\"t\":\"snap\",\"h\":{Number(World.Hour)},\"d\":{World.Day},");
                json.Append(s.UpToDate ? changes : everything ??= Entities(now.Values, []));
                s.UpToDate = true;

                // Everything below is only sent when it changes.
                Append(json, "hud", World.HudFor(p).ToJson().Write(), ref s.LastHud);
                Append(json, "you", You(p).Write(), ref s.LastYou);
                Append(json, "prompt", JsonValue.Create(World.UsableTarget(p)?.Prompt(World, p)?.In(p.Lang) ?? "").Write(), ref s.LastPrompt);
                if (s.Panel != "") Append(json, "panel", World.PanelFor(p, s.Panel)?.ToJson().Write() ?? "null", ref s.LastPanel);
                s.Link.Send(json.Append('}').ToString());
            }
        }
        _sent = sent;
    }

    private static string Entities(IEnumerable<JsonObject?> described, IEnumerable<int> gone) =>
        $"\"e\":[{string.Join(',', described.OfType<JsonObject>().Select(e => e.Write()))}],\"x\":[{string.Join(',', gone)}]";

    /// <summary>The fields that are new or different, null for those that disappeared. Nothing at all when nothing has changed.</summary>
    private static JsonObject? Changes(JsonObject? before, JsonObject now)
    {
        if (before is null) return now;
        JsonObject? changes = null;
        JsonObject Found() => changes ??= new JsonObject { ["id"] = now["id"]!.DeepClone() };
        foreach (var (name, value) in now)
            if (!before.TryGetPropertyValue(name, out var old) || !JsonNode.DeepEquals(old, value)) Found()[name] = value?.DeepClone();
        foreach (var (name, _) in before)
            if (!now.ContainsKey(name)) Found()[name] = null;
        return changes;
    }

    private void Hello(Session s, JsonElement m)
    {
        if (m.Num("v") != ProtocolVersion) { s.Link.Close($"protocol {ProtocolVersion} required"); return; }
        if (PlayerCount >= World.Params.Int("server.max_players")) { s.Link.Close("server full"); return; }
        string name = Clean(m.Str("name"), 24);
        string lang = Clean(m.Str("lang", Text.Fallback), 5);
        var p = s.Player = World.Join(name == "" ? "Player" : name, Clean(m.Str("save"), 64), lang, isAdmin(s.Link, m.Str("key")));
        var welcome = new JsonObject
        {
            ["t"] = "welcome", ["v"] = ProtocolVersion, ["id"] = p.Id, ["admin"] = p.Admin, ["profile"] = World.ProfileId,
            ["zone"] = JsonNode.Parse(World.Zone.Json.GetRawText()),
            ["info"] = World.Data.Describe(lang),
            ["values"] = new JsonObject(World.Params.Definitions.Select(d => KeyValuePair.Create(d.Key, (JsonNode?)Json.Node(World.Params.Raw(d.Key))))),
            ["pos"] = new JsonArray(p.Position.X, 0, p.Position.Z),
        };
        foreach (var system in World.Systems) system.Welcome(World, welcome, lang);
        Send(s, welcome);
    }

    private void Move(Session s, Player p, JsonElement m)
    {
        p.Yaw = Finite(m.Num("yaw"));
        p.Pitch = Finite(m.Num("pitch"));
        p.LookAt = (int)Math.Clamp(Finite(m.Num("look")), 0, int.MaxValue);
        if (!World.TryMove(p, new Vec2(m.Num("x"), m.Num("z")), m.Num("y")))
            Send(s, new JsonObject { ["t"] = "correct", ["pos"] = new JsonArray(Json.Round(p.Position.X), Json.Round(p.Height), Json.Round(p.Position.Z)) });
    }

    private void Chat(Session s, Player p, string text)
    {
        if (text == "" || !World.Params.Flag("server.chat") || World.Time < s.ChatAllowedAt) return;
        s.ChatAllowedAt = World.Time + 1;
        World.Emit("chat", text, arg: p.Name);
    }

    private void SetParam(Session s, Player p, JsonElement m)
    {
        string key = Clean(m.Str("k"), 60);
        if (!p.Admin) { Send(s, new JsonObject { ["t"] = "error", ["text"] = World.T("error.admin").In(p.Lang) }); return; }
        var def = World.Params.Definition(key);
        if (def.Client) return;
        if (def.Restart) { Send(s, new JsonObject { ["t"] = "error", ["text"] = World.T("error.restart").With("name", def.Label).In(p.Lang) }); return; }
        World.Params.Set(key, m.Get("v"), ParamLayer.Live);
    }

    private JsonObject You(Player p) => new()
    {
        ["carry"] = new JsonArray([.. p.Carried.Select(c => (JsonNode)c)]),
        ["carry_max"] = World.Params.Int("player.carry_slots", p.Id),
        ["speed"] = Json.Round(World.Number("player.move_speed", p)), ["sprint"] = Json.Round(World.Number("player.sprint_mult", p)),
        ["jump"] = Json.Round(World.Number("player.jump_height", p)), ["gravity"] = Json.Round(World.Number("player.gravity", p)),
        ["reach"] = Json.Round(World.Number("player.reach", p)), ["eye"] = Json.Round(World.Number("player.eye_height", p)), ["level"] = p.Level,
    };

    private JsonObject DescribeEntity(Entity e, string lang)
    {
        var o = new JsonObject
        {
            ["id"] = e.Id, ["k"] = e.Kind,
            ["p"] = new JsonArray(Json.Round(e.Position.X), Json.Round(e.Height), Json.Round(e.Position.Z)), ["r"] = Json.Round(e.Yaw),
        };
        e.Describe(World, o, lang);
        return o;
    }

    private void OnEvent(GameEvent e)
    {
        foreach (var s in _sessions.Where(s => s.Player != null && (e.To is null || e.To == s.Player)))
        {
            var o = new JsonObject { ["t"] = "event", ["kind"] = e.Kind, ["text"] = e.Text.In(s.Player!.Lang) };
            if (e.Arg != "") o["arg"] = e.Arg;
            if (e.At is { } at) o["at"] = new JsonArray(Json.Round(at.X), Json.Round(at.Z));
            Send(s, o);
        }
    }

    private void OnParam(ParamDef def)
    {
        foreach (var s in _sessions.Where(s => s.Player != null))
            Send(s, new JsonObject { ["t"] = "param", ["k"] = def.Key, ["v"] = Json.Node(World.Params.Raw(def.Key)) });
    }

    private static void Append(StringBuilder json, string name, string value, ref string last)
    {
        if (value == last) return;
        last = value;
        json.Append(",\"").Append(name).Append("\":").Append(value);
    }

    private static void Send(Session s, JsonObject message) => s.Link.Send(message.Write());
    private static string Number(double v) => Json.Round(v, 3).ToString(System.Globalization.CultureInfo.InvariantCulture);
    private static double Finite(double v) => double.IsFinite(v) ? v : 0;
    private static string Clean(string s, int max) => new string([.. s.Where(c => !char.IsControl(c)).Take(max)]).Trim();
}

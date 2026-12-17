using System.Text.Json.Nodes;

namespace SuperGame.Core;

// The rules describe WHAT to show and each client decides HOW. A new RPG system gets its bars, its buttons
// and its windows in every client without a single line of client code.

/// <summary>Permanent information on the screen of one player.</summary>
public sealed class Hud(string lang)
{
    private readonly JsonArray _stats = [], _bars = [], _abilities = [], _tasks = [];

    public void Stat(string id, Text label, string value) => _stats.Add(new JsonObject { ["id"] = id, ["label"] = label.In(lang), ["value"] = value });

    public void Bar(string id, Text label, double value, double max, string color) =>
        _bars.Add(new JsonObject { ["id"] = id, ["label"] = label.In(lang), ["value"] = Math.Floor(value), ["max"] = Math.Floor(max), ["color"] = color });

    /// <summary>A task with an urgency from 1 (plenty of time) to 0 (too late).</summary>
    public void Task(Text text, double urgency) => _tasks.Add(new JsonObject { ["text"] = text.In(lang), ["left"] = Json.Round(urgency) });

    public void Ability(string key, Text name, int rank, double cooldown, double cooldownMax, string cost, bool ready) =>
        _abilities.Add(new JsonObject
        {
            ["key"] = key, ["name"] = name.In(lang), ["rank"] = rank, ["cd"] = Math.Ceiling(Math.Max(0, cooldown)),
            ["cdmax"] = Json.Round(cooldownMax, 1), ["cost"] = cost, ["ready"] = ready,
        });

    public JsonObject ToJson() => new() { ["stats"] = _stats, ["bars"] = _bars, ["abilities"] = _abilities, ["tasks"] = _tasks };
}

/// <summary>A window made of sections and rows, each row with an optional button.</summary>
public sealed class PanelView(string id, Text title, string lang)
{
    private readonly JsonArray _sections = [];
    private JsonArray _rows = [];

    public PanelView Section(Text title, Text? text = null)
    {
        _rows = [];
        _sections.Add(new JsonObject { ["title"] = title.In(lang), ["text"] = text?.In(lang) ?? "", ["rows"] = _rows });
        return this;
    }

    public PanelView Row(Text label, Text? help = null, string value = "", int rank = 0, int max = 0, string cost = "",
        string action = "", string arg = "", Text? button = null, bool enabled = true)
    {
        var row = new JsonObject { ["label"] = label.In(lang), ["help"] = help?.In(lang) ?? "", ["value"] = value };
        if (max > 0) (row["rank"], row["max"]) = (rank, max);
        if (cost != "") row["cost"] = cost;
        if (action != "") (row["action"], row["arg"], row["button"], row["enabled"]) = (action, arg, button?.In(lang) ?? "", enabled);
        _rows.Add(row);
        return this;
    }

    public JsonObject ToJson() => new() { ["id"] = id, ["title"] = title.In(lang), ["sections"] = _sections };
}

/// <summary>Remembers when each ability can be used again.</summary>
public sealed class Cooldowns
{
    private readonly Dictionary<string, double> _until = [];

    public double Left(string id, double now) => Math.Max(0, _until.GetValueOrDefault(id) - now);
    public void Start(string id, double now, double seconds) => _until[id] = now + seconds;
    public void Clear() => _until.Clear();
}

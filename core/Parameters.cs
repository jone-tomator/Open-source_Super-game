using System.Globalization;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace SuperGame.Core;

public enum ParamType { Number, Integer, Bool, Choice, Text }

/// <summary>Where a value comes from. A higher layer wins over a lower one.</summary>
public enum ParamLayer { Default, Profile, File, CommandLine, Live }

/// <summary>One setting, declared in modules/*/params/*.json. The settings menu is generated from these.</summary>
public sealed class ParamDef
{
    public required string Key { get; init; }
    public required ParamType Type { get; init; }
    public required object Default { get; init; }
    public string Module { get; init; } = "";
    public Text Category { get; init; } = Text.Empty;
    public Text Label { get; init; } = Text.Empty;
    public Text Help { get; init; } = Text.Empty;
    public double Min { get; init; } = double.MinValue;
    public double Max { get; init; } = double.MaxValue;
    public double Step { get; init; }
    public string Unit { get; init; } = "";
    /// <summary>When set, the choices are the implementations that modules provide for this slot.</summary>
    public string Slot { get; init; } = "";
    /// <summary>When set, the choices are the files found in modules/*/{PackKind}/ (themes, catalogs, zones).</summary>
    public string PackKind { get; set; } = "";
    /// <summary>Allowed values of a Choice. Filled in by <see cref="GameData"/> for slots and content packs.</summary>
    public List<(string Value, Text Label)> Choices { get; } = [];
    /// <summary>"client" settings belong to each player (field of view, sensitivity) and are never read by the rules.</summary>
    public bool Client { get; init; }
    /// <summary>Only read when a world is created.</summary>
    public bool Restart { get; init; }

    /// <summary>Checks and converts a value. Numbers outside [Min, Max] are brought back inside.</summary>
    public object Parse(object? raw)
    {
        if (raw is JsonNode node) raw = JsonSerializer.SerializeToElement(node);
        string text = raw switch
        {
            JsonElement { ValueKind: JsonValueKind.String } e => e.GetString()!,
            JsonElement e => e.GetRawText(),
            bool b => b ? "true" : "false",
            _ => Convert.ToString(raw, CultureInfo.InvariantCulture) ?? "",
        };
        switch (Type)
        {
            case ParamType.Number or ParamType.Integer:
                if (!double.TryParse(text, NumberStyles.Float, CultureInfo.InvariantCulture, out double n) || !double.IsFinite(n))
                    throw new GameDataException($"{Key}: \"{text}\" is not a number.");
                if (Type == ParamType.Integer) n = Math.Round(n);
                return Math.Clamp(n, Min, Max);
            case ParamType.Bool:
                return text.ToLowerInvariant() switch
                {
                    "true" or "1" or "on" or "yes" => true,
                    "false" or "0" or "off" or "no" => false,
                    _ => throw new GameDataException($"{Key}: \"{text}\" is not true or false."),
                };
            case ParamType.Choice:
                if (Choices.Count > 0 && !Choices.Any(c => c.Value == text))
                    throw new GameDataException($"{Key}: \"{text}\" is not available. Choices: {string.Join(", ", Choices.Select(c => c.Value))}.");
                return text;
            default:
                return text.Length <= 200 ? text : text[..200];
        }
    }

    public JsonObject Describe(string lang)
    {
        var o = new JsonObject
        {
            ["key"] = Key, ["type"] = Type.ToString().ToLowerInvariant(), ["module"] = Module,
            ["category"] = Category.In(lang), ["label"] = Label.In(lang), ["help"] = Help.In(lang),
            ["default"] = Json.Node(Default), ["client"] = Client, ["restart"] = Restart,
        };
        if (Unit != "") o["unit"] = Unit;
        if (Type is ParamType.Number or ParamType.Integer) { o["min"] = Min; o["max"] = Max; o["step"] = Step; }
        if (Type == ParamType.Choice) o["choices"] = new JsonArray([.. Choices.Select(c => (JsonNode)new JsonObject { ["value"] = c.Value, ["label"] = c.Label.In(lang) })]);
        return o;
    }
}

/// <summary>
/// Every tunable value of the game. Reading an undeclared key is an error on purpose:
/// a constant that nobody can find in the settings menu is considered a bug in this project.
/// </summary>
public sealed class ParamSet
{
    private sealed class Entry(ParamDef def)
    {
        public readonly ParamDef Def = def;
        public readonly object?[] Layers = new object?[5];
        public object Value = def.Default;
        public ParamLayer Origin;
    }

    private readonly Dictionary<string, Entry> _entries = new(StringComparer.Ordinal);

    public ParamSet(IEnumerable<ParamDef> definitions)
    {
        foreach (var def in definitions)
            if (!_entries.TryAdd(def.Key, new Entry(def)))
                throw new GameDataException($"Setting \"{def.Key}\" is declared twice (modules {_entries[def.Key].Def.Module} and {def.Module}).");
    }

    public ModifierStack Modifiers { get; } = new();
    public event Action<ParamDef>? Changed;

    public IEnumerable<ParamDef> Definitions => _entries.Values.Select(e => e.Def);
    public bool Has(string key) => _entries.ContainsKey(key);
    public ParamDef Definition(string key) => Find(key).Def;
    public object Raw(string key) => Find(key).Value;
    public ParamLayer Origin(string key) => Find(key).Origin;

    /// <summary>Sets a value for one layer. A null value removes it, and the layer below shows through again.</summary>
    public void Set(string key, object? value, ParamLayer layer)
    {
        var entry = Find(key);
        entry.Layers[(int)layer] = value is null ? null : entry.Def.Parse(value);
        object before = entry.Value;
        (entry.Value, entry.Origin) = (entry.Def.Default, ParamLayer.Default);
        for (int i = entry.Layers.Length - 1; i > 0; i--)
            if (entry.Layers[i] is { } v) { (entry.Value, entry.Origin) = (v, (ParamLayer)i); break; }
        if (!Equals(before, entry.Value)) Changed?.Invoke(entry.Def);
    }

    /// <summary>The value the rules must use: the setting, changed by every active effect (ability, perk, implant, weather...).</summary>
    public double Number(string key, int owner = 0)
    {
        var entry = Find(key);
        if (entry.Value is not double value) throw new GameDataException($"Setting \"{key}\" is not a number.");
        return Math.Clamp(Modifiers.Apply(key, value, owner), entry.Def.Min, entry.Def.Max);
    }

    public int Int(string key, int owner = 0) => (int)Math.Floor(Number(key, owner) + 1e-9);
    public bool Flag(string key) => Find(key).Value is bool b ? b : throw new GameDataException($"Setting \"{key}\" is not a yes/no value.");
    public string Choice(string key) => Find(key).Value as string ?? throw new GameDataException($"Setting \"{key}\" is not a text value.");

    /// <summary>Values that differ from the defaults, ready to be saved as a new profile.</summary>
    public JsonObject Export(ParamLayer from = ParamLayer.Profile)
    {
        var o = new JsonObject();
        foreach (var e in _entries.Values.Where(e => e.Origin >= from)) o[e.Def.Key] = Json.Node(e.Value);
        return o;
    }

    private Entry Find(string key)
    {
        if (_entries.TryGetValue(key, out var entry)) return entry;
        string? near = _entries.Keys.MinBy(k => Distance(k, key));
        throw new GameDataException($"Unknown setting \"{key}\"." + (near is null ? "" : $" Did you mean \"{near}\"?"));
    }

    private static int Distance(string a, string b)
    {
        var row = Enumerable.Range(0, b.Length + 1).ToArray();
        for (int i = 1; i <= a.Length; i++)
        {
            int previous = row[0];
            row[0] = i;
            for (int j = 1; j <= b.Length; j++)
                (previous, row[j]) = (row[j], Math.Min(Math.Min(row[j] + 1, row[j - 1] + 1), previous + (a[i - 1] == b[j - 1] ? 0 : 1)));
        }
        return row[b.Length];
    }
}

/// <summary>A temporary or permanent change to ANY numeric setting. Owner 0 means "for everyone".</summary>
public sealed record Modifier(string Param, double Add, double Mult, string Source, int Owner = 0, double Until = double.PositiveInfinity);

/// <summary>
/// The meeting point of every gameplay system. A MOBA aura, a cyberpunk implant and a rainy day are the same thing here:
/// modifiers on settings. This is why a new RPG system can be written without touching the tavern.
/// </summary>
public sealed class ModifierStack
{
    private readonly Dictionary<string, List<Modifier>> _byParam = new(StringComparer.Ordinal);

    /// <summary>Adds a modifier. The same source acting on the same setting for the same owner is replaced, not stacked.</summary>
    public void Put(Modifier m)
    {
        if (!_byParam.TryGetValue(m.Param, out var list)) _byParam[m.Param] = list = [];
        list.RemoveAll(x => x.Source == m.Source && x.Owner == m.Owner);
        list.Add(m);
    }

    /// <summary>Removes everything whose source starts with a prefix, for one owner or for all (null).</summary>
    public void Remove(string sourcePrefix, int? owner = null)
    {
        foreach (var list in _byParam.Values)
            list.RemoveAll(x => x.Source.StartsWith(sourcePrefix, StringComparison.Ordinal) && (owner is null || x.Owner == owner));
    }

    public void RemoveOwner(int owner) { foreach (var list in _byParam.Values) list.RemoveAll(x => x.Owner == owner); }
    public void Expire(double now) { foreach (var list in _byParam.Values) list.RemoveAll(x => x.Until <= now); }
    public IEnumerable<Modifier> All => _byParam.Values.SelectMany(l => l);

    /// <summary>(value + additions) x multipliers.</summary>
    public double Apply(string param, double value, int owner)
    {
        if (!_byParam.TryGetValue(param, out var list) || list.Count == 0) return value;
        double mult = 1;
        foreach (var m in list)
        {
            if (m.Owner != 0 && m.Owner != owner) continue;
            value += m.Add;
            mult *= m.Mult;
        }
        return value * mult;
    }
}

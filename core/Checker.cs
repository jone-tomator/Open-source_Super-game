using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;

namespace SuperGame.Core;

/// <summary>
/// Finds the mistakes that are easy to make in data files: missing translations, wrong setting names, unreachable seats,
/// branches that crash. Run it with "SuperGame.Server --check"; the CI runs it on every pull request.
/// </summary>
public sealed class Checker
{
    private static readonly string[] Languages = ["fr", "en"];
    private readonly GameData _data;
    private readonly List<string> _errors = [];
    private readonly HashSet<string> _ops = [];

    private Checker(GameData data) => _data = data;

    public static int Run(GameData data, TextWriter output)
    {
        var checker = new Checker(data);
        checker.CheckTexts();
        checker.CheckZones();
        checker.CheckThemes();
        int worlds = checker.PlayEverything();
        foreach (var (kind, id, json) in data.Packs) checker.Walk(json, $"{kind}/{id}.json", false);
        foreach (string e in checker._errors.Distinct()) output.WriteLine("ERROR " + e);
        output.WriteLine($"{data.Modules.Count} modules, {data.Params.Count} settings, {data.Profiles.Count} profiles, {worlds} worlds simulated, {checker._errors.Count} error(s).");
        return checker._errors.Count == 0 ? 0 : 1;
    }

    private void CheckTexts()
    {
        foreach (var (key, text) in _data.Strings) Check(text, $"strings.json: \"{key}\"");
        foreach (var m in _data.Modules) { Check(m.Name, $"{m.Id}/module.json: name"); Check(m.Description, $"{m.Id}/module.json: description"); }
        foreach (var p in _data.Profiles.Values) { Check(p.Name, $"profiles/{p.Id}.json: name"); Check(p.Description, $"profiles/{p.Id}.json: description"); }
        foreach (var p in _data.Params)
        {
            Check(p.Label, $"setting {p.Key}: label");
            Check(p.Category, $"setting {p.Key}: category");
            if (p.Help != Text.Empty) Check(p.Help, $"setting {p.Key}: help", true);
            if (p.Min > p.Max || (p.Default is double d && (d < p.Min || d > p.Max))) _errors.Add($"setting {p.Key}: the default is outside min and max.");
            if (p.Type == ParamType.Choice && p.Choices.All(c => c.Value != (string)p.Default)) _errors.Add($"setting {p.Key}: the default is not one of the choices.");
        }
    }

    /// <summary>French and English must exist, and every language must use the same {placeholders}.</summary>
    private void Check(Text text, string where, bool mayBeEmpty = false)
    {
        if (!mayBeEmpty && text.In(Text.Fallback) == "") { _errors.Add($"{where}: the text is missing."); return; }
        if (text.IsPlain) return;
        foreach (string lang in Languages.Except(text.Languages)) _errors.Add($"{where}: \"{lang}\" is missing.");
        static string Names(string s) => string.Join(" ", Regex.Matches(s, @"\{\w+\}").Select(m => m.Value).Distinct().Order(StringComparer.Ordinal));
        if (text.Languages.Select(l => Names(text.In(l))).Distinct().Count() > 1) _errors.Add($"{where}: the {{placeholders}} differ between languages.");
    }

    private void CheckZones()
    {
        foreach (string id in _data.PackIds("zones"))
        {
            var zone = new Zone(id, _data.Pack("zones", id));
            var players = zone.Spawns("player");
            if (players.Count == 0) { _errors.Add($"zones/{id}.json: no \"player\" spawn."); continue; }
            foreach (var p in players.Where(zone.IsWall)) _errors.Add($"zones/{id}.json: the player spawn {p.X}, {p.Z} is inside a wall.");
            foreach (var spot in zone.Spots.Where(s => s.Type != "counter"))
                if (zone.FindPath(players[0], zone.Approach(spot.Center)).Count == 0) _errors.Add($"zones/{id}.json: nobody can reach {spot.Type} {spot.Id}.");
            foreach (var door in zone.Spawns("guest"))
                foreach (var seat in zone.Tables.SelectMany(t => t.Seats))
                    if (zone.FindPath(door, seat.Position).Count == 0) _errors.Add($"zones/{id}.json: the seat at {seat.Position.X}, {seat.Position.Z} cannot be reached from {door.X}, {door.Z}.");
        }
    }

    private void CheckThemes()
    {
        var themes = _data.PackIds("themes").ToDictionary(id => id, id => _data.Pack("themes", id).EnumerateObject().Select(p => p.Name).ToHashSet());
        var all = themes.Values.SelectMany(k => k).ToHashSet();
        foreach (var (id, keys) in themes)
            foreach (string missing in all.Except(keys)) _errors.Add($"themes/{id}.json: \"{missing}\" is missing, other themes have it.");
    }

    /// <summary>Starts every branch, then every implementation of every slot, and lets each world live for two days.</summary>
    private int PlayEverything()
    {
        int worlds = 0;
        foreach (string id in _data.Profiles.Keys) { Play(id, $"profiles/{id}.json", _ => { }); worlds++; }
        string first = _data.Profiles.Keys.First();
        foreach (var slot in _data.Params.Where(p => p.Slot != ""))
            foreach (var (value, _) in slot.Choices) { Play(first, $"{slot.Key}={value}", s => s.Set(slot.Key, value, ParamLayer.CommandLine)); worlds++; }
        return worlds;
    }

    private void Play(string profile, string where, Action<ParamSet> change)
    {
        try
        {
            var settings = _data.NewParams(profile);
            change(settings);
            if (_data.Params.Any(p => p.Key == "world.seed")) settings.Set("world.seed", 1, ParamLayer.CommandLine);
            var world = new World(_data, settings, profile);
            _ops.UnionWith(world.EffectOps.Keys);
            foreach (string problem in world.Systems.SelectMany(s => s.Check(world))) _errors.Add(problem);
            var player = world.Join("Check", "check", "en", true);
            for (int i = 0; i < 20_000 && world.Day < 3; i++)
            {
                world.Tick(0.1);
                if (i % 50 == 0) world.HudFor(player);
            }
            world.Load(JsonNode.Parse(world.Save().ToJsonString())!.AsObject());
        }
        catch (Exception e) { _errors.Add($"{where}: {e.Message}"); }
    }

    /// <summary>Looks for texts and effects anywhere inside a content file.</summary>
    private void Walk(JsonElement e, string where, bool isEffect)
    {
        if (e.ValueKind == JsonValueKind.Array) { foreach (var item in e.EnumerateArray()) Walk(item, where, isEffect); return; }
        if (e.ValueKind != JsonValueKind.Object) return;
        if (e.Str("id") is { Length: > 0 } id) where += " > " + id;
        if (isEffect)
        {
            string type = e.Str("type", "modifier"), param = e.Str("param");
            if (!_ops.Contains(type)) _errors.Add($"{where}: unknown effect \"{type}\". Known: {string.Join(", ", _ops.Order(StringComparer.Ordinal))}.");
            if (type == "modifier" && _data.Params.FirstOrDefault(p => p.Key == param) is not { Type: ParamType.Number or ParamType.Integer, Client: false }) _errors.Add($"{where}: \"{param}\" is not a numeric setting of the world.");
            return;
        }
        if (Languages.Any(l => e.Get(l) is { ValueKind: JsonValueKind.String })) { Check(Text.From(e), where); return; }
        foreach (var p in e.EnumerateObject()) Walk(p.Value, where, p.Name is "effects" or "per_point");
    }
}

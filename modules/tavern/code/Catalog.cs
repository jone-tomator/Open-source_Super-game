using System.Text.Json;
using System.Text.Json.Nodes;
using SuperGame.Core;

namespace SuperGame.Modules.Tavern;

public sealed record Item(string Id, Text Name, string Station, double Price, double Cost, double PrepTime, string Shape, string Color);

/// <summary>A kind of guest: who they are, what they like, how long they wait.</summary>
public sealed record Folk(string Id, Text Name, double Weight, double MinReputation, double Patience, double Tip, double Speed,
    string[] Favorites, string[] Names, Text[] Lines, JsonElement Look);

public sealed record Upgrade(string Id, Text Name, Text Help, double Cost, double CostGrowth, int Max, JsonElement[] Effects);

/// <summary>What a tavern serves and to whom: modules/*/catalogs/*.json.</summary>
public sealed class Catalog
{
    public Dictionary<string, Item> Items { get; }
    public List<Folk> Folks { get; }
    public List<Upgrade> Upgrades { get; }
    public string[] StaffNames { get; }
    public JsonElement StaffLook { get; }

    public Catalog(JsonElement json)
    {
        Items = json.Items("items").Select(i => new Item(i.Str("id"), Text.From(i.Get("name")), i.Str("station"), i.Num("price"), i.Num("cost"), i.Num("prep_time", 1), i.Str("shape", "plate"), i.Str("color", "#ffffff"))).ToDictionary(i => i.Id);
        Folks = [.. json.Items("folks").Select(f => new Folk(f.Str("id"), Text.From(f.Get("name")), f.Num("weight", 1), f.Num("min_reputation"), f.Num("patience", 1), f.Num("tip", 1), f.Num("speed", 1),
            Strings(f, "favorites"), Strings(f, "names"), [.. f.Items("lines").Select(l => Text.From(l))], f.Get("look") ?? default))];
        Upgrades = [.. json.Items("upgrades").Select(u => new Upgrade(u.Str("id"), Text.From(u.Get("name")), Text.From(u.Get("help")), u.Num("cost"), u.Num("cost_growth", 1.5), (int)u.Num("max", 1), [.. u.Items("effects")]))];
        StaffNames = Strings(json, "staff_names");
        StaffLook = json.Get("staff_look") ?? default;
    }

    private static string[] Strings(JsonElement e, string name) => [.. e.Items(name).Select(s => s.GetString()!)];

    /// <summary>Turns lists of possible colours, hats and heights into one precise character.</summary>
    public static JsonObject RollLook(JsonElement look, Rng rng)
    {
        var o = new JsonObject();
        if (look.ValueKind != JsonValueKind.Object) return o;
        foreach (var part in look.EnumerateObject())
        {
            var v = part.Value;
            if (v.ValueKind != JsonValueKind.Array) { o[part.Name] = JsonNode.Parse(v.GetRawText()); continue; }
            if (v.GetArrayLength() == 2 && v[0].ValueKind == JsonValueKind.Number) o[part.Name] = Json.Round(rng.Range(v[0].GetDouble(), v[1].GetDouble()));
            else if (v.GetArrayLength() > 0) o[part.Name] = JsonNode.Parse(v[rng.Int(0, v.GetArrayLength())].GetRawText());
        }
        return o;
    }
}

/// <summary>Decides the price of a dish. Provided by the "economy" slot; without it, prices never move.</summary>
public interface IPricing
{
    double Price(World w, string itemId, double basePrice);
    void Sold(World w, string itemId);
}

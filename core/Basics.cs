using System.Buffers;
using System.Text.Encodings.Web;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace SuperGame.Core;

/// <summary>A problem in a data file or a setting, worded for the person who has to fix it.</summary>
public sealed class GameDataException(string message) : Exception(message);

/// <summary>Position on the ground, in metres. Height is stored separately by the few things that need it.</summary>
public readonly record struct Vec2(double X, double Z)
{
    public double Length => Math.Sqrt(X * X + Z * Z);
    public double DistanceTo(Vec2 o) => (this - o).Length;
    public static Vec2 operator +(Vec2 a, Vec2 b) => new(a.X + b.X, a.Z + b.Z);
    public static Vec2 operator -(Vec2 a, Vec2 b) => new(a.X - b.X, a.Z - b.Z);
    public static Vec2 operator *(Vec2 a, double k) => new(a.X * k, a.Z * k);
    /// <summary>Rotation around the vertical axis that makes a character at this point face <paramref name="target"/> (0 = towards -Z).</summary>
    public double YawTo(Vec2 target) => Math.Atan2(-(target.X - X), -(target.Z - Z));
}

/// <summary>Small seeded generator (SplitMix64). Same seed, same game, on every machine and every .NET version.</summary>
public sealed class Rng(ulong seed)
{
    private ulong _state = seed;

    public ulong NextULong()
    {
        ulong z = _state += 0x9E3779B97F4A7C15UL;
        z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9UL;
        z = (z ^ (z >> 27)) * 0x94D049BB133111EBUL;
        return z ^ (z >> 31);
    }

    public double Next() => (NextULong() >> 11) * (1.0 / (1UL << 53));
    public double Range(double min, double max) => min + (max - min) * Next();
    public int Int(int minInclusive, int maxExclusive) => maxExclusive <= minInclusive ? minInclusive : minInclusive + (int)(NextULong() % (ulong)(maxExclusive - minInclusive));
    public bool Chance(double probability) => Next() < probability;
    public T Pick<T>(IReadOnlyList<T> items) => items[Int(0, items.Count)];

    public T PickWeighted<T>(IReadOnlyList<T> items, Func<T, double> weight)
    {
        double roll = Next() * items.Sum(weight);
        foreach (var item in items)
        {
            roll -= weight(item);
            if (roll <= 0) return item;
        }
        return items[^1];
    }
}

/// <summary>
/// A sentence in several languages. In data files it is either a plain string or { "fr": "...", "en": "..." }.
/// Nothing shown to a player is ever written in code, so translators only touch JSON.
/// </summary>
public sealed class Text
{
    public const string Fallback = "en";
    private readonly Dictionary<string, string> _byLang;

    private Text(Dictionary<string, string> byLang, bool plain = false) => (_byLang, IsPlain) = (byLang, plain);

    public static readonly Text Empty = "";
    public static implicit operator Text(string same) => new(new() { [Fallback] = same }, true);

    /// <summary>Written as a single string: a name or a number that is the same in every language.</summary>
    public bool IsPlain { get; }

    public IReadOnlyCollection<string> Languages => _byLang.Keys;
    public string In(string lang) => _byLang.TryGetValue(lang, out var s) || _byLang.TryGetValue(Fallback, out s) ? s : _byLang.Values.First();

    /// <summary>Replaces {name} in every language.</summary>
    public Text With(string name, object value)
    {
        var copy = new Dictionary<string, string>();
        foreach (var (lang, s) in _byLang) copy[lang] = s.Replace("{" + name + "}", value is Text t ? t.In(lang) : Convert.ToString(value, System.Globalization.CultureInfo.InvariantCulture));
        return new(copy);
    }

    public static Text From(JsonElement? json)
    {
        if (json is not { } e) return Empty;
        if (e.ValueKind == JsonValueKind.String) return e.GetString()!;
        if (e.ValueKind == JsonValueKind.Object) return new(e.EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString() ?? ""));
        return Empty;
    }
}

/// <summary>Helpers to read hand-written JSON: comments and trailing commas are allowed, errors name the file.</summary>
public static class Json
{
    private static readonly JsonDocumentOptions Options = new() { CommentHandling = JsonCommentHandling.Skip, AllowTrailingCommas = true };
    private static readonly JsonSerializerOptions Compact = new() { Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping };
    private static readonly JsonSerializerOptions Indented = new(Compact) { WriteIndented = true };

    public static JsonElement ReadFile(string path)
    {
        try
        {
            using var doc = JsonDocument.Parse(File.ReadAllText(path), Options);
            // Written again without the comments: GetRawText() would keep them, and strict readers refuse them.
            var clean = new ArrayBufferWriter<byte>();
            using (var writer = new Utf8JsonWriter(clean)) doc.RootElement.WriteTo(writer);
            return JsonDocument.Parse(clean.WrittenMemory).RootElement.Clone();
        }
        catch (JsonException e) { throw new GameDataException($"{path}: invalid JSON, line {e.LineNumber + 1}: {e.Message}"); }
    }

    /// <summary>Accents stay readable instead of becoming \u00E9.</summary>
    public static string Write(this JsonNode node, bool indented = false) => node.ToJsonString(indented ? Indented : Compact);

    public static JsonElement? Get(this JsonElement e, string name) =>
        e.ValueKind == JsonValueKind.Object && e.TryGetProperty(name, out var v) && v.ValueKind != JsonValueKind.Null ? v : null;

    public static string Str(this JsonElement e, string name, string fallback = "") => e.Get(name) is { ValueKind: JsonValueKind.String } v ? v.GetString()! : fallback;
    public static double Num(this JsonElement e, string name, double fallback = 0) => e.Get(name) is { ValueKind: JsonValueKind.Number } v ? v.GetDouble() : fallback;
    public static bool Flag(this JsonElement e, string name, bool fallback = false) => e.Get(name) is { ValueKind: JsonValueKind.True or JsonValueKind.False } v ? v.GetBoolean() : fallback;
    public static IEnumerable<JsonElement> Items(this JsonElement e, string name) => e.Get(name) is { ValueKind: JsonValueKind.Array } v ? v.EnumerateArray() : [];

    /// <summary>A value that can change with the rank of an ability: 3 is the same at every rank, [1, 2, 4] gives one value per rank.</summary>
    public static double? Ranked(this JsonElement e, string name, int rank) => e.Get(name) switch
    {
        { ValueKind: JsonValueKind.Number } v => v.GetDouble(),
        { ValueKind: JsonValueKind.Array } v when v.GetArrayLength() > 0 => v[Math.Clamp(rank, 1, v.GetArrayLength()) - 1].GetDouble(),
        _ => null,
    };

    public static JsonNode Node(object v) => v switch { double d => JsonValue.Create(d), bool b => JsonValue.Create(b), _ => JsonValue.Create(v.ToString()!) };
    public static double Round(double v, int digits = 2) => Math.Round(v, digits, MidpointRounding.AwayFromZero);
    public static double Num(this JsonObject o, string name, double fallback = 0) => o.TryGetPropertyValue(name, out var n) && n is JsonValue v && v.TryGetValue(out double d) ? d : fallback;
    public static string Str(this JsonObject o, string name, string fallback = "") => o.TryGetPropertyValue(name, out var n) && n is JsonValue v && v.TryGetValue(out string? s) ? s : fallback;
}

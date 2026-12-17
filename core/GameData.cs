using System.Reflection;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace SuperGame.Core;

/// <summary>Marks a class as one implementation of a slot, for example [Slot("rpg", "hero")].</summary>
[AttributeUsage(AttributeTargets.Class)]
public sealed class SlotAttribute(string slot, string id) : Attribute
{
    public string Slot { get; } = slot;
    public string Id { get; } = id;
}

/// <summary>One folder of modules/. A module may hold data, code, or both.</summary>
public sealed record ModuleInfo(string Id, string Version, Text Name, Text Description, string[] Requires, string Directory, JsonElement Json);

/// <summary>A "branch" of the game: a named set of values, applied on top of the defaults.</summary>
public sealed record Profile(string Id, Text Name, Text Description, double Order, string Extends, IReadOnlyDictionary<string, JsonElement> Values);

/// <summary>Everything read from modules/ and profiles/. Immutable once loaded.</summary>
public sealed class GameData
{
    public const string None = "none";
    /// <summary>Content folders that a module can contain. Each file inside is one selectable pack.</summary>
    public static readonly string[] PackKinds = ["themes", "catalogs", "zones", "data"];

    private readonly Dictionary<(string Kind, string Id), JsonElement> _packs = [];
    private readonly Dictionary<(string Slot, string Id), Type> _systems = [];
    private readonly Dictionary<string, Text> _strings = new(StringComparer.Ordinal);

    public required string Root { get; init; }
    public List<ModuleInfo> Modules { get; } = [];
    public List<ParamDef> Params { get; } = [];
    public Dictionary<string, Profile> Profiles { get; } = [];
    public IReadOnlyDictionary<string, Text> Strings => _strings;

    public Text T(string key) => _strings.TryGetValue(key, out var t) ? t : throw new GameDataException($"Missing text \"{key}\" in modules/*/strings.json.");
    public JsonElement Pack(string kind, string id) => _packs.TryGetValue((kind, id), out var e) ? e : throw new GameDataException($"No \"{id}\" in modules/*/{kind}/.");
    public IEnumerable<string> PackIds(string kind) => _packs.Keys.Where(k => k.Kind == kind).Select(k => k.Id);
    public IEnumerable<(string Kind, string Id, JsonElement Json)> Packs => _packs.Select(p => (p.Key.Kind, p.Key.Id, p.Value));

    public ISystem? Create(string slot, string id) =>
        id == None ? null
        : _systems.TryGetValue((slot, id), out var type) ? (ISystem)Activator.CreateInstance(type)!
        : throw new GameDataException($"No code provides \"{id}\" for the slot \"{slot}\".");

    /// <summary>Finds the folder that contains modules/ and profiles/, starting from here and going up.</summary>
    public static string FindRoot(string start)
    {
        for (var dir = new DirectoryInfo(start); dir != null; dir = dir.Parent)
            if (Directory.Exists(Path.Combine(dir.FullName, "modules", "base")) && Directory.Exists(Path.Combine(dir.FullName, "profiles")))
                return dir.FullName;
        throw new GameDataException($"Cannot find the modules/ and profiles/ folders from {start}.");
    }

    public static GameData Load(string root, params Assembly[] code)
    {
        var data = new GameData { Root = root };
        data.LoadModules(Path.Combine(root, "modules"));
        foreach (var type in code.SelectMany(a => a.GetTypes()))
            if (type.GetCustomAttribute<SlotAttribute>() is { } slot && !data._systems.TryAdd((slot.Slot, slot.Id), type))
                throw new GameDataException($"Two classes provide \"{slot.Id}\" for the slot \"{slot.Slot}\".");
        data.FillChoices();
        foreach (string file in Directory.GetFiles(Path.Combine(root, "profiles"), "*.json").Order(StringComparer.Ordinal)) data.LoadProfile(file);
        return data;
    }

    private void LoadModules(string folder)
    {
        var found = new Dictionary<string, ModuleInfo>();
        foreach (string dir in Directory.GetDirectories(folder).Order(StringComparer.Ordinal))
        {
            string file = Path.Combine(dir, "module.json");
            if (!File.Exists(file)) continue;
            var json = Json.ReadFile(file);
            string id = json.Str("id");
            if (id != Path.GetFileName(dir)) throw new GameDataException($"{file}: the id \"{id}\" must be the folder name.");
            found[id] = new ModuleInfo(id, json.Str("version", "0.0.0"), Text.From(json.Get("name")), Text.From(json.Get("description")),
                [.. json.Items("requires").Select(r => r.GetString()!)], dir, json);
        }

        var visiting = new HashSet<string>();
        void Visit(string id, string askedBy)
        {
            if (Modules.Any(m => m.Id == id)) return;
            if (!found.TryGetValue(id, out var module)) throw new GameDataException($"Module \"{askedBy}\" requires \"{id}\", which is not installed.");
            if (!visiting.Add(id)) throw new GameDataException($"Modules require each other in a loop, through \"{id}\".");
            foreach (string r in module.Requires) Visit(r, id);
            Modules.Add(module);
            LoadModule(module);
        }
        foreach (string id in found.Keys) Visit(id, id);
    }

    private void LoadModule(ModuleInfo module)
    {
        string path = Path.Combine(module.Directory, "params");
        if (Directory.Exists(path))
            foreach (string file in Directory.GetFiles(path, "*.json").Order(StringComparer.Ordinal))
                Params.AddRange(ReadParams(file, module.Id));

        path = Path.Combine(module.Directory, "strings.json");
        if (File.Exists(path))
            foreach (var entry in Json.ReadFile(path).EnumerateObject()) _strings[entry.Name] = Text.From(entry.Value);

        foreach (string kind in PackKinds)
        {
            path = Path.Combine(module.Directory, kind);
            if (!Directory.Exists(path)) continue;
            foreach (string file in Directory.GetFiles(path, "*.json").Order(StringComparer.Ordinal))
                if (!_packs.TryAdd((kind, Path.GetFileNameWithoutExtension(file)), Json.ReadFile(file)))
                    throw new GameDataException($"{file}: another module already has {kind}/{Path.GetFileName(file)}.");
        }
    }

    private static IEnumerable<ParamDef> ReadParams(string file, string module)
    {
        var json = Json.ReadFile(file);
        var category = Text.From(json.Get("category"));
        foreach (var p in json.Items("params"))
        {
            string key = p.Str("key");
            if (key == "" || !Enum.TryParse<ParamType>(p.Str("type"), true, out var type)) throw new GameDataException($"{file}: setting \"{key}\" needs a key and a valid type.");
            if (p.Get("default") is not { } def) throw new GameDataException($"{file}: setting \"{key}\" has no default.");
            bool numeric = type is ParamType.Number or ParamType.Integer;
            if (numeric && (p.Get("min") is null || p.Get("max") is null)) throw new GameDataException($"{file}: setting \"{key}\" needs min and max.");
            var result = new ParamDef
            {
                Key = key, Type = type, Module = module, Category = category, Label = Text.From(p.Get("label")), Help = Text.From(p.Get("help")),
                Min = p.Num("min", double.MinValue), Max = p.Num("max", double.MaxValue), Step = p.Num("step", type == ParamType.Integer ? 1 : 0.01),
                Unit = p.Str("unit"), Slot = p.Str("slot"), Client = p.Flag("client", json.Flag("client")), Restart = p.Flag("restart"),
                Default = def.ValueKind switch
                {
                    JsonValueKind.Number when numeric => def.GetDouble(),
                    JsonValueKind.True or JsonValueKind.False when type == ParamType.Bool => def.GetBoolean(),
                    JsonValueKind.String when type is ParamType.Choice or ParamType.Text => def.GetString()!,
                    _ => throw new GameDataException($"{file}: the default of \"{key}\" does not match its type."),
                },
            };
            foreach (var c in p.Items("choices")) result.Choices.Add((c.Str("value"), Text.From(c.Get("label"))));
            result.PackKind = p.Str("pack");
            yield return result;
        }
    }

    /// <summary>A new folder in modules/ shows up in the menus by itself: choices come from what is installed.</summary>
    private void FillChoices()
    {
        foreach (var p in Params.Where(p => p.Type == ParamType.Choice))
        {
            if (p.PackKind != "")
                foreach (string id in PackIds(p.PackKind)) p.Choices.Add((id, Text.From(Pack(p.PackKind, id).Get("name"))));
            if (p.Slot == "") continue;
            p.Choices.Add((None, T("slot.none")));
            foreach (var m in Modules)
                if (m.Json.Get("provides")?.Get(p.Slot) is { ValueKind: JsonValueKind.Object } provided)
                    foreach (var impl in provided.EnumerateObject())
                    {
                        if (!_systems.ContainsKey((p.Slot, impl.Name))) throw new GameDataException($"Module \"{m.Id}\" announces {p.Slot}/{impl.Name} but no class has [Slot(\"{p.Slot}\", \"{impl.Name}\")].");
                        p.Choices.Add((impl.Name, Text.From(impl.Value)));
                    }
        }
    }

    private void LoadProfile(string file)
    {
        var json = Json.ReadFile(file);
        string id = Path.GetFileNameWithoutExtension(file);
        var values = json.Get("set") is { ValueKind: JsonValueKind.Object } set ? set.EnumerateObject().ToDictionary(p => p.Name, p => p.Value) : [];
        Profiles[id] = new Profile(id, Text.From(json.Get("name")), Text.From(json.Get("description")), json.Num("order", 100), json.Str("extends"), values);
    }

    /// <summary>Writes a new branch: an existing one plus the settings changed above it. Returns its id, which is the name of its file.</summary>
    public string CreateProfile(string name, string basedOn, ParamSet values)
    {
        var changes = values.Export(ParamLayer.File);
        if ((name = name.Trim()) == "" || changes.Count == 0) throw new GameDataException("A new branch needs a name and at least one changed setting.");
        const string accented = "àâäáãåçéèêëíìîïñóòôöõúùûüÿ", plain = "aaaaaaceeeeiiiinooooouuuuy";
        string id = string.Concat(name.ToLowerInvariant().Select(c => accented.IndexOf(c) is >= 0 and var i ? plain[i] : char.IsAsciiLetterOrDigit(c) ? c : '_')).Trim('_');
        if (id == "") id = "branch";
        string File(string id) => Path.Combine(Root, "profiles", id + ".json");
        string free = id;
        for (int i = 2; System.IO.File.Exists(File(free)); i++) free = $"{id}_{i}";

        var about = T("branch.description").With("name", Profiles[basedOn].Name).With("count", changes.Count);
        var json = new JsonObject
        {
            ["name"] = name, ["description"] = new JsonObject(about.Languages.Select(l => KeyValuePair.Create(l, (JsonNode?)JsonValue.Create(about.In(l))))),
            ["order"] = 100, ["extends"] = basedOn, ["set"] = changes,
        };
        System.IO.File.WriteAllText(File(free), json.Write(indented: true) + "\n");
        return free;
    }

    /// <summary>Settings of one branch. Errors name the profile, so that a broken branch is easy to fix.</summary>
    public ParamSet NewParams(string profileId)
    {
        var set = new ParamSet(Params);
        var chain = new List<Profile>();
        for (string id = profileId; id != "";)
        {
            if (!Profiles.TryGetValue(id, out var p)) throw new GameDataException($"Unknown profile \"{id}\". Available: {string.Join(", ", Profiles.Keys)}.");
            if (chain.Contains(p)) throw new GameDataException($"Profile \"{profileId}\" extends itself.");
            chain.Insert(0, p);
            id = p.Extends;
        }
        foreach (var profile in chain)
            foreach (var (key, value) in profile.Values)
            {
                try { set.Set(key, value, ParamLayer.Profile); }
                catch (GameDataException e) { throw new GameDataException($"profiles/{profile.Id}.json: {e.Message}"); }
            }
        return set;
    }

    /// <summary>What a menu needs before any world exists.</summary>
    public JsonObject Describe(string lang) => new()
    {
        ["languages"] = new JsonArray([.. _strings["ui.play"].Languages.Select(l => (JsonNode)l)]), // Translating this word is enough to add a language.
        ["modules"] = new JsonArray([.. Modules.Select(m => (JsonNode)new JsonObject { ["id"] = m.Id, ["version"] = m.Version, ["name"] = m.Name.In(lang), ["description"] = m.Description.In(lang) })]),
        ["profiles"] = new JsonArray([.. Profiles.Values.OrderBy(p => p.Order).Select(p => (JsonNode)new JsonObject { ["id"] = p.Id, ["name"] = p.Name.In(lang), ["description"] = p.Description.In(lang), ["values"] = NewParams(p.Id).Export() })]),
        ["params"] = new JsonArray([.. Params.Select(p => (JsonNode)p.Describe(lang))]),
        ["strings"] = new JsonObject(_strings.Where(s => s.Key.StartsWith("ui.", StringComparison.Ordinal)).Select(s => KeyValuePair.Create(s.Key, (JsonNode?)JsonValue.Create(s.Value.In(lang))))),
        ["themes"] = new JsonObject(PackIds("themes").Select(id => KeyValuePair.Create(id, JsonNode.Parse(Pack("themes", id).GetRawText())))),
        ["zones"] = new JsonObject(PackIds("zones").Select(id => KeyValuePair.Create(id, JsonNode.Parse(Pack("zones", id).GetRawText())))),
    };
}

using System.Net;
using System.Text.Json;
using SuperGame.Core;
using SuperGame.Server;

const string Help = """
    SuperGame server - runs the rules of the game, without any graphics.

      --profile <id>       branch of the game to play (see profiles/)     default: the one of the save, or classic
      --set <key>=<value>  change one setting, can be repeated
      --settings <file>    JSON file of settings, { "key": value }
      --port <n>           default 7777
      --public             accept players from other computers (default: this computer only)
      --local-admin        players on this computer may change the settings
      --admin-key <key>    players who give this key may change the settings
      --save <file>        load this save and write to it
      --stop-when-empty <seconds>
      --allow-origin <url> web page allowed to connect (for a browser client)

      --check              verify every module and every profile, then exit
      --describe <lang>    print the profiles and all the settings as JSON, then exit
      --list-settings      print every setting with its value, then exit
      --create-branch <name>  write a new branch in profiles/: the one of --profile plus the settings given above, then exit
    """;

string Root() => Environment.GetEnvironmentVariable("SUPERGAME_ROOT") ?? GameData.FindRoot(AppContext.BaseDirectory);
GameData Load() => GameData.Load(Root(), typeof(SuperGame.Modules.Tavern.TavernSystem).Assembly);

try
{
    Console.OutputEncoding = System.Text.Encoding.UTF8;
    var options = new ServerOptions();
    var origins = new HashSet<string>();
    string profile = "", settings = "", create = "";
    var sets = new List<(string Key, string Value)>();
    bool list = false;

    for (int i = 0; i < args.Length; i++)
    {
        string Next() => i + 1 < args.Length ? args[++i] : throw new GameDataException($"{args[i]} needs a value.");
        switch (args[i])
        {
            case "--help" or "-h": Console.WriteLine(Help); return 0;
            case "--check": return Checker.Run(Load(), Console.Out);
            // Plain ASCII on purpose (\u00E9 instead of é): programs that read this output disagree about encodings.
            case "--describe": Console.WriteLine(Load().Describe(Next()).ToJsonString()); return 0;
            case "--list-settings": list = true; break;
            case "--create-branch": create = Next(); break;
            case "--profile": profile = Next(); break;
            case "--settings": settings = Next(); break;
            case "--set":
                string[] pair = Next().Split('=', 2);
                sets.Add((pair[0], pair.Length == 2 ? pair[1] : throw new GameDataException($"--set {pair[0]}: write key=value.")));
                break;
            case "--port": options = options with { Port = int.Parse(Next()) }; break;
            case "--public": options = options with { Address = IPAddress.Any }; break;
            case "--local-admin": options = options with { LocalAdmin = true }; break;
            case "--admin-key": options = options with { AdminKey = Next() }; break;
            case "--save": options = options with { SavePath = Next() }; break;
            case "--stop-when-empty": options = options with { StopWhenEmpty = double.Parse(Next()) }; break;
            case "--allow-origin": origins.Add(Next()); break;
            default: throw new GameDataException($"Unknown option {args[i]}. Try --help.");
        }
    }

    var data = Load();
    JsonElement? save = options.SavePath != "" && File.Exists(options.SavePath) ? Json.ReadFile(options.SavePath) : null;
    if (profile == "") profile = save?.Str("profile", "classic") ?? "classic";
    var values = data.NewParams(profile);
    if (save?.Get("settings") is { ValueKind: JsonValueKind.Object } saved)
        foreach (var p in saved.EnumerateObject())
        {
            // A save must survive a setting that was renamed or removed by a newer version.
            try { values.Set(p.Name, p.Value, ParamLayer.File); }
            catch (GameDataException e) { Console.Error.WriteLine($"WARNING setting of the save ignored: {e.Message}"); }
        }
    if (settings != "") foreach (var p in Json.ReadFile(settings).EnumerateObject()) values.Set(p.Name, p.Value, ParamLayer.File);
    foreach (var (key, value) in sets) values.Set(key, value, ParamLayer.CommandLine);
    if (create != "") { Console.WriteLine("CREATED " + data.CreateProfile(create, profile, values)); return 0; }
    if (list)
    {
        foreach (var d in values.Definitions) Console.WriteLine($"{d.Key,-34} {values.Raw(d.Key),-12} {d.Label.In("en")}");
        return 0;
    }

    var world = new World(data, values, profile);
    var server = new GameServer(world, options with { AllowedOrigins = origins });
    Console.CancelKeyPress += (_, e) => { e.Cancel = true; server.Stop(); };
    Console.WriteLine($"READY port={server.Port} profile={profile} seed={world.Seed} modules={data.Modules.Count} settings={data.Params.Count}");
    server.Run();
    return 0;
}
catch (Exception e) when (e is GameDataException or FormatException or IOException or UnauthorizedAccessException or System.Net.Sockets.SocketException)
{
    Console.Error.WriteLine("ERROR " + e.Message);
    return 1;
}

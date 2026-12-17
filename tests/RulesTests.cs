using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;
using SuperGame.Core;
using SuperGame.Modules.Tavern;

namespace SuperGame.Tests;

public static class Settings
{
    private static ParamSet New() => new([
        new ParamDef { Key = "a.speed", Type = ParamType.Number, Default = 4.0, Min = 0, Max = 10 },
        new ParamDef { Key = "a.count", Type = ParamType.Integer, Default = 2.0, Min = 1, Max = 9 },
        new ParamDef { Key = "a.on", Type = ParamType.Bool, Default = true },
    ]);

    [Test]
    public static void A_higher_layer_wins_and_removing_it_shows_the_one_below()
    {
        var s = New();
        s.Set("a.speed", 5, ParamLayer.Profile);
        s.Set("a.speed", 7, ParamLayer.Live);
        s.Set("a.speed", 6, ParamLayer.File);
        Check.Same(7, s.Number("a.speed"));
        s.Set("a.speed", null, ParamLayer.Live);
        Check.Same(6, s.Number("a.speed"));
        Check.That(s.Origin("a.speed") == ParamLayer.File);
        s.Set("a.speed", null, ParamLayer.File);
        s.Set("a.speed", null, ParamLayer.Profile);
        Check.Same(4, s.Number("a.speed"));
    }

    [Test]
    public static void Values_are_checked_and_errors_help()
    {
        var s = New();
        s.Set("a.speed", "999", ParamLayer.Live);
        Check.Same(10, s.Number("a.speed"));
        s.Set("a.count", 3.6, ParamLayer.Live);
        Check.Same(4, s.Int("a.count"));
        Check.That(Check.Throws(() => s.Number("a.sped")).Contains("Did you mean \"a.speed\""));
        Check.That(Check.Throws(() => s.Set("a.speed", "fast", ParamLayer.Live)).Contains("not a number"));
        Check.That(Check.Throws(() => s.Set("a.speed", double.NaN, ParamLayer.Live)).Contains("not a number"));
        Check.That(Check.Throws(() => s.Set("a.on", "maybe", ParamLayer.Live)).Contains("not true or false"));
    }

    [Test]
    public static void Modifiers_add_then_multiply_for_one_owner_or_for_all_and_expire()
    {
        var s = New();
        s.Modifiers.Put(new Modifier("a.speed", 1, 1, "boots", 12));
        s.Modifiers.Put(new Modifier("a.speed", 0, 1.5, "rain"));
        Check.Same(7.5, s.Number("a.speed", 12));
        Check.Same(6, s.Number("a.speed", 99));
        s.Modifiers.Put(new Modifier("a.speed", 2, 1, "boots", 12)); // Replaced, not stacked.
        Check.Same(9, s.Number("a.speed", 12));
        s.Modifiers.Put(new Modifier("a.speed", 0, 100, "spell", 12, Until: 5));
        Check.Same(10, s.Number("a.speed", 12)); // Never beyond the limits of the setting.
        s.Modifiers.Expire(5);
        Check.Same(9, s.Number("a.speed", 12));
        s.Modifiers.Remove("boo", 12);
        Check.Same(6, s.Number("a.speed", 12));
    }

    /// <summary>The promise of the project: everything that can be tuned is in the menu, and everything in the menu does something.</summary>
    [Test]
    public static void Every_setting_is_used_and_every_used_setting_is_declared()
    {
        string[] Sources(string folder, string pattern) => Directory.Exists(Path.Combine(Game.Root, folder))
            ? [.. Directory.GetFiles(Path.Combine(Game.Root, folder), pattern, SearchOption.AllDirectories).Select(File.ReadAllText)] : [];
        string[] code = [.. Sources("core", "*.cs"), .. Sources("modules", "*.cs"), .. Sources("server", "*.cs")];
        string rules = string.Join('\n', code);
        string godot = string.Join('\n', Sources("clients/godot", "*.gd"));

        foreach (var p in Game.Data.Params.Where(p => p.Slot == "")) // Slots are found by their "slot" field, not by their name.
        {
            if (p.Client && godot == "") continue;
            Check.That((p.Client || p.Key == "world.theme" ? godot == "" || godot.Contains($"\"{p.Key}\"") : rules.Contains($"\"{p.Key}\"")), $"{p.Key} is declared but never used");
        }
        var known = Game.Data.Params.Select(p => p.Key).ToHashSet();
        foreach (Match m in Regex.Matches(rules, @"\.(?:Number|Int|Flag|Choice|GrantXp)\((?:p, |player, )?""([a-z_]+\.[a-z_]+)"""))
            Check.That(known.Contains(m.Groups[1].Value), $"{m.Groups[1].Value} is used but not declared");
    }
}

public static class Content
{
    [Test]
    public static void Every_module_profile_and_translation_is_valid()
    {
        var report = new StringWriter();
        Check.That(Checker.Run(Game.Data, report) == 0, report.ToString());
    }

    [Test]
    public static void Paths_avoid_walls_and_furniture()
    {
        var zone = new Zone("tavern", Game.Data.Pack("zones", "tavern"));
        Check.That(zone.Tables.Count == 6 && zone.Tables.All(t => t.Seats.Count == 4));
        Vec2 at = zone.Spawns("guest")[0];
        var seat = zone.Tables[0].Seats[0];
        var path = zone.FindPath(at, seat.Position);
        Check.That(path.Count > 2 && path[^1] == seat.Position);
        foreach (var next in path)
        {
            for (double d = 0; d < 1; d += 0.02)
            {
                var p = at + (next - at) * d;
                Check.That(!zone.IsWall(p) && zone.At(p) != 'T', $"{p} is {zone.At(p)}");
            }
            at = next;
        }
        Check.That(zone.FindPath(new Vec2(15, 12), new Vec2(5.5, 2.5)).Count == 0 || zone.IsWalkable(5, 2) == false);
    }

    [Test]
    public static void Broken_data_gives_an_error_that_names_the_file()
    {
        Check.That(Check.Throws(() => Game.Data.NewParams("nothing")).Contains("classic"));
        string folder = Directory.CreateTempSubdirectory("supergame-test-").FullName;
        try
        {
            Directory.CreateDirectory(Path.Combine(folder, "modules", "base"));
            Directory.CreateDirectory(Path.Combine(folder, "profiles"));
            File.WriteAllText(Path.Combine(folder, "modules", "base", "module.json"), """{ "id": "base", "requires": ["ghost"] }""");
            Check.That(Check.Throws(() => GameData.Load(folder)).Contains("ghost"));
            File.WriteAllText(Path.Combine(folder, "modules", "base", "module.json"), """{ "id": "base" """);
            Check.That(Check.Throws(() => GameData.Load(folder)).Contains("module.json"));
        }
        finally { Directory.Delete(folder, true); }
    }

    /// <summary>Runs a test on a copy of the content, which it can change.</summary>
    private static void OnACopy(Action<string> test)
    {
        string folder = Directory.CreateTempSubdirectory("supergame-test-").FullName;
        try
        {
            foreach (string file in new[] { "modules", "profiles" }.SelectMany(d => Directory.GetFiles(Path.Combine(Game.Root, d), "*.json", SearchOption.AllDirectories)))
            {
                string copy = Path.Combine(folder, Path.GetRelativePath(Game.Root, file));
                Directory.CreateDirectory(Path.GetDirectoryName(copy)!);
                File.Copy(file, copy);
            }
            test(folder);
        }
        finally { Directory.Delete(folder, true); }
    }

    [Test]
    public static void A_new_language_only_needs_texts() => OnACopy(folder =>
    {
        string file = Path.Combine(folder, "modules/base/strings.json"), old = "\"en\": \"Play\"", texts = File.ReadAllText(file);
        Check.That(texts.Contains(old));
        File.WriteAllText(file, texts.Replace(old, old + ", \"es\": \"Jugar\""));
        var data = GameData.Load(folder, typeof(TavernSystem).Assembly);
        var spanish = data.Describe("es");
        Check.That(spanish["languages"]!.ToJsonString() == "[\"fr\",\"en\",\"es\"]", spanish["languages"]!.ToJsonString());
        Check.That(spanish["strings"]!["ui.play"]!.GetValue<string>() == "Jugar" && spanish["strings"]!["ui.quit"]!.GetValue<string>() == "Quit", "English is shown for what is not translated yet");
        Check.That(Checker.Run(data, TextWriter.Null) == 0);
    });

    [Test]
    public static void Changed_settings_become_a_new_branch() => OnACopy(folder =>
    {
        var data = GameData.Load(folder, typeof(TavernSystem).Assembly);
        var values = data.NewParams("hero");
        Check.That(Check.Throws(() => data.CreateProfile("Nothing new", "hero", values)).Contains("changed setting"));
        values.Set("guests.max", 60, ParamLayer.File);
        values.Set("rpg.system", "implants", ParamLayer.CommandLine);
        string first = data.CreateProfile(" L'Été à Âme ! ", "hero", values), second = data.CreateProfile("L'été à âme", "hero", values), other = data.CreateProfile("酒場", "hero", values);
        Check.That((first, second, other) == ("l_ete_a_ame", "l_ete_a_ame_2", "branch"), $"{first}, {second}, {other}");

        data = GameData.Load(folder, typeof(TavernSystem).Assembly);
        var branch = data.Profiles[first];
        Check.That(branch.Extends == "hero" && branch.Name.In("en") == "L'Été à Âme !" && branch.Description.In("fr").Contains("Taverne des héros"));
        var created = data.NewParams(first);
        Check.That(created.Int("guests.max") == 60 && created.Choice("rpg.system") == "implants" && created.Int("guests.group_max") == 4);
        Check.That(Checker.Run(data, TextWriter.Null) == 0);
    });
}

public static class Playing
{
    private static void DayWorks(string profile)
    {
        var game = new Game(profile, bots: 2);
        game.RunToDay(3);
        foreach (var bot in game.Bots)
        {
            Check.That(bot.Errors.Count == 0, string.Join(" | ", bot.Errors));
            Check.That(bot.Corrections == 0, $"{bot.Corrections} corrections");
            Check.That(bot.Level > 1, $"level {bot.Level}");
        }
        Check.That(game.Tavern.Yesterday!.Served > 5, $"{game.Tavern.Yesterday.Served} served");
    }

    [Test] public static void Two_days_of_classic() => DayWorks("classic");
    [Test] public static void Two_days_of_hero() => DayWorks("hero");
    [Test] public static void Two_days_of_neon() => DayWorks("neon");
    [Test] public static void Two_days_of_zen() => DayWorks("zen");
    [Test] public static void Two_days_of_hardcore() => DayWorks("hardcore");

    [Test]
    public static void Hired_staff_run_the_tavern_alone()
    {
        var game = new Game("classic", bots: 0, settings: [("staff.start", 3)]);
        while (game.World.Day < 2) game.World.Tick(0.05);
        Check.That(game.Tavern.Yesterday!.Served > 5, $"{game.Tavern.Yesterday.Served} served");
    }

    [Test]
    public static void The_same_seed_gives_the_same_game()
    {
        string Play() { var game = new Game("neon", bots: 2, reckless: true); game.Run(400); return game.World.Save().ToJsonString(); }
        Check.That(Play() == Play());
    }

    [Test]
    public static void Every_button_can_be_pressed_without_breaking_anything()
    {
        foreach (string profile in (string[])["hero", "neon"])
        {
            var game = new Game(profile, bots: 3, reckless: true, settings: [("economy.start_gold", 5000), ("xp.multiplier", 20)]);
            game.Run(900);
            Check.That(game.Bots.All(b => b.Errors.Count == 0), string.Join(" | ", game.Bots.SelectMany(b => b.Errors)));
            var pressed = game.Bots.SelectMany(b => b.Pressed).ToHashSet();
            foreach (string action in profile == "hero" ? (string[])["rpg.pick", "rpg.learn", "rpg.cast", "rpg.change"] : ["rpg.attribute", "rpg.perk", "rpg.install", "rpg.remove", "rpg.cast", "rpg.reset"])
                Check.That(pressed.Contains(action), $"{profile}: {action} was never possible");
        }
    }

    [Test]
    public static void Without_impatience_nobody_leaves_before_closing_time()
    {
        var game = new Game("zen", bots: 0);
        while (game.World.Hour < 22) game.World.Tick(0.05);
        Check.That(game.Tavern.Guests.Count > 0 && game.Tavern.Today.Lost == 0);
        while (game.World.Day == 1 && game.World.Time < 5000) game.World.Tick(0.05);
        Check.That(game.World.Time < 600 && game.Tavern.Yesterday!.Lost == 0, $"{game.World.Time}");
    }

    [Test]
    public static void Slow_motion_does_not_slow_the_players()
    {
        var game = new Game("classic", bots: 1, settings: [("time.speed", 0.1)]);
        game.Run(60);
        Check.That(game.Bots.First().Corrections == 0 && Math.Abs(game.World.Time - 6) < 0.2, $"{game.World.Time}");
    }

    [Test]
    public static void A_tavern_that_never_closes_still_pays_its_rent()
    {
        var game = new Game("classic", bots: 1, settings: [("tavern.open_hour", 0), ("tavern.close_hour", 47), ("time.seconds_per_hour", 5)]);
        game.RunToDay(4);
        Check.That(game.Tavern.Yesterday!.Spent >= 15, $"{game.Tavern.Yesterday.Spent}");
    }
}

public static class Branches
{
    [Test]
    public static void Rpg_systems_are_replaced_while_playing_and_nothing_is_lost()
    {
        var game = new Game("hero");
        var bot = game.Bots.First();
        var player = game.PlayerOf(bot);
        player.Xp = 5000;
        game.World.GrantXp(player, "xp.day");
        game.World.Command(player, "rpg.pick", "gorm");
        game.World.Command(player, "rpg.learn", "steel_arms");
        double xp = player.Xp, strong = game.World.Number("stations.prep_time", player);
        Check.That(strong < 0.95, $"{strong}");

        game.World.Params.Set("rpg.system", "implants", ParamLayer.Live);
        Check.Same(1, game.World.Number("stations.prep_time", player)); // Everything the heroes gave is gone...
        game.World.Command(player, "rpg.attribute", "body");
        Check.That(game.World.Number("player.carry_slots", player) > 2);
        game.World.Params.Set("rpg.system", "none", ParamLayer.Live);
        Check.Same(2, game.World.Number("player.carry_slots", player));
        Check.That(!game.World.Params.Modifiers.All.Any());

        game.World.Params.Set("rpg.system", "hero", ParamLayer.Live);
        Check.Same(strong, game.World.Number("stations.prep_time", player)); // ...and comes back with them.
        Check.Same(xp, player.Xp);
    }

    [Test]
    public static void Hero_abilities_cost_mana_and_have_cooldowns()
    {
        var game = new Game("hero", settings: [("world.seed", 3)]);
        var p = game.PlayerOf(game.Bots.First());
        var w = game.World;
        JsonArray Abilities() => w.HudFor(p).ToJson()["abilities"]!.AsArray();
        double Mana() => w.HudFor(p).ToJson()["bars"]!.AsArray().Single(b => b!["id"]!.GetValue<string>() == "mana")!["value"]!.GetValue<double>();
        w.Command(p, "rpg.pick", "lise");
        w.Command(p, "rpg.cast", "1");
        Check.Same(4 * 1.075, w.Number("player.move_speed", p)); // Agility 25, but the ability is not learned yet.
        w.Command(p, "rpg.learn", "dance_step");
        double mana = Mana();
        w.Command(p, "rpg.cast", "1");
        Check.That(w.Number("player.move_speed", p) > 5 && Mana() == mana - 35);
        Check.That(!Abilities()[0]!["ready"]!.GetValue<bool>());
        w.Command(p, "rpg.learn", "frozen_moment"); // Level 1: no point left and the ultimate needs level 6.
        Check.That(Abilities()[3]!["rank"]!.GetValue<int>() == 0);
        for (int i = 0; i < 20 * 16; i++) w.Tick(0.05);
        Check.Same(4 * 1.075, w.Number("player.move_speed", p));
        Check.That(Abilities()[0]!["ready"]!.GetValue<bool>());
    }

    [Test]
    public static void Implants_are_limited_by_the_body_and_cost_humanity()
    {
        var game = new Game("neon", settings: [("economy.start_gold", 1000), ("economy.system", "none")]);
        var p = game.PlayerOf(game.Bots.First());
        var w = game.World;
        double tip = w.Number("guests.tip", p);
        w.Command(p, "rpg.install", "cargo_arms"); // Load 6 of 9.
        Check.Same(4, w.Number("player.carry_slots", p));
        Check.Same(880, w.Gold);
        Check.That(w.Number("guests.tip", p) < tip, "humanity must matter");
        w.Command(p, "rpg.install", "heat_fingers"); // Same slot.
        w.Command(p, "rpg.install", "spring_legs"); // Too heavy.
        Check.Same(880, w.Gold);
        w.Command(p, "rpg.remove", "cargo_arms");
        Check.Same(2, w.Number("player.carry_slots", p));
        Check.Same(940, w.Gold);
        Check.Same(tip, w.Number("guests.tip", p));
    }

    [Test]
    public static void The_market_punishes_selling_always_the_same_dish()
    {
        var game = new Game("neon", settings: [("market.volatility", 0)]);
        var item = game.Tavern.Catalog.Items["ramen"];
        Check.Same(16, game.Tavern.Price(item));
        for (int i = 0; i < 10; i++) game.World.Get<Modules.Tavern.IPricing>()!.Sold(game.World, "ramen");
        Check.That(game.Tavern.Price(item) <= 12, $"{game.Tavern.Price(item)}");
        for (int i = 0; i < 400; i++) foreach (var s in game.World.Systems) s.Tick(game.World, 1);
        Check.Same(16, game.Tavern.Price(item));
    }

    [Test]
    public static void Every_branch_can_be_saved_and_loaded()
    {
        foreach (string profile in Game.Data.Profiles.Keys)
        {
            var game = new Game(profile, bots: 2, settings: [("economy.start_gold", 800)]);
            game.RunToDay(2);
            string save = game.World.Save().ToJsonString();
            var copy = new Game(profile, bots: 0);
            copy.World.Load(JsonNode.Parse(save)!.AsObject());
            string again = copy.World.Save().ToJsonString();
            Check.That(JsonNode.DeepEquals(WithoutSettings(save), WithoutSettings(again)), $"{profile}\n{save}\n{again}");
            var bot = copy.AddBot("Bot1", 1);
            copy.Run(1);
            Check.That(bot.Level == game.Bots.First().Level, "the character is not found again");
        }
        static JsonObject WithoutSettings(string json) { var o = JsonNode.Parse(json)!.AsObject(); o.Remove("settings"); return o; }
    }

    /// <summary>Nothing in the rules may depend on an engine: this is what lets the project survive an engine change.</summary>
    [Test]
    public static void The_rules_never_reference_an_engine()
    {
        string[] allowed = ["System", "SuperGame", "netstandard", "mscorlib"];
        foreach (var assembly in (System.Reflection.Assembly[])[typeof(World).Assembly, typeof(Modules.Tavern.TavernSystem).Assembly])
            foreach (var name in assembly.GetReferencedAssemblies())
                Check.That(allowed.Any(a => name.Name!.StartsWith(a, StringComparison.Ordinal)), $"{assembly.GetName().Name} references {name.Name}");
        Check.That(JsonSerializer.IsReflectionEnabledByDefault);
    }
}

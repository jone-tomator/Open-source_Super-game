using System.Text.Json;
using System.Text.Json.Nodes;
using SuperGame.Core;
using SuperGame.Modules.Base;

namespace SuperGame.Modules.RpgHero;

/// <summary>Heroes, attributes, ranked abilities, mana and cooldowns. Heroes themselves are in data/heroes.json.</summary>
[Slot("rpg", "hero")]
public sealed class HeroRpg : ISystem
{
    public sealed class Sheet
    {
        public string Hero { get; set; } = "";
        public Dictionary<string, int> Ranks { get; set; } = [];
        public double Mana { get; set; }
        internal readonly Cooldowns Cooldowns = new();
    }

    private static readonly string[] Attributes = ["str", "agi", "int"];
    private readonly Sheets<Sheet> _sheets = new();
    private Dictionary<string, JsonElement> _heroes = [];

    public void Start(World w) => _heroes = w.Data.Pack("data", "heroes").Items("heroes").ToDictionary(h => h.Str("id"));
    public void Stop(World w) => w.Params.Modifiers.Remove("hero.");
    public void PlayerJoined(World w, Player p) => Refresh(w, p);
    public void LevelUp(World w, Player p) => Refresh(w, p);
    public JsonObject Save(World w) => _sheets.Save();
    public void Load(World w, JsonObject state) => _sheets.Load(state);

    public void Tick(World w, double dt)
    {
        foreach (var p in w.Players)
        {
            var s = _sheets[p];
            if (s.Hero != "") s.Mana = Math.Min(MaxMana(w, p, s), s.Mana + dt * (w.Number("hero.regen_base", p) + Attribute(p, s, "int") * w.Number("hero.regen_per_int", p)));
        }
    }

    private double Attribute(Player p, Sheet s, string id)
    {
        var hero = _heroes[s.Hero];
        return (hero.Get("base")?.Num(id) ?? 0) + (hero.Get("gain")?.Num(id) ?? 0) * (p.Level - 1);
    }

    private double MaxMana(World w, Player p, Sheet s) => w.Number("hero.mana_base", p) + Attribute(p, s, "int") * w.Number("hero.mana_per_int", p);
    private IEnumerable<JsonElement> Abilities(Sheet s) => s.Hero == "" ? [] : _heroes[s.Hero].Items("abilities");
    private static int Points(World w, Player p, Sheet s) => (int)(p.Level * w.Number("hero.points_per_level")) - s.Ranks.Values.Sum();

    /// <summary>The rank that the level of the player allows: ultimates open later than the others.</summary>
    private static int AllowedRank(World w, Player p, JsonElement ability) => Math.Min((int)ability.Num("max", 4),
        ability.Flag("ultimate") ? p.Level / w.Params.Int("hero.ultimate_step") : 1 + (p.Level - 1) / w.Params.Int("hero.rank_step"));

    /// <summary>Rebuilds the permanent bonuses: attributes, then passive abilities.</summary>
    private void Refresh(World w, Player p)
    {
        var s = _sheets[p];
        if (s.Hero != "" && !_heroes.ContainsKey(s.Hero)) _sheets.Reset(p);
        w.Params.Modifiers.Remove("hero.permanent", p.Id);
        if (_sheets[p].Hero == "") return;
        double k = w.Number("hero.attributes");
        void Bonus(string param, double add, double mult) => w.Params.Modifiers.Put(new Modifier(param, add, mult, "hero.permanent", p.Id));
        Bonus("player.carry_slots", Attribute(p, s, "str") * w.Number("hero.carry_per_str") * k, 1);
        Bonus("player.move_speed", 0, 1 + Attribute(p, s, "agi") * w.Number("hero.speed_per_agi") * k);
        Bonus("guests.tip", 0, 1 + Attribute(p, s, "int") * w.Number("hero.tip_per_int") * k);
        foreach (var a in Abilities(s).Where(a => a.Flag("passive")))
            if (s.Ranks.GetValueOrDefault(a.Str("id")) is > 0 and var rank) w.RunEffects(p, a.Items("effects"), rank, "hero.permanent." + a.Str("id"), w.Number("hero.power", p));
    }

    public bool Command(World w, Player p, string action, string arg)
    {
        var s = _sheets[p];
        switch (action)
        {
            case "rpg.pick" when s.Hero == "" && _heroes.ContainsKey(arg):
                s.Hero = arg;
                s.Mana = MaxMana(w, p, s);
                Refresh(w, p);
                return true;
            case "rpg.change" when w.Params.Flag("hero.allow_change"):
                _sheets.Reset(p);
                w.Params.Modifiers.Remove("hero.", p.Id);
                return true;
            case "rpg.learn" when Points(w, p, s) > 0 && Abilities(s).Where(a => a.Str("id") == arg).Cast<JsonElement?>().FirstOrDefault() is { } a && s.Ranks.GetValueOrDefault(arg) < AllowedRank(w, p, a):
                s.Ranks[arg] = s.Ranks.GetValueOrDefault(arg) + 1;
                Refresh(w, p);
                return true;
            case "rpg.cast": Cast(w, p, s, arg); return true;
            default: return action.StartsWith("rpg.", StringComparison.Ordinal);
        }
    }

    private void Cast(World w, Player p, Sheet s, string key)
    {
        if (!int.TryParse(key, out int slot) || Abilities(s).Skip(slot - 1).Cast<JsonElement?>().FirstOrDefault() is not { } a) return;
        string id = a.Str("id");
        int rank = s.Ranks.GetValueOrDefault(id);
        if (rank == 0 || a.Flag("passive") || s.Cooldowns.Left(id, w.Time) > 0) return;
        double mana = Mana(w, p, a, rank);
        if (s.Mana < mana) { w.Emit("info", w.T("hero.no_mana"), p); return; }
        s.Mana -= mana;
        s.Cooldowns.Start(id, w.Time, Cooldown(w, p, a, rank));
        w.RunEffects(p, a.Items("effects"), rank, "hero.active." + id, w.Number("hero.power", p));
        w.Emit("cast", Text.From(a.Get("name")), at: p.Position);
    }

    private static double Mana(World w, Player p, JsonElement a, int rank) => Math.Round((a.Ranked("mana", rank) ?? 0) * w.Number("hero.mana_cost", p));
    private static double Cooldown(World w, Player p, JsonElement a, int rank) => (a.Ranked("cooldown", rank) ?? 0) * w.Number("hero.cooldown", p);

    public void Hud(World w, Player p, Hud hud)
    {
        var s = _sheets[p];
        double from = w.XpForLevel(p.Level), to = w.XpForLevel(p.Level + 1);
        hud.Bar("xp", w.T("hero.level").With("level", p.Level), p.Xp - from, to - from, "#d8b04a");
        if (s.Hero == "") { hud.Stat("points", w.T("hero.choose"), "Tab"); return; }
        hud.Bar("mana", w.T("hero.mana"), s.Mana, MaxMana(w, p, s), "#4a7fd8");
        if (Points(w, p, s) > 0) hud.Stat("points", w.T("hero.points"), $"{Points(w, p, s)}");
        int key = 0;
        foreach (var a in Abilities(s))
        {
            key++;
            int rank = s.Ranks.GetValueOrDefault(a.Str("id"));
            double left = s.Cooldowns.Left(a.Str("id"), w.Time), mana = Mana(w, p, a, rank);
            hud.Ability(a.Flag("passive") ? "" : $"{key}", Text.From(a.Get("name")), rank, left, Cooldown(w, p, a, Math.Max(1, rank)), a.Flag("passive") ? "" : $"{mana}", rank > 0 && left <= 0 && s.Mana >= mana);
        }
    }

    public PanelView? Panel(World w, Player p, string id)
    {
        if (id != "rpg") return null;
        var s = _sheets[p];
        if (s.Hero == "")
        {
            var choice = new PanelView("rpg", w.T("hero.title"), p.Lang).Section(w.T("hero.choose"), w.T("hero.choose_help"));
            foreach (var h in _heroes.Values) choice.Row(Text.From(h.Get("name")), Text.From(h.Get("help")), w.T("hero." + h.Str("primary")).In(p.Lang), action: "rpg.pick", arg: h.Str("id"), button: w.T("hero.pick"));
            return choice;
        }
        var panel = new PanelView("rpg", Text.From(_heroes[s.Hero].Get("name")), p.Lang);
        int points = Points(w, p, s);
        panel.Section(w.T("hero.abilities").With("points", points));
        foreach (var a in Abilities(s))
        {
            int rank = s.Ranks.GetValueOrDefault(a.Str("id")), shown = Math.Max(1, rank);
            var help = w.T(a.Flag("passive") ? "hero.passive" : "hero.active").With("help", Text.From(a.Get("help"))).With("mana", Mana(w, p, a, shown)).With("cooldown", Math.Round(Cooldown(w, p, a, shown)));
            panel.Row(Text.From(a.Get("name")), help, rank: rank, max: (int)a.Num("max", 4), action: "rpg.learn", arg: a.Str("id"), button: w.T("hero.learn"), enabled: points > 0 && rank < AllowedRank(w, p, a));
        }
        panel.Section(w.T("hero.attributes"));
        foreach (string a in Attributes) panel.Row(w.T("hero." + a), w.T($"hero.{a}_help"), $"{Math.Round(Attribute(p, s, a), 1)}");
        if (w.Params.Flag("hero.allow_change")) panel.Section(w.T("hero.change")).Row(w.T("hero.change"), w.T("hero.change_help"), action: "rpg.change", button: w.T("hero.change"));
        return panel;
    }
}

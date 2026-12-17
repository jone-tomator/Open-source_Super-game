using System.Text.Json;
using System.Text.Json.Nodes;
using SuperGame.Core;
using SuperGame.Modules.Base;

namespace SuperGame.Modules.RpgImplants;

/// <summary>Attributes, perks and body implants. All the content is in data/implants.json.</summary>
[Slot("rpg", "implants")]
public sealed class ImplantRpg : ISystem
{
    public sealed class Sheet
    {
        /// <summary>Points invested above the starting value.</summary>
        public Dictionary<string, int> Attributes { get; set; } = [];
        public Dictionary<string, int> Perks { get; set; } = [];
        public List<string> Implants { get; set; } = [];
        internal readonly Cooldowns Cooldowns = new();
    }

    private readonly Sheets<Sheet> _sheets = new();
    private List<JsonElement> _attributes = [], _perks = [], _implants = [];

    public void Start(World w)
    {
        var data = w.Data.Pack("data", "implants");
        (_attributes, _perks, _implants) = ([.. data.Items("attributes")], [.. data.Items("perks")], [.. data.Items("implants")]);
    }

    public void Stop(World w) => w.Params.Modifiers.Remove("implants.");
    public void PlayerJoined(World w, Player p) => Refresh(w, p);
    public void LevelUp(World w, Player p) => Refresh(w, p);
    public JsonObject Save(World w) => _sheets.Save();
    public void Load(World w, JsonObject state) => _sheets.Load(state);

    private static int Attribute(World w, Sheet s, string id) => w.Params.Int("implants.attribute_start") + s.Attributes.GetValueOrDefault(id);
    private static int AttributePoints(World w, Player p, Sheet s) => w.Params.Int("implants.attribute_points") + (int)((p.Level - 1) * w.Number("implants.attribute_points_per_level")) - s.Attributes.Values.Sum();
    private static int PerkPoints(World w, Player p, Sheet s) => (int)((p.Level - 1) * w.Number("implants.perk_points_per_level")) - s.Perks.Values.Sum();
    private static double Capacity(World w, Player p) => Math.Floor(w.Number("implants.capacity", p) + (p.Level - 1) * w.Number("implants.capacity_per_level", p));
    private IEnumerable<JsonElement> Installed(Sheet s) => s.Implants.SelectMany(id => _implants.Where(i => i.Str("id") == id));
    private double Load(Sheet s) => Installed(s).Sum(i => i.Num("load"));
    private static double Price(World w, JsonElement i) => Math.Round(i.Num("price") * w.Number("implants.price"));
    private double Humanity(World w, Sheet s) => Math.Max(0, w.Number("implants.humanity") - Installed(s).Sum(i => i.Num("humanity")) * w.Number("implants.humanity_cost"));
    private static JsonElement? ById(List<JsonElement> list, string id) => list.Where(e => e.Str("id") == id).Cast<JsonElement?>().FirstOrDefault();

    /// <summary>Rebuilds every permanent bonus of a player from the sheet.</summary>
    private void Refresh(World w, Player p)
    {
        var s = _sheets[p];
        w.Params.Modifiers.Remove("implants.permanent", p.Id);
        double power = w.Number("implants.power", p);
        foreach (var a in _attributes)
            if (s.Attributes.GetValueOrDefault(a.Str("id")) is > 0 and var points) w.RunEffects(p, a.Items("per_point"), 1, "implants.permanent." + a.Str("id"), points);
        foreach (var perk in _perks)
            if (s.Perks.GetValueOrDefault(perk.Str("id")) is > 0 and var rank) w.RunEffects(p, perk.Items("effects"), rank, $"implants.permanent.{perk.Str("id")}.{p.Id}", power);
        foreach (var i in Installed(s)) w.RunEffects(p, i.Items("effects"), 1, "implants.permanent." + i.Str("id"), power);
        double lost = 1 - Humanity(w, s) / w.Number("implants.humanity");
        w.Params.Modifiers.Put(new Modifier("guests.tip", 0, 1 - lost * w.Number("implants.humanity_tip_penalty"), "implants.permanent.humanity", p.Id));
    }

    /// <summary>Perks that help everyone belong to nobody in the modifier stack, so they are removed by name.</summary>
    private void Forget(World w, Player p)
    {
        foreach (var perk in _perks) w.Params.Modifiers.Remove($"implants.permanent.{perk.Str("id")}.{p.Id}");
    }

    public void PlayerLeft(World w, Player p) => Forget(w, p);

    public bool Command(World w, Player p, string action, string arg)
    {
        var s = _sheets[p];
        switch (action)
        {
            case "rpg.attribute" when ById(_attributes, arg) is not null && AttributePoints(w, p, s) > 0 && Attribute(w, s, arg) < w.Params.Int("implants.attribute_max"):
                s.Attributes[arg] = s.Attributes.GetValueOrDefault(arg) + 1;
                break;
            case "rpg.perk" when ById(_perks, arg) is { } perk && CanLearn(w, p, s, perk):
                s.Perks[arg] = s.Perks.GetValueOrDefault(arg) + 1;
                break;
            case "rpg.install" when ById(_implants, arg) is { } implant && CanInstall(w, p, s, implant):
                w.Gold -= Price(w, implant);
                s.Implants.Add(arg);
                break;
            case "rpg.remove" when s.Implants.Remove(arg):
                w.Gold += Math.Floor(Price(w, ById(_implants, arg)!.Value) * w.Number("implants.refund"));
                w.Params.Modifiers.Remove("implants.active." + arg, p.Id);
                break;
            case "rpg.reset" when w.Params.Flag("implants.allow_reset"):
                Forget(w, p);
                s.Attributes.Clear();
                s.Perks.Clear();
                break;
            case "rpg.cast":
                Activate(w, p, s, arg);
                return true;
            default: return action.StartsWith("rpg.", StringComparison.Ordinal);
        }
        Refresh(w, p);
        return true;
    }

    private static bool CanLearn(World w, Player p, Sheet s, JsonElement perk) =>
        PerkPoints(w, p, s) > 0 && s.Perks.GetValueOrDefault(perk.Str("id")) < perk.Num("max", 1) && Attribute(w, s, perk.Str("attribute")) >= perk.Num("requires");

    private bool CanInstall(World w, Player p, Sheet s, JsonElement i) =>
        w.Gold >= Price(w, i) && Load(s) + i.Num("load") <= Capacity(w, p) && Installed(s).All(other => other.Str("slot") != i.Str("slot"));

    private List<JsonElement> Actives(Sheet s) => [.. Installed(s).Where(i => i.Get("active") is not null)];
    private static double Cooldown(World w, Player p, JsonElement i) => i.Get("active")!.Value.Num("cooldown") * w.Number("implants.cooldown", p);

    private void Activate(World w, Player p, Sheet s, string key)
    {
        var actives = Actives(s);
        if (!int.TryParse(key, out int slot) || slot < 1 || slot > actives.Count) return;
        var implant = actives[slot - 1];
        string id = implant.Str("id");
        if (s.Cooldowns.Left(id, w.Time) > 0) return;
        s.Cooldowns.Start(id, w.Time, Cooldown(w, p, implant));
        w.RunEffects(p, implant.Get("active")!.Value.Items("effects"), 1, "implants.active." + id, w.Number("implants.power", p));
        w.Emit("cast", Text.From(implant.Get("name")), at: p.Position);
    }

    public void Hud(World w, Player p, Hud hud)
    {
        var s = _sheets[p];
        double from = w.XpForLevel(p.Level), to = w.XpForLevel(p.Level + 1);
        hud.Bar("xp", w.T("implants.level").With("level", p.Level), p.Xp - from, to - from, "#f2e33a");
        hud.Bar("humanity", w.T("implants.humanity"), Humanity(w, s), w.Number("implants.humanity"), "#ff3d8b");
        int points = AttributePoints(w, p, s) + PerkPoints(w, p, s);
        if (points > 0) hud.Stat("points", w.T("implants.points"), $"{points}");
        int key = 0;
        foreach (var i in Actives(s))
        {
            double left = s.Cooldowns.Left(i.Str("id"), w.Time);
            hud.Ability($"{++key}", Text.From(i.Get("name")), 1, left, Cooldown(w, p, i), "", left <= 0);
        }
    }

    public PanelView? Panel(World w, Player p, string id)
    {
        if (id != "rpg") return null;
        var s = _sheets[p];
        var panel = new PanelView("rpg", w.T("implants.title"), p.Lang);

        int points = AttributePoints(w, p, s), max = w.Params.Int("implants.attribute_max");
        panel.Section(w.T("implants.attributes").With("points", points));
        foreach (var a in _attributes)
        {
            int value = Attribute(w, s, a.Str("id"));
            panel.Row(Text.From(a.Get("name")), Text.From(a.Get("help")), $"{value}", action: "rpg.attribute", arg: a.Str("id"), button: w.T("implants.add"), enabled: points > 0 && value < max);
        }

        panel.Section(w.T("implants.shop").With("load", Load(s)).With("capacity", Capacity(w, p)).With("humanity", Math.Round(Humanity(w, s))));
        foreach (var i in _implants)
        {
            bool installed = s.Implants.Contains(i.Str("id"));
            var help = w.T("implants.implant_help").With("help", Text.From(i.Get("help"))).With("load", i.Num("load")).With("humanity", i.Num("humanity") * w.Number("implants.humanity_cost"));
            panel.Row(Text.From(i.Get("name")), help, installed ? w.T("implants.installed").In(p.Lang) : "", cost: installed ? "" : $"{Price(w, i)}",
                action: installed ? "rpg.remove" : "rpg.install", arg: i.Str("id"), button: w.T(installed ? "implants.remove" : "implants.install"), enabled: installed || CanInstall(w, p, s, i));
        }

        panel.Section(w.T("implants.perks").With("points", PerkPoints(w, p, s)));
        foreach (var perk in _perks)
        {
            var attribute = Text.From(ById(_attributes, perk.Str("attribute"))?.Get("name"));
            var help = w.T("implants.perk_help").With("help", Text.From(perk.Get("help"))).With("attribute", attribute).With("requires", perk.Num("requires"));
            panel.Row(Text.From(perk.Get("name")), help, rank: s.Perks.GetValueOrDefault(perk.Str("id")), max: (int)perk.Num("max", 1), action: "rpg.perk", arg: perk.Str("id"), button: w.T("implants.learn"), enabled: CanLearn(w, p, s, perk));
        }
        if (w.Params.Flag("implants.allow_reset")) panel.Section(w.T("implants.reset")).Row(w.T("implants.reset"), action: "rpg.reset", button: w.T("implants.reset"));
        return panel;
    }
}

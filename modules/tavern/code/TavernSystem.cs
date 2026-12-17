using System.Text.Json;
using System.Text.Json.Nodes;
using SuperGame.Core;

namespace SuperGame.Modules.Tavern;

/// <summary>Numbers of one day, shown in the ledger.</summary>
public sealed class DayReport
{
    public int Served, Lost, TurnedAway;
    public double Earned, Spent;
}

/// <summary>The tavern itself: who comes, what is served, what it costs.</summary>
[Slot("activity", "tavern")]
public sealed class TavernSystem : ISystem
{
    private static readonly string[] Ops = ["calm", "serve", "clean", "attract", "gold", "reputation"];
    private readonly Dictionary<string, int> _upgrades = [];
    private double _nextArrival;
    private bool _openedToday;
    private int _day = 1;
    private readonly List<Table> _tables = [];

    public World World { get; private set; } = null!;
    public Catalog Catalog { get; private set; } = null!;
    public List<Seat> Seats { get; } = [];
    public List<Station> Stations { get; } = [];
    public List<Guest> Guests { get; } = [];
    public List<Waiter> Staff { get; } = [];
    public double Reputation { get; private set; }
    public int Tables => _tables.Count;
    public DayReport Today { get; private set; } = new();
    public DayReport? Yesterday { get; private set; }
    public bool IsOpen => World.Hour >= World.Number("tavern.open_hour") && World.Hour < World.Number("tavern.close_hour");

    public void Start(World w)
    {
        World = w;
        Catalog = new Catalog(w.Data.Pack("catalogs", w.Params.Choice("tavern.catalog")));
        foreach (var spot in w.Zone.Spots.Where(s => s.Type == "station"))
            if (Catalog.Items.Values.FirstOrDefault(i => i.Station == spot.Id) is { } item)
                Stations.Add(w.Add(new Station(this, item) { Position = spot.Center }));
        if (w.Zone.Find("ledger") is { } ledger) w.Add(new Ledger { Position = ledger.Center });
        foreach (var table in w.Zone.Tables) Seats.AddRange(table.Seats.Select(s => new Seat(table.Index, s)));

        w.Gold = w.Number("economy.start_gold");
        Reputation = w.Number("reputation.start");
        SetTables(w.Params.Int("tavern.start_tables"));
        for (int i = 0; i < w.Params.Int("staff.start"); i++) Hire();

        // Verbs that abilities, perks and implants can use from JSON while the tavern is the active activity.
        w.EffectOps["calm"] = (_, p, fx, rank, power, _) => { foreach (var g in Near(p, fx, rank)) g.Calm((fx.Ranked("amount", rank) ?? 0) * power); };
        w.EffectOps["serve"] = (_, p, fx, rank, _, _) => { foreach (var g in Near(p, fx, rank).Take((int)(fx.Ranked("count", rank) ?? 1))) Serve(g, p); };
        w.EffectOps["clean"] = (_, p, fx, rank, _, _) =>
        {
            double radius = fx.Ranked("radius", rank) ?? 1000;
            foreach (var m in Seats.Select(s => s.Mess).OfType<Mess>().Where(m => m.Position.DistanceTo(p.Position) <= radius).ToList()) m.Use(w, p);
        };
        w.EffectOps["attract"] = (_, _, fx, rank, _, _) => { for (int i = 0; IsOpen && i < (int)(fx.Ranked("count", rank) ?? 1); i++) Arrive(); };
        w.EffectOps["gold"] = (_, _, fx, rank, power, _) => w.Gold += Math.Round((fx.Ranked("amount", rank) ?? 0) * power);
        w.EffectOps["reputation"] = (_, _, fx, rank, power, _) => AddReputation((fx.Ranked("amount", rank) ?? 0) * power);
    }

    public void Stop(World w)
    {
        foreach (var e in w.Entities.Where(e => e is Guest or Waiter or Station or Mess or Ledger or Table).ToList()) w.Remove(e);
        foreach (string op in Ops) w.EffectOps.Remove(op);
        w.Params.Modifiers.Remove("upgrade:");
        foreach (var p in w.Players) p.Carried.Clear();
    }

    public void Tick(World w, double dt)
    {
        foreach (var s in Stations) s.Tick(dt);
        foreach (var s in Staff) s.Tick(dt);
        foreach (var g in Guests) g.Tick(dt);
        foreach (var g in Guests.Where(g => g.Gone).ToList()) { Guests.Remove(g); w.Remove(g); }

        if (_day != w.Day)
        {
            // Only possible in branches where the tavern never closes: midnight passed with guests inside.
            if (_openedToday) Settle();
            _day = w.Day;
        }
        if (IsOpen)
        {
            if (!_openedToday) { _openedToday = true; _nextArrival = 1; w.Emit("open", w.T("event.open")); }
            if ((_nextArrival -= dt) > 0) return;
            double jitter = w.Number("guests.arrival_jitter");
            _nextArrival = w.Number("guests.arrival_interval") / (1 + Reputation * w.Number("guests.arrival_reputation")) * w.Rng.Range(1 - jitter, 1 + jitter);
            Arrive();
        }
        else if (_openedToday)
        {
            if (w.Hour >= w.Number("tavern.close_hour") + w.Number("tavern.last_call"))
                foreach (var g in Guests) g.GoHome();
            if (Guests.Count > 0) return;
            Settle();
            w.NextDay();
            _day = w.Day;
        }
    }

    // ---- Service ----------------------------------------------------------------------------------------------

    public bool HasFreeHand(Player p) => p.Carried.Count < World.Params.Int("player.carry_slots", p.Id);
    public double Price(Item item) => Math.Max(1, Math.Round((World.Get<IPricing>()?.Price(World, item.Id, item.Price) ?? item.Price) * World.Number("economy.price")));
    public void AddReputation(double amount) => Reputation = Math.Clamp(Reputation + amount, 0, 100);

    public void Serve(Guest g, Player? by)
    {
        if (g.State != GuestState.Waiting) return;
        double price = Price(g.Order!);
        double tip = price * World.Number("guests.tip", by) * g.Folk.Tip * g.PatienceRatio;
        double total = Math.Round(price + tip);
        World.Gold += total;
        Today.Earned += total;
        Today.Served++;
        AddReputation(World.Number("reputation.served", by) * g.PatienceRatio);
        World.Get<IPricing>()?.Sold(World, g.Order!.Id);
        World.Emit("coin", $"+{total}", at: g.Position);
        if (by != null) World.GrantXp(by, "xp.serve", 0.5 + g.PatienceRatio / 2);
        g.Enjoy();
    }

    public void LeaveMess(Seat seat) => seat.Mess = World.Add(new Mess(this, seat) { Position = seat.Spot.Plate });

    private List<Guest> Near(Player p, JsonElement fx, int rank)
    {
        double radius = fx.Ranked("radius", rank) ?? 1000;
        return [.. Guests.Where(g => g.State == GuestState.Waiting && g.Position.DistanceTo(p.Position) <= radius).OrderBy(g => g.PatienceRatio)];
    }

    /// <summary>A group of friends arrives and takes a table, or turns back when there is no room.</summary>
    private void Arrive()
    {
        var w = World;
        var folks = Catalog.Folks.Where(f => f.MinReputation <= Reputation).ToList();
        var doors = w.Zone.Spawns("guest");
        int size = w.Rng.Int(1, w.Params.Int("guests.group_max") + 1);
        if (folks.Count == 0 || doors.Count == 0 || Guests.Count + size > w.Params.Int("guests.max")) return;

        var tables = Seats.Where(s => s.Table < Tables && s.Free).GroupBy(s => s.Table).Where(t => t.Count() >= size).ToList();
        if (tables.Count == 0)
        {
            Today.TurnedAway += size;
            AddReputation(-w.Number("reputation.turned_away") * size);
            w.Emit("miss", w.T("event.turned_away"), at: w.Zone.Spawns("door").FirstOrDefault());
            return;
        }
        var door = w.Rng.Pick(doors);
        var folk = w.Rng.PickWeighted(folks, f => f.Weight);
        int i = 0;
        foreach (var seat in w.Rng.Pick(tables).Take(size))
        {
            if (w.Rng.Chance(0.3)) folk = w.Rng.PickWeighted(folks, f => f.Weight);
            var offset = new Vec2((door.X < w.Zone.Width / 2.0 ? 0.9 : -0.9) * i++, 0);
            Guests.Add(w.Add(new Guest(this, folk, seat, door + offset)));
        }
    }

    /// <summary>Pays the rent and the wages, then shows the report of the day.</summary>
    private void Settle()
    {
        var w = World;
        double rent = Math.Round(w.Number("economy.rent") * Math.Pow(w.Number("economy.rent_growth"), w.Day - 1));
        double wages = Math.Round(Staff.Count * w.Number("staff.wage"));
        w.Gold -= rent + wages;
        Today.Spent += rent + wages;
        (Yesterday, Today, _openedToday) = (Today, new DayReport(), false);
        foreach (var p in w.Players.ToList()) { w.GrantXp(p, "xp.day"); w.Emit("panel", Text.Empty, p, arg: "report"); }
        if (w.Gold < -w.Number("economy.debt_limit")) GoBankrupt();
    }

    private void GoBankrupt()
    {
        foreach (var s in Staff.ToList()) Fire(s);
        World.Gold = Math.Round(World.Number("economy.start_gold") / 2);
        Reputation /= 2;
        World.Emit("bankrupt", World.T("event.bankrupt"));
    }

    // ---- Management -------------------------------------------------------------------------------------------

    private static double Growing(double cost, double growth, int already) => Math.Round(cost * Math.Pow(growth, Math.Max(0, already)));
    private double TableCost => Growing(World.Number("tavern.table_cost"), World.Number("tavern.table_cost_growth"), Tables - World.Params.Int("tavern.start_tables"));
    private double HireCost => Growing(World.Number("staff.hire_cost"), World.Number("staff.hire_cost_growth"), Staff.Count);
    private double UpgradeCost(Upgrade u) => Growing(u.Cost * World.Number("tavern.upgrade_cost"), u.CostGrowth, _upgrades.GetValueOrDefault(u.Id));

    private bool Pay(double cost)
    {
        if (World.Gold < cost) return false;
        World.Gold -= cost;
        Today.Spent += cost;
        return true;
    }

    private void Hire(string? name = null)
    {
        name ??= Catalog.StaffNames.Except(Staff.Select(s => s.Name)).FirstOrDefault() ?? $"#{Staff.Count + 1}";
        var place = World.Zone.Find("ledger")?.Center ?? World.Zone.Spawns("player")[0];
        Staff.Add(World.Add(new Waiter(this, name, Catalog.RollLook(Catalog.StaffLook, World.Rng)) { Position = World.Zone.Approach(place) }));
    }

    private void Fire(Waiter s) { Staff.Remove(s); World.Remove(s); }

    private void SetTables(int count)
    {
        foreach (var t in _tables.Skip(count).ToList()) { _tables.Remove(t); World.Remove(t); }
        foreach (var spot in World.Zone.Tables.Take(count).Skip(Tables).ToList()) _tables.Add(World.Add(new Table { Position = spot.Center }));
    }

    private void SetUpgrade(Player p, Upgrade u, int rank)
    {
        _upgrades[u.Id] = rank;
        World.RunEffects(p, u.Effects, rank, "upgrade:" + u.Id);
    }

    public void Welcome(World w, JsonObject message, string lang) =>
        message["items"] = new JsonObject(Catalog.Items.Values.Select(i => KeyValuePair.Create(i.Id, (JsonNode?)new JsonObject { ["name"] = i.Name.In(lang), ["shape"] = i.Shape, ["color"] = i.Color })));

    public bool Command(World w, Player p, string action, string arg)
    {
        switch (action)
        {
            case "tavern.open" when !IsOpen && !_openedToday: w.SkipTo(w.Number("tavern.open_hour")); return true;
            case "tavern.table" when Tables < w.Zone.Tables.Count && Pay(TableCost): SetTables(Tables + 1); return true;
            case "tavern.hire" when Staff.Count < w.Params.Int("staff.max") && Pay(HireCost): Hire(); return true;
            case "tavern.fire" when Staff.Count > 0: Fire(Staff[^1]); return true;
            case "tavern.upgrade" when Catalog.Upgrades.FirstOrDefault(u => u.Id == arg) is { } u && _upgrades.GetValueOrDefault(u.Id) < u.Max && Pay(UpgradeCost(u)):
                SetUpgrade(p, u, _upgrades.GetValueOrDefault(u.Id) + 1);
                return true;
            case "tavern.drop" when p.Carried.Count > 0: p.Carried.RemoveAt(p.Carried.Count - 1); return true;
            default: return action.StartsWith("tavern.", StringComparison.Ordinal);
        }
    }

    // ---- Views ------------------------------------------------------------------------------------------------

    public void Hud(World w, Player p, Hud hud)
    {
        hud.Stat("gold", w.T("hud.gold"), $"{Math.Round(w.Gold)}");
        hud.Stat("reputation", w.T("hud.reputation"), $"{Math.Round(Reputation)}");
        hud.Stat("tables", w.T("hud.tables"), $"{Tables}");
        hud.Stat("state", w.T(IsOpen ? "hud.open" : "hud.closed"), "");
        foreach (var g in Guests.Where(g => g.State == GuestState.Waiting).OrderBy(g => g.PatienceRatio).Take(6))
            hud.Task(w.T("hud.order").With("item", g.Order!.Name).With("name", g.Name), Math.Round(g.PatienceRatio, 1));
    }

    public PanelView? Panel(World w, Player p, string id)
    {
        if (id == "report" && Yesterday is { } y) return Numbers(new PanelView("report", w.T("report.title").With("day", w.Day - 1), p.Lang), w.T("report.day"), y);
        if (id != "tavern") return null;

        var panel = new PanelView("tavern", w.T("ledger.name"), p.Lang);
        panel.Section(w.T("ledger.service"));
        panel.Row(w.T(IsOpen ? "hud.open" : "hud.closed"), w.T("ledger.hours").With("open", w.Number("tavern.open_hour") % 24).With("close", w.Number("tavern.close_hour") % 24),
            action: "tavern.open", button: w.T("ledger.open_now"), enabled: !IsOpen && !_openedToday);

        panel.Section(w.T("ledger.grow"));
        bool roomLeft = Tables < w.Zone.Tables.Count;
        panel.Row(w.T("ledger.table"), w.T("ledger.table_help"), rank: Tables, max: w.Zone.Tables.Count, cost: roomLeft ? $"{TableCost}" : "", action: "tavern.table", button: w.T("ui.buy"), enabled: roomLeft && w.Gold >= TableCost);
        bool canHire = Staff.Count < w.Params.Int("staff.max");
        panel.Row(w.T("ledger.hire"), w.T("ledger.hire_help").With("wage", w.Number("staff.wage")), rank: Staff.Count, max: w.Params.Int("staff.max"), cost: canHire ? $"{HireCost}" : "", action: "tavern.hire", button: w.T("ledger.hire_button"), enabled: canHire && w.Gold >= HireCost);
        if (Staff.Count > 0) panel.Row(w.T("ledger.fire").With("name", Staff[^1].Name), action: "tavern.fire", button: w.T("ledger.fire_button"));

        panel.Section(w.T("ledger.upgrades"));
        foreach (var u in Catalog.Upgrades)
        {
            int rank = _upgrades.GetValueOrDefault(u.Id);
            panel.Row(u.Name, u.Help, rank: rank, max: u.Max, cost: rank < u.Max ? $"{UpgradeCost(u)}" : "", action: "tavern.upgrade", arg: u.Id, button: w.T("ui.buy"), enabled: rank < u.Max && w.Gold >= UpgradeCost(u));
        }

        panel.Section(w.T("ledger.menu"));
        foreach (var s in Stations) panel.Row(s.Item.Name, value: $"{Price(s.Item)}");
        return Numbers(panel, w.T("ledger.today"), Today);
    }

    private PanelView Numbers(PanelView panel, Text title, DayReport r) => panel.Section(title)
        .Row(World.T("report.served"), value: $"{r.Served}").Row(World.T("report.lost"), value: $"{r.Lost}").Row(World.T("report.turned_away"), value: $"{r.TurnedAway}")
        .Row(World.T("report.earned"), value: $"{r.Earned}").Row(World.T("report.spent"), value: $"{Math.Round(r.Spent)}");

    public IEnumerable<string> Check(World w)
    {
        string catalog = $"catalogs/{w.Params.Choice("tavern.catalog")}.json", zone = $"zones/{w.Zone.Id}.json";
        foreach (var i in Catalog.Items.Values)
        {
            if (Stations.All(s => s.Item != i)) yield return $"{catalog}: \"{i.Id}\" needs the station \"{i.Station}\", which is not in {zone} or is already used.";
            if (i.Price <= i.Cost) yield return $"{catalog}: \"{i.Id}\" costs more than it sells.";
        }
        foreach (var f in Catalog.Folks)
            foreach (string wrong in f.Favorites.Where(x => !Catalog.Items.ContainsKey(x))) yield return $"{catalog}: \"{f.Id}\" likes \"{wrong}\", which is not on the menu.";
        if (Catalog.Folks.All(f => f.MinReputation > 0)) yield return $"{catalog}: nobody comes when the reputation is 0.";
        if (Seats.Count == 0 || w.Zone.Spawns("guest").Count == 0) yield return $"{zone}: a tavern needs seats and a \"guest\" spawn.";
    }

    // ---- Saves ------------------------------------------------------------------------------------------------

    public JsonObject? Save(World w) => new()
    {
        ["reputation"] = Json.Round(Reputation), ["tables"] = Tables, ["staff"] = new JsonArray([.. Staff.Select(s => (JsonNode)s.Name)]),
        ["upgrades"] = new JsonObject(_upgrades.Select(u => KeyValuePair.Create(u.Key, (JsonNode?)u.Value))),
    };

    public void Load(World w, JsonObject state)
    {
        Reputation = state.Num("reputation");
        SetTables((int)state.Num("tables"));
        foreach (var s in Staff.ToList()) Fire(s);
        foreach (var name in state["staff"] as JsonArray ?? []) Hire(name!.GetValue<string>());
        // Upgrades act on everyone, so the player who "carries" them is only a placeholder.
        var nobody = new Player { Name = "", SaveKey = "" };
        if (state["upgrades"] is JsonObject upgrades)
            foreach (var u in Catalog.Upgrades)
                if ((int)upgrades.Num(u.Id) is > 0 and var rank) SetUpgrade(nobody, u, Math.Min(rank, u.Max));
    }
}

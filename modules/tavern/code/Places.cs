using System.Text.Json.Nodes;
using SuperGame.Core;

namespace SuperGame.Modules.Tavern;

/// <summary>A place at a table. Not an entity: clients already know the furniture from the map.</summary>
public sealed class Seat(int table, SeatSpot spot)
{
    public int Table { get; } = table;
    public SeatSpot Spot { get; } = spot;
    public Guest? Guest;
    public Mess? Mess;
    public bool Free => Guest is null && Mess is null;
}

/// <summary>A table that the tavern owns. The map says where its chairs are; this entity says that they are really there.</summary>
public sealed class Table : Entity
{
    public override string Kind => "table";
}

/// <summary>Where one item of the menu is made: a barrel, a cooking pot, a synthesiser...</summary>
public sealed class Station(TavernSystem tavern, Item item) : Entity
{
    private double _left, _duration;
    private Player? _by;

    public override string Kind => "station";
    public Item Item { get; } = item;
    public int Ready { get; private set; }
    public bool Busy => _duration > 0;

    private double Cost => Math.Round(Item.Cost * tavern.World.Number("economy.ingredient_cost"));
    private bool CanAfford => tavern.World.Gold + tavern.World.Number("economy.debt_limit") >= Cost;

    public override void Describe(World w, JsonObject o, string lang)
    {
        o["label"] = Item.Name.In(lang);
        o["item"] = Item.Id;
        o["station"] = Item.Station;
        o["price"] = tavern.Price(Item);
        if (Ready > 0) o["ready"] = Ready;
        if (Busy) o["progress"] = Json.Round(1 - _left / _duration, 1);
    }

    public override Text? Prompt(World w, Player p)
    {
        if (Ready > 0) return w.T(tavern.HasFreeHand(p) ? "station.take" : "station.hands_full").With("item", Item.Name);
        if (Busy) return w.T("station.busy").With("item", Item.Name);
        return w.T(CanAfford ? "station.prepare" : "station.no_gold").With("item", Item.Name).With("cost", Cost);
    }

    public override void Use(World w, Player p)
    {
        if (Ready == 0) Start(p);
        else if (Take(p)) w.GrantXp(p, "xp.prepare");
    }

    public bool Start(Player? by)
    {
        var w = tavern.World;
        if (Busy || Ready > 0 || !CanAfford) return false;
        w.Gold -= Cost;
        tavern.Today.Spent += Cost;
        _by = by;
        _left = _duration = Math.Max(0.05, Item.PrepTime * w.Number("stations.prep_time", by));
        return true;
    }

    public bool Take(Player? p)
    {
        if (Ready == 0 || (p != null && !tavern.HasFreeHand(p))) return false;
        Ready--;
        p?.Carried.Add(Item.Id);
        return true;
    }

    public void Tick(double dt)
    {
        if (!Busy || (_left -= dt) > 0) return;
        var w = tavern.World;
        _duration = 0;
        Ready = Math.Max(1, w.Params.Int("stations.portions", _by?.Id ?? 0));
        if (_by is { } p && w.Params.Flag("stations.auto_take") && p.Position.DistanceTo(Position) < w.Number("player.reach", p) + 0.6 && Take(p)) w.GrantXp(p, "xp.prepare");
        _by = null;
    }
}

/// <summary>Dirty dishes. The seat cannot be used again before someone cleans.</summary>
public sealed class Mess(TavernSystem tavern, Seat seat) : Entity
{
    public override string Kind => "mess";
    public override Text? Prompt(World w, Player p) => w.T("mess.clean");

    public override void Use(World w, Player p)
    {
        Clean();
        w.GrantXp(p, "xp.clean");
    }

    public void Clean()
    {
        if (seat.Mess != this) return;
        seat.Mess = null;
        tavern.World.Remove(this);
        tavern.AddReputation(tavern.World.Number("reputation.cleaned"));
    }
}

/// <summary>The account book on the counter: opens the management window.</summary>
public sealed class Ledger : Entity
{
    public override string Kind => "ledger";
    public override void Describe(World w, JsonObject o, string lang) => o["label"] = w.T("ledger.name").In(lang);
    public override Text? Prompt(World w, Player p) => w.T("ledger.open");
    public override void Use(World w, Player p) => w.Emit("panel", Text.Empty, p, arg: "tavern");
}

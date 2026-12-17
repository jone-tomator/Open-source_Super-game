using System.Text.Json.Nodes;
using SuperGame.Core;

namespace SuperGame.Modules.Tavern;

public enum GuestState { Arriving, Deciding, Waiting, Consuming, Leaving }

/// <summary>Walks in, sits, orders, waits (not forever), eats, maybe orders again, and goes home.</summary>
public sealed class Guest : Entity
{
    private readonly TavernSystem _tavern;
    private readonly Walker _walker = new();
    private readonly JsonObject _look;
    private readonly Vec2 _exit;
    private double _timer, _speechLeft;
    private Text? _speech;
    private int _orders;

    public override string Kind => "guest";
    public string Name { get; }
    public Folk Folk { get; }
    public Seat Seat { get; }
    public GuestState State { get; private set; } = GuestState.Arriving;
    public Item? Order { get; private set; }
    public double Patience { get; private set; } = 1;
    public double PatienceMax { get; private set; } = 1;
    public double PatienceRatio => Math.Clamp(Patience / PatienceMax, 0, 1);
    public bool Gone { get; private set; }

    public Guest(TavernSystem tavern, Folk folk, Seat seat, Vec2 from)
    {
        (_tavern, Folk, Seat, Position, _exit) = (tavern, folk, seat, from, from);
        var rng = tavern.World.Rng;
        Name = folk.Names.Length > 0 ? rng.Pick(folk.Names) : folk.Id;
        _look = Catalog.RollLook(folk.Look, rng);
        seat.Guest = this;
        _walker.GoTo(tavern.World.Zone, this, seat.Spot.Position);
    }

    public override void Describe(World w, JsonObject o, string lang)
    {
        o["label"] = Name;
        o["sub"] = Folk.Name.In(lang);
        o["look"] = _look.DeepClone();
        if (State is GuestState.Deciding or GuestState.Waiting or GuestState.Consuming) o["sit"] = true;
        if (State == GuestState.Waiting) { o["order"] = Order!.Id; o["left"] = Json.Round(PatienceRatio); }
        if (State == GuestState.Consuming) o["item"] = Order!.Id;
        if (_speechLeft > 0) o["says"] = _speech!.In(lang);
    }

    public override Text? Prompt(World w, Player p) => State != GuestState.Waiting ? null
        : w.T(p.Carried.Contains(Order!.Id) ? "guest.serve" : "guest.wants").With("item", Order.Name).With("name", Name);

    public override void Use(World w, Player p)
    {
        if (State == GuestState.Waiting && p.Carried.Remove(Order!.Id)) _tavern.Serve(this, p);
    }

    public void Say(Text text, double seconds = 4) => (_speech, _speechLeft) = (text, seconds);
    public void Calm(double share) => Patience = Math.Min(PatienceMax, Patience + PatienceMax * share);

    /// <summary>Closing time: leaves without a fuss, even when an order never came.</summary>
    public void GoHome() { if (State is GuestState.Arriving or GuestState.Deciding or GuestState.Waiting) Leave(null); }

    /// <summary>Called once the bill is settled.</summary>
    public void Enjoy()
    {
        State = GuestState.Consuming;
        _timer = _tavern.World.Number("guests.consume_time") * _tavern.World.Rng.Range(0.7, 1.3);
    }

    public void Tick(double dt)
    {
        var w = _tavern.World;
        _speechLeft -= dt;
        _timer -= dt;
        switch (State)
        {
            case GuestState.Arriving:
                _walker.Step(this, w.Number("guests.walk_speed") * Folk.Speed, dt);
                if (!_walker.Arrived) break;
                Yaw = Seat.Spot.Yaw;
                Decide();
                break;
            case GuestState.Deciding when _timer <= 0:
                Order = ChooseOrder();
                PatienceMax = Patience = Math.Max(1, w.Number("guests.patience") * Folk.Patience);
                State = GuestState.Waiting;
                break;
            case GuestState.Waiting:
                Patience -= dt * w.Number("guests.impatience");
                if (Patience > 0) break;
                _tavern.AddReputation(-w.Number("reputation.angry"));
                _tavern.Today.Lost++;
                w.Emit("miss", w.T("guest.angry"), at: Position);
                Leave(w.T("guest.angry_line"));
                break;
            case GuestState.Consuming:
                if (Folk.Lines.Length > 0 && _speechLeft < -4 && w.Rng.Chance(w.Number("guests.talkative") * dt)) Say(w.Rng.Pick(Folk.Lines));
                if (_timer > 0) break;
                if (_tavern.IsOpen && _orders < w.Params.Int("guests.max_orders") && w.Rng.Chance(w.Number("guests.reorder"))) { Decide(); break; }
                if (w.Rng.Chance(w.Number("guests.mess"))) _tavern.LeaveMess(Seat);
                Leave(null);
                break;
            case GuestState.Leaving:
                _walker.Step(this, w.Number("guests.walk_speed") * Folk.Speed, dt);
                Gone = _walker.Arrived;
                break;
        }
    }

    private void Decide()
    {
        State = GuestState.Deciding;
        _orders++;
        _timer = _tavern.World.Number("guests.decide_time") * _tavern.World.Rng.Range(0.5, 1.5);
    }

    private Item ChooseOrder()
    {
        var w = _tavern.World;
        var menu = _tavern.Stations.Select(s => s.Item).ToList();
        var liked = menu.Where(i => Folk.Favorites.Contains(i.Id)).ToList();
        return w.Rng.Pick(liked.Count > 0 && w.Rng.Chance(w.Number("guests.favorite")) ? liked : menu);
    }

    private void Leave(Text? line)
    {
        if (line != null) Say(line);
        State = GuestState.Leaving;
        Order = null;
        Seat.Guest = null;
        _walker.GoTo(_tavern.World.Zone, this, _exit);
    }
}

using System.Text.Json.Nodes;
using SuperGame.Core;

namespace SuperGame.Modules.Tavern;

/// <summary>An employee: serves the most impatient guest, otherwise cleans, otherwise waits near the counter.</summary>
public sealed class Waiter(TavernSystem tavern, string name, JsonObject look) : Entity
{
    private enum Job { Idle, Fetch, Deliver, Clean }

    private readonly Walker _walker = new();
    private Job _job = Job.Idle;
    private Guest? _guest;
    private Mess? _mess;
    private Station? _station;
    private Item? _inHand;
    private double _think;

    public override string Kind => "staff";
    public string Name { get; } = name;

    public override void Describe(World w, JsonObject o, string lang)
    {
        o["label"] = Name;
        o["sub"] = w.T("staff.role").In(lang);
        o["look"] = look.DeepClone();
        if (_inHand != null) o["carry"] = new JsonArray(_inHand.Id);
    }

    public void Tick(double dt)
    {
        var w = tavern.World;
        _walker.Step(this, w.Number("staff.speed"), dt);
        if (!_walker.Arrived || (_think -= dt) > 0) return;
        switch (_job)
        {
            case Job.Idle:
                FindWork(w);
                break;
            case Job.Fetch:
                Yaw = Position.YawTo(_station!.Position);
                if (!Wanted(_guest)) Done(w);
                else if (_station.Take(null)) { _inHand = _station.Item; Go(Job.Deliver, _guest!.Position); }
                else { _station.Start(null); _think = 0.2; }
                break;
            case Job.Deliver when !Wanted(_guest) && tavern.Guests.FirstOrDefault(Wanted) is { } other:
                // The guest left or was served by someone else: the dish goes to another table that wants it.
                _guest = other;
                Go(Job.Deliver, other.Position);
                break;
            case Job.Deliver:
                if (Wanted(_guest)) { Yaw = Position.YawTo(_guest!.Position); tavern.Serve(_guest, null); }
                Done(w);
                break;
            case Job.Clean:
                _mess?.Clean();
                Done(w);
                break;
        }
    }

    private bool Wanted(Guest? g) => g is { State: GuestState.Waiting } && (_inHand is null || g.Order == _inHand);

    private void FindWork(World w)
    {
        _think = w.Number("staff.think_time");
        var others = tavern.Staff.Where(s => s != this).ToList();
        if (w.Params.Flag("staff.serves") && tavern.Guests.Where(g => g.State == GuestState.Waiting && others.All(s => s._guest != g)).MinBy(g => g.Patience) is { } guest)
        {
            _guest = guest;
            _station = tavern.Stations.First(s => s.Item == guest.Order);
            Go(Job.Fetch, _station.Position);
        }
        else if (w.Params.Flag("staff.cleans") && tavern.Seats.Select(s => s.Mess).FirstOrDefault(m => m != null && others.All(s => s._mess != m)) is { } mess)
        {
            _mess = mess;
            Go(Job.Clean, mess.Position);
        }
        else if (w.Zone.Find("ledger") is { } rest && Position.DistanceTo(w.Zone.Approach(rest.Center)) > 2.5) Go(Job.Idle, rest.Center);
    }

    private void Go(Job job, Vec2 place)
    {
        _job = job;
        _walker.GoTo(tavern.World.Zone, this, tavern.World.Zone.Approach(place, Position));
    }

    private void Done(World w)
    {
        (_job, _guest, _mess, _inHand) = (Job.Idle, null, null, null);
        _think = w.Number("staff.think_time");
    }
}

using System.Runtime.CompilerServices;
using SuperGame.Bot;
using SuperGame.Core;
using SuperGame.Modules.Tavern;

namespace SuperGame.Tests;

[AttributeUsage(AttributeTargets.Method)]
public sealed class TestAttribute : Attribute;

public sealed class CheckFailed(string message) : Exception(message);

public static class Check
{
    public static void That(bool condition, string message = "", [CallerArgumentExpression(nameof(condition))] string code = "")
    {
        if (!condition) throw new CheckFailed($"{code}{(message == "" ? "" : $": {message}")}");
    }

    public static void Same(double expected, double actual, [CallerArgumentExpression(nameof(actual))] string code = "")
    {
        if (Math.Abs(expected - actual) > 1e-6) throw new CheckFailed($"{code} is {actual}, expected {expected}");
    }

    public static string Throws(Action action)
    {
        try { action(); }
        catch (GameDataException e) { return e.Message; }
        throw new CheckFailed("a GameDataException was expected");
    }
}

/// <summary>A connection that never leaves the memory: same messages as the network, without the network.</summary>
public sealed class MemoryLink(bool local = true) : IClientLink
{
    public bool IsLocal => local;
    public Queue<string> Inbox { get; } = new();
    public string? Closed { get; private set; }
    public void Send(string json) => Inbox.Enqueue(json);
    public void Close(string reason) => Closed = reason;
}

/// <summary>One world with players driven by <see cref="Autopilot"/>.</summary>
public sealed class Game
{
    public static readonly string Root = GameData.FindRoot(AppContext.BaseDirectory);
    public static readonly GameData Data = GameData.Load(Root, typeof(TavernSystem).Assembly);

    private readonly List<(MemoryLink Link, Autopilot Bot)> _bots = [];
    public World World { get; }
    public GameHost Host { get; }
    public IEnumerable<Autopilot> Bots => _bots.Select(b => b.Bot);
    public TavernSystem Tavern => World.Get<TavernSystem>()!;

    public Game(string profile = "classic", int bots = 1, bool reckless = false, bool admin = true, params (string Key, object Value)[] settings)
    {
        var values = Data.NewParams(profile);
        values.Set("world.seed", 7, ParamLayer.CommandLine);
        foreach (var (key, value) in settings) values.Set(key, value, ParamLayer.CommandLine);
        World = new World(Data, values, profile);
        Host = new GameHost(World, (_, _) => admin);
        for (int i = 1; i <= bots; i++) AddBot($"Bot{i}", i, reckless);
    }

    public Autopilot AddBot(string name, int seed, bool reckless = false)
    {
        var link = new MemoryLink();
        Host.Attach(link);
        var bot = new Autopilot(name, m => Host.Receive(link, m), seed) { Reckless = reckless };
        bot.Connect();
        while (link.Inbox.TryDequeue(out string? message)) bot.Receive(message);
        _bots.Add((link, bot));
        return bot;
    }

    public Player PlayerOf(Autopilot bot) => (Player)World.Find(bot.Id)!;

    public void Step(double dt = 0.05)
    {
        Host.Step(dt);
        foreach (var (link, bot) in _bots)
        {
            while (link.Inbox.TryDequeue(out string? message)) bot.Receive(message);
            bot.Step(dt);
        }
    }

    public void Run(double seconds, double dt = 0.05) { for (double t = 0; t < seconds; t += dt) Step(dt); }

    /// <summary>Plays until the morning of this day.</summary>
    public void RunToDay(int day, double limit = 4000)
    {
        for (double t = 0; World.Day < day; t += 0.1)
        {
            if (t > limit) throw new CheckFailed($"day {day} was not reached after {limit} seconds (day {World.Day}, hour {World.Hour:0.0}, {Tavern.Guests.Count} guests)");
            Step(0.1);
        }
    }
}

using System.Collections.Concurrent;
using System.Diagnostics;
using System.Net;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json.Nodes;
using SuperGame.Core;

namespace SuperGame.Server;

public sealed record ServerOptions
{
    public int Port { get; init; } = 7777;
    public IPAddress Address { get; init; } = IPAddress.Loopback;
    /// <summary>Players on the same computer may change the settings.</summary>
    public bool LocalAdmin { get; init; }
    public string AdminKey { get; init; } = "";
    public string SavePath { get; init; } = "";
    /// <summary>Stops the server this many seconds after the last player has left. 0 = never.</summary>
    public double StopWhenEmpty { get; init; }
    public IReadOnlySet<string> AllowedOrigins { get; init; } = new HashSet<string>();
}

/// <summary>Runs one world: a single thread owns the rules, the network only posts messages to it.</summary>
public sealed class GameServer
{
    private readonly ServerOptions _options;
    private readonly TcpListener _listener;
    private readonly ConcurrentQueue<Action> _inbox = new();
    private readonly CancellationTokenSource _stop = new();

    public GameHost Host { get; }
    public int Port => ((IPEndPoint)_listener.LocalEndpoint).Port;

    public GameServer(World world, ServerOptions options)
    {
        _options = options;
        Host = new GameHost(world, (link, key) => (options.LocalAdmin && link.IsLocal) || (options.AdminKey != "" && SameSecret(key, options.AdminKey)));
        if (options.SavePath != "" && File.Exists(options.SavePath))
            world.Load(JsonNode.Parse(File.ReadAllText(options.SavePath))!.AsObject());
        _listener = new TcpListener(options.Address, options.Port);
        _listener.Start();
        _ = AcceptLoop();
    }

    public void Stop() => _stop.Cancel();
    public void Post(Action action) => _inbox.Enqueue(action);

    /// <summary>Blocks until <see cref="Stop"/> is called.</summary>
    public void Run()
    {
        var clock = Stopwatch.StartNew();
        double next = 0, empty = 0, saved = 0;
        bool visited = false;
        while (!_stop.IsCancellationRequested)
        {
            double dt = 1.0 / Host.World.Params.Int("server.tick_rate");
            while (_inbox.TryDequeue(out var action))
            {
                // One player who triggers a bug must not end the game of everyone else, but the bug has to be visible.
                try { action(); }
                catch (Exception e) { Console.Error.WriteLine($"BUG while handling a message: {e}"); }
            }
            bool idle = Host.PlayerCount == 0;
            if (!idle || !Host.World.Params.Flag("server.pause_if_empty")) Host.Step(dt);

            visited |= !idle;
            if (idle && visited && empty == 0) Save(); // The last player may come back to the menu at once and want to continue.
            empty = idle ? empty + dt : 0;
            if (_options.StopWhenEmpty > 0 && empty > (visited ? _options.StopWhenEmpty : Math.Max(30, _options.StopWhenEmpty))) break;
            double every = Host.World.Params.Number("server.autosave");
            if (!idle && every > 0 && (saved += dt) >= every) { saved = 0; Save(); }

            next += dt;
            double wait = next - clock.Elapsed.TotalSeconds;
            if (wait > 0) Thread.Sleep(TimeSpan.FromSeconds(wait));
            else if (wait < -1) next = clock.Elapsed.TotalSeconds; // The computer slept or froze: do not try to catch up.
        }
        Save();
        _listener.Stop();
    }

    /// <summary>Writes to a temporary file first, so that a power cut never destroys the previous save.</summary>
    public void Save()
    {
        if (_options.SavePath == "") return;
        if (Path.GetDirectoryName(Path.GetFullPath(_options.SavePath)) is { } dir) Directory.CreateDirectory(dir);
        string temporary = _options.SavePath + ".tmp";
        File.WriteAllText(temporary, Host.World.Save().Write(indented: true));
        File.Move(temporary, _options.SavePath, true);
    }

    private async Task AcceptLoop()
    {
        while (!_stop.IsCancellationRequested)
        {
            TcpClient tcp;
            try { tcp = await _listener.AcceptTcpClientAsync(_stop.Token); }
            catch (Exception e) when (e is OperationCanceledException or ObjectDisposedException or SocketException or InvalidOperationException) { if (_stop.IsCancellationRequested) return; continue; }
            _ = WebSocketLink.Serve(tcp, _options.AllowedOrigins,
                link => Post(() => Host.Attach(link)),
                (link, message) => Post(() => Host.Receive(link, message)),
                link => Post(() => Host.Detach(link)));
        }
    }

    private static bool SameSecret(string a, string b) => CryptographicOperations.FixedTimeEquals(SHA256.HashData(Encoding.UTF8.GetBytes(a)), SHA256.HashData(Encoding.UTF8.GetBytes(b)));
}

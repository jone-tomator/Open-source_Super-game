using System.Net.Sockets;
using System.Net.WebSockets;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using SuperGame.Core;
using SuperGame.Server;

namespace SuperGame.Tests;

public static class Network
{
    private static (GameHost Host, MemoryLink Link, World World) Connect(bool admin)
    {
        var game = new Game(bots: 0, admin: admin);
        var link = new MemoryLink();
        game.Host.Attach(link);
        game.Host.Receive(link, """{"t":"hello","v":1,"name":"Test","save":"abc","lang":"fr"}""");
        return (game.Host, link, game.World);
    }

    private static List<string> Read(MemoryLink link) { var all = link.Inbox.ToList(); link.Inbox.Clear(); return all; }

    [Test]
    public static void Following_the_changes_gives_the_same_world_as_arriving_now()
    {
        var game = new Game("hero", bots: 2, settings: [("time.wake_hour", 17), ("reputation.start", 60), ("economy.start_gold", 900)]);
        for (int i = 1; i <= 12; i++)
        {
            game.Run(7);
            game.World.Find(game.Bots.First().Id)!.Yaw += 0.5; // Something changes at the very moment when the newcomer arrives.
            var newcomer = game.AddBot($"New{i}", 1);
            game.Step();
            foreach (var old in game.Bots.Where(b => b != newcomer))
            {
                Check.That(old.Things.Count == newcomer.Things.Count, $"{old.Things.Count} things known instead of {newcomer.Things.Count}");
                if (old.Lang == newcomer.Lang)
                    foreach (var (id, thing) in newcomer.Things)
                        Check.That(JsonNode.DeepEquals(JsonNode.Parse(thing.GetRawText()), JsonNode.Parse(old.Things[id].GetRawText())), $"{old.Things[id]} instead of {thing}");
            }
        }
    }

    [Test]
    public static void Cheating_is_refused()
    {
        var (host, link, world) = Connect(false);
        for (int i = 0; i < 20; i++) host.Step(0.05);
        var p = world.Players.Single();
        Vec2 start = p.Position;
        Read(link);

        host.Receive(link, """{"t":"move","x":1,"y":0,"z":1}"""); // Teleportation.
        Check.That(p.Position == start && Read(link).Single().Contains("\"correct\""));
        host.Receive(link, """{"t":"move","x":1e999,"y":0,"z":0}"""); // Infinity.
        Check.That(p.Position == start);
        Read(link);
        host.Receive(link, $$"""{"t":"move","x":{{start.X - 1.5}},"y":0,"z":{{start.Z}}}"""); // An honest step.
        Check.That(Math.Abs(p.Position.X - start.X + 1.5) < 1e-9 && Read(link).Count == 0);
        for (int i = 0; i < 40; i++)
        {
            host.Step(0.05);
            host.Receive(link, $$"""{"t":"move","x":{{p.Position.X}},"y":0,"z":{{p.Position.Z + 0.3}}}"""); // Walking into the south wall.
        }
        Check.That(p.Position.Z < 13, $"{p.Position}");

        host.Receive(link, """{"t":"set","k":"economy.price","v":20}"""); // Not an administrator.
        Check.Same(1, world.Number("economy.price"));
        double gold = world.Gold;
        host.Receive(link, """{"t":"act","a":"tavern.upgrade","arg":"cauldron"}"""); // 90 gold, only 60 in the till.
        Check.Same(gold, world.Gold);
    }

    [Test]
    public static void Administrators_change_settings_for_everyone()
    {
        var (host, link, world) = Connect(true);
        Read(link);
        host.Receive(link, """{"t":"set","k":"economy.price","v":2.5}""");
        Check.Same(2.5, world.Number("economy.price"));
        Check.That(Read(link).Single() == """{"t":"param","k":"economy.price","v":2.5}""");
        host.Receive(link, """{"t":"set","k":"economy.price","v":null}"""); // Back to the value of the branch.
        Check.Same(1, world.Number("economy.price"));
        Read(link);
        host.Receive(link, """{"t":"set","k":"world.zone","v":"tavern"}"""); // Needs a new game.
        host.Receive(link, """{"t":"set","k":"rpg.system","v":"nothing"}""");
        host.Receive(link, """{"t":"set","k":"no.such.key","v":1}""");
        Check.That(Read(link).Count(m => m.Contains("\"error\"")) == 3);
    }

    [Test]
    public static void Random_messages_never_break_the_server()
    {
        var (host, link, world) = Connect(true);
        var rng = new Rng(42);
        string[] types = ["hello", "move", "use", "act", "panel", "chat", "set", "", "zzz"];
        string[] keys = ["t", "a", "arg", "x", "y", "z", "yaw", "look", "id", "m", "k", "v", "lang"];
        string[] values = ["1", "-5", "1e308", "null", "true", "[]", "{}", "\"\"", "\"é\\u0000\\n\"", "\"rpg.system\"", "\"hero\"", "\"rpg.cast\"", "\"tavern\"", "99999999999999999999"];
        for (int i = 0; i < 20_000; i++)
        {
            string body = string.Join(",", Enumerable.Range(0, rng.Int(0, 6)).Select(_ => $"\"{rng.Pick(keys)}\":{rng.Pick(values)}"));
            string message = $"{{\"t\":\"{rng.Pick(types)}\"{(body == "" ? "" : "," + body)}}}";
            if (rng.Chance(0.1)) message = message[..rng.Int(0, message.Length)];
            host.Receive(link, message);
            if (i % 20 == 0) { host.Step(0.05); Read(link); }
        }
        Check.That(world.Players.Count() == 1 && double.IsFinite(world.Players.Single().Position.X) && double.IsFinite(world.Gold));
    }

    [Test]
    public static async Task Real_connections_work_and_web_pages_are_refused()
    {
        var settings = Game.Data.NewParams("classic");
        var server = new GameServer(new World(Game.Data, settings, "classic"), new ServerOptions { Port = 0, LocalAdmin = true });
        var thread = new Thread(server.Run) { IsBackground = true };
        thread.Start();
        try
        {
            using var socket = new ClientWebSocket();
            await socket.ConnectAsync(new Uri($"ws://127.0.0.1:{server.Port}"), CancellationToken.None);
            await socket.SendAsync("""{"t":"hello","v":1,"name":"Réseau","lang":"fr"}"""u8.ToArray(), WebSocketMessageType.Text, true, CancellationToken.None);
            var welcome = await Receive(socket);
            Check.That(welcome.Str("t") == "welcome" && welcome.Flag("admin") && welcome.Get("info")!.Value.Items("params").Count() == Game.Data.Params.Count);
            JsonElement snap;
            do snap = await Receive(socket); while (snap.Str("t") != "snap");
            Check.That(snap.Items("e").Any(e => e.Str("label") == "Réseau") && snap.Get("hud") is not null);

            using var page = new ClientWebSocket();
            page.Options.SetRequestHeader("Origin", "https://example.com");
            bool refused = false;
            try { await page.ConnectAsync(new Uri($"ws://127.0.0.1:{server.Port}"), CancellationToken.None); } catch (WebSocketException) { refused = true; }
            Check.That(refused, "a web page must not be able to talk to the local server");

            using var garbage = new TcpClient("127.0.0.1", server.Port);
            await garbage.GetStream().WriteAsync(Encoding.ASCII.GetBytes("GET / HTTP/1.1\r\n\r\n"));
            var answer = new byte[200];
            int length = await garbage.GetStream().ReadAsync(answer);
            Check.That(Encoding.ASCII.GetString(answer, 0, length).StartsWith("HTTP/1.1 426", StringComparison.Ordinal));

            await socket.CloseAsync(WebSocketCloseStatus.NormalClosure, "bye", CancellationToken.None);
            for (int i = 0; i < 100 && server.Host.PlayerCount > 0; i++) await Task.Delay(20);
            Check.That(server.Host.PlayerCount == 0);
        }
        finally { server.Stop(); }
        Check.That(thread.Join(3000), "the server must stop when asked");
    }

    private static async Task<JsonElement> Receive(ClientWebSocket socket)
    {
        var buffer = new byte[1 << 20];
        int length = 0;
        using var limit = new CancellationTokenSource(5000);
        while (true)
        {
            var part = await socket.ReceiveAsync(buffer.AsMemory(length), limit.Token);
            length += part.Count;
            if (part.EndOfMessage) return JsonDocument.Parse(buffer.AsMemory(0, length)).RootElement.Clone();
        }
    }
}

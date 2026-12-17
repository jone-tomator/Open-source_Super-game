using System.Globalization;
using System.Net.WebSockets;
using System.Text;
using SuperGame.Bot;

// Fills a server with players:  dotnet run --project clients/bot -- --url ws://127.0.0.1:7777 --bots 8 --seconds 60

string url = "ws://127.0.0.1:7777";
int bots = 3;
double seconds = 60;
for (int i = 0; i + 1 < args.Length; i += 2)
    switch (args[i])
    {
        case "--url": url = args[i + 1]; break;
        case "--bots": bots = int.Parse(args[i + 1], CultureInfo.InvariantCulture); break;
        case "--seconds": seconds = double.Parse(args[i + 1], CultureInfo.InvariantCulture); break;
        default: Console.Error.WriteLine($"Unknown option {args[i]}. Options: --url, --bots, --seconds"); return 1;
    }

string[] names = ["Ada", "Linus", "Grace", "Alan", "Hedy", "Margaret", "Dennis", "Radia"];
var results = await Task.WhenAll(Enumerable.Range(1, bots).Select(i => Play(i <= names.Length ? names[i - 1] : $"Bot {i}", i)));
return results.All(ok => ok) ? 0 : 1;

async Task<bool> Play(string name, int seed)
{
    using var socket = new ClientWebSocket();
    try
    {
        await socket.ConnectAsync(new Uri(url), CancellationToken.None);
        var outgoing = new Queue<string>();
        var bot = new Autopilot(name, outgoing.Enqueue, seed);
        bot.Connect();

        // Messages are read on the side but handled between two steps, so that the bot never needs a lock.
        var incoming = new System.Collections.Concurrent.ConcurrentQueue<string>();
        var reader = Read(socket, incoming);
        var end = DateTime.UtcNow.AddSeconds(seconds);
        while (DateTime.UtcNow < end && !reader.IsCompleted)
        {
            while (incoming.TryDequeue(out string? message)) bot.Receive(message);
            bot.Step(0.05);
            while (outgoing.TryDequeue(out string? message)) await socket.SendAsync(Encoding.UTF8.GetBytes(message), WebSocketMessageType.Text, true, CancellationToken.None);
            await Task.Delay(50);
        }
        Console.WriteLine($"{name,-10} level {bot.Level}, gold {bot.Stat("gold")}, corrected {bot.Corrections} time(s), errors: {(bot.Errors.Count == 0 ? "none" : string.Join(" | ", bot.Errors.Distinct()))}");
        if (reader.IsCompleted) { Console.Error.WriteLine($"{name}: disconnected by the server ({socket.CloseStatusDescription})"); return false; }
        await socket.CloseOutputAsync(WebSocketCloseStatus.NormalClosure, "bye", CancellationToken.None);
        return true;
    }
    catch (WebSocketException e) { Console.Error.WriteLine($"{name}: {e.Message}"); return false; }
}

static async Task Read(ClientWebSocket socket, System.Collections.Concurrent.ConcurrentQueue<string> incoming)
{
    var buffer = new byte[64 * 1024];
    using var message = new MemoryStream();
    try
    {
        while (true)
        {
            var part = await socket.ReceiveAsync(buffer, CancellationToken.None);
            if (part.MessageType == WebSocketMessageType.Close) return;
            message.Write(buffer, 0, part.Count);
            if (!part.EndOfMessage) continue;
            incoming.Enqueue(Encoding.UTF8.GetString(message.GetBuffer(), 0, (int)message.Length));
            message.SetLength(0);
        }
    }
    catch (Exception e) when (e is WebSocketException or ObjectDisposedException) { }
}

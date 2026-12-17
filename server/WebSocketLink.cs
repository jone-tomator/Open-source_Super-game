using System.Net;
using System.Net.Sockets;
using System.Net.WebSockets;
using System.Security.Cryptography;
using System.Text;
using System.Threading.Channels;
using SuperGame.Core;

namespace SuperGame.Server;

/// <summary>
/// A WebSocket client on a plain TCP socket. .NET provides the protocol itself, only the HTTP handshake is done here,
/// so the server needs neither a web framework nor administrator rights.
/// </summary>
public sealed class WebSocketLink : IClientLink
{
    private const int MaxMessage = 16 * 1024, MaxHeader = 8 * 1024, MaxQueue = 256;
    private const double MessagesPerSecond = 120;

    private readonly WebSocket _socket;
    private readonly Channel<string> _outgoing = Channel.CreateBounded<string>(new BoundedChannelOptions(MaxQueue) { SingleReader = true, FullMode = BoundedChannelFullMode.Wait });
    private readonly CancellationTokenSource _stop = new();

    public bool IsLocal { get; }

    private WebSocketLink(WebSocket socket, bool isLocal) => (_socket, IsLocal) = (socket, isLocal);

    public void Send(string json)
    {
        // A client too slow to read its messages is disconnected instead of filling the memory of the server.
        if (!_outgoing.Writer.TryWrite(json)) Close("too slow");
    }

    public void Close(string reason)
    {
        _outgoing.Writer.TryWrite("\u0000" + reason);
        _outgoing.Writer.TryComplete();
        _stop.CancelAfter(TimeSpan.FromSeconds(2));
    }

    /// <summary>Handles one connection from start to finish.</summary>
    public static async Task Serve(TcpClient tcp, IReadOnlySet<string> allowedOrigins, Action<WebSocketLink> opened, Action<WebSocketLink, string> received, Action<WebSocketLink> closed)
    {
        using (tcp)
        {
            tcp.NoDelay = true;
            var stream = tcp.GetStream();
            using var limit = new CancellationTokenSource(TimeSpan.FromSeconds(5));
            string? key;
            try { key = await Handshake(stream, allowedOrigins, limit.Token); }
            catch (Exception e) when (e is IOException or OperationCanceledException or SocketException) { return; }
            if (key is null) return;

            using var socket = WebSocket.CreateFromStream(stream, new WebSocketCreationOptions { IsServer = true, KeepAliveInterval = TimeSpan.FromSeconds(15) });
            var link = new WebSocketLink(socket, tcp.Client.RemoteEndPoint is IPEndPoint ip && IPAddress.IsLoopback(ip.Address));
            opened(link);
            var writer = link.WriteLoop();
            try { await link.ReadLoop(received); }
            catch (Exception e) when (e is WebSocketException or IOException or OperationCanceledException) { }
            finally
            {
                closed(link);
                link._outgoing.Writer.TryComplete();
                link._stop.CancelAfter(TimeSpan.FromSeconds(2));
                await writer;
                try { if (socket.State == WebSocketState.CloseReceived) await socket.CloseOutputAsync(WebSocketCloseStatus.NormalClosure, null, link._stop.Token); }
                catch (Exception e) when (e is WebSocketException or IOException or OperationCanceledException) { }
            }
        }
    }

    private async Task ReadLoop(Action<WebSocketLink, string> received)
    {
        var buffer = new byte[MaxMessage];
        double budget = MessagesPerSecond;
        long last = Environment.TickCount64;
        while (_socket.State == WebSocketState.Open)
        {
            int length = 0;
            ValueWebSocketReceiveResult part;
            do
            {
                if (length == buffer.Length) { Close("message too long"); return; }
                part = await _socket.ReceiveAsync(buffer.AsMemory(length), _stop.Token);
                if (part.MessageType == WebSocketMessageType.Close) return;
                length += part.Count;
            }
            while (!part.EndOfMessage);

            long now = Environment.TickCount64;
            budget = Math.Min(MessagesPerSecond, budget + (now - last) / 1000.0 * MessagesPerSecond) - 1;
            last = now;
            if (budget < 0) { Close("too many messages"); return; }
            received(this, Encoding.UTF8.GetString(buffer, 0, length));
        }
    }

    private async Task WriteLoop()
    {
        try
        {
            await foreach (string message in _outgoing.Reader.ReadAllAsync(_stop.Token))
            {
                if (message.StartsWith('\u0000'))
                {
                    await _socket.CloseOutputAsync(WebSocketCloseStatus.PolicyViolation, message[1..], _stop.Token);
                    return;
                }
                await _socket.SendAsync(Encoding.UTF8.GetBytes(message), WebSocketMessageType.Text, true, _stop.Token);
            }
        }
        catch (Exception e) when (e is WebSocketException or IOException or OperationCanceledException or ObjectDisposedException) { _stop.Cancel(); }
    }

    private static async Task<string?> Handshake(NetworkStream stream, IReadOnlySet<string> allowedOrigins, CancellationToken stop)
    {
        var header = new StringBuilder();
        var one = new byte[1];
        while (!header.ToString(Math.Max(0, header.Length - 4), Math.Min(4, header.Length)).Equals("\r\n\r\n", StringComparison.Ordinal))
        {
            if (header.Length > MaxHeader || await stream.ReadAsync(one, stop) == 0) return null;
            header.Append((char)one[0]);
        }
        var fields = header.ToString().Split("\r\n").Skip(1).Select(l => l.Split(':', 2)).Where(p => p.Length == 2)
            .GroupBy(p => p[0].Trim(), StringComparer.OrdinalIgnoreCase).ToDictionary(g => g.Key, g => g.First()[1].Trim(), StringComparer.OrdinalIgnoreCase);

        // Browsers always announce the page they come from. Without this check, any web page opened by the player
        // could talk to the game running on the same computer.
        if (fields.TryGetValue("Origin", out string? origin) && !allowedOrigins.Contains(origin)) return await Refuse(stream, "403 Forbidden", stop);
        if (!fields.TryGetValue("Sec-WebSocket-Key", out string? key)) return await Refuse(stream, "426 Upgrade Required", stop);

        string accept = Convert.ToBase64String(SHA1.HashData(Encoding.ASCII.GetBytes(key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11")));
        await stream.WriteAsync(Encoding.ASCII.GetBytes($"HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: {accept}\r\n\r\n"), stop);
        return key;
    }

    private static async Task<string?> Refuse(NetworkStream stream, string status, CancellationToken stop)
    {
        await stream.WriteAsync(Encoding.ASCII.GetBytes($"HTTP/1.1 {status}\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"), stop);
        return null;
    }
}

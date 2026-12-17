using System.Text.Json;

namespace SuperGame.Core;

/// <summary>Something placed by the map: a station, the ledger, a fireplace... <paramref name="Center"/> is the middle of its cells.</summary>
public sealed record Spot(string Type, string Id, Vec2 Center, int Width);

public sealed record SeatSpot(Vec2 Position, double Yaw, Vec2 Plate);
public sealed record TableSpot(int Index, Vec2 Center, List<SeatSpot> Seats);

/// <summary>
/// A map drawn with characters, one per square metre. Anybody can redraw the tavern in a text editor,
/// Git shows readable differences, and no file format belongs to an engine.
/// </summary>
public sealed class Zone
{
    private const string Walkable = ".,=D";
    private readonly string[] _rows;
    private readonly Dictionary<char, JsonElement> _legend = [];

    public string Id { get; }
    public JsonElement Json { get; }
    public int Width { get; }
    public int Depth { get; }
    public List<Spot> Spots { get; } = [];
    public List<TableSpot> Tables { get; } = [];

    public Zone(string id, JsonElement json)
    {
        (Id, Json) = (id, json);
        _rows = [.. json.Items("rows").Select(r => r.GetString()!)];
        if (_rows.Length == 0) throw new GameDataException($"zones/{id}.json: no rows.");
        (Width, Depth) = (_rows[0].Length, _rows.Length);
        for (int z = 0; z < Depth; z++)
            if (_rows[z].Length != Width) throw new GameDataException($"zones/{id}.json: row {z} has {_rows[z].Length} characters instead of {Width}.");
        if (json.Get("legend") is { } legend)
            foreach (var entry in legend.EnumerateObject()) _legend[entry.Name[0]] = entry.Value;
        ReadSpots();
        ReadTables();
    }

    public char At(int x, int z) => x < 0 || z < 0 || x >= Width || z >= Depth ? ' ' : _rows[z][x];
    public char At(Vec2 p) => At((int)Math.Floor(p.X), (int)Math.Floor(p.Z));
    public bool IsWalkable(int x, int z) => Walkable.Contains(At(x, z)) || (_legend.TryGetValue(At(x, z), out var l) && l.Flag("walkable"));
    /// <summary>Cells that block a player completely. Furniture is left to the physics of the client.</summary>
    public bool IsWall(Vec2 p) => At(p) is '#' or 'W' or ' ';
    public Spot? Find(string type, string id = "") => Spots.FirstOrDefault(s => s.Type == type && (id == "" || s.Id == id));

    public List<Vec2> Spawns(string kind) => Json.Get("spawns")?.Items(kind).Select(p => new Vec2(p[0].GetDouble(), p[1].GetDouble())).ToList() ?? [];

    /// <summary>The closest free floor next to a solid place, where a character stands to use it.</summary>
    public Vec2 Approach(Vec2 place, Vec2? from = null)
    {
        Vec2 best = place;
        double bestScore = double.MaxValue;
        int cx = (int)Math.Floor(place.X), cz = (int)Math.Floor(place.Z);
        for (int dz = -2; dz <= 2; dz++)
            for (int dx = -2; dx <= 2; dx++)
            {
                if (!IsWalkable(cx + dx, cz + dz)) continue;
                var p = new Vec2(cx + dx + 0.5, cz + dz + 0.5);
                double score = p.DistanceTo(place) * 10 + (from is { } f ? p.DistanceTo(f) * 0.1 : 0);
                if (score < bestScore) (best, bestScore) = (p, score);
            }
        return best;
    }

    /// <summary>A* on the grid, then shortcuts in straight lines so that characters do not walk like robots.</summary>
    public List<Vec2> FindPath(Vec2 from, Vec2 to)
    {
        int Index(Vec2 p) => Math.Clamp((int)Math.Floor(p.Z), 0, Depth - 1) * Width + Math.Clamp((int)Math.Floor(p.X), 0, Width - 1);
        int start = Index(from), goal = Index(to);
        if (start == goal) return [to];
        bool Free(int x, int z) => IsWalkable(x, z) || (z * Width + x == goal && x >= 0 && x < Width) || (z * Width + x == start && x >= 0 && x < Width);

        var cameFrom = new int[Width * Depth];
        var cost = new double[Width * Depth];
        Array.Fill(cost, double.MaxValue);
        cost[start] = 0;
        cameFrom[start] = start;
        var open = new PriorityQueue<int, double>();
        open.Enqueue(start, 0);
        int gx = goal % Width, gz = goal / Width;
        while (open.TryDequeue(out int cell, out _) && cell != goal)
        {
            int x = cell % Width, z = cell / Width;
            for (int dz = -1; dz <= 1; dz++)
                for (int dx = -1; dx <= 1; dx++)
                {
                    if ((dx == 0 && dz == 0) || !Free(x + dx, z + dz)) continue;
                    if (dx != 0 && dz != 0 && (!IsWalkable(x + dx, z) || !IsWalkable(x, z + dz))) continue;
                    int next = (z + dz) * Width + x + dx;
                    double c = cost[cell] + (dx != 0 && dz != 0 ? 1.4142 : 1);
                    if (c >= cost[next]) continue;
                    cost[next] = c;
                    cameFrom[next] = cell;
                    open.Enqueue(next, c + Math.Max(Math.Abs(x + dx - gx), Math.Abs(z + dz - gz)));
                }
        }
        if (cost[goal] == double.MaxValue) return [];

        var cells = new List<Vec2> { to };
        for (int c = cameFrom[goal]; c != start; c = cameFrom[c]) cells.Insert(0, new Vec2(c % Width + 0.5, c / Width + 0.5));

        var path = new List<Vec2>();
        Vec2 here = from;
        for (int i = 0; i < cells.Count;)
        {
            int far = i;
            for (int j = i + 1; j < cells.Count - 1 && IsClear(here, cells[j]); j++) far = j;
            path.Add(here = cells[far]);
            i = far + 1;
        }
        return path;
    }

    private bool IsClear(Vec2 a, Vec2 b)
    {
        double length = a.DistanceTo(b);
        var dir = (b - a) * (1 / Math.Max(length, 1e-6));
        var side = new Vec2(-dir.Z, dir.X) * 0.3;
        for (double d = 0; d <= length; d += 0.2)
            foreach (var p in (Vec2[])[a + dir * d + side, a + dir * d - side])
                if (!IsWalkable((int)Math.Floor(p.X), (int)Math.Floor(p.Z))) return false;
        return true;
    }

    private void ReadSpots()
    {
        for (int z = 0; z < Depth; z++)
            for (int x = 0; x < Width; x++)
            {
                char c = At(x, z);
                if (!_legend.TryGetValue(c, out var l)) continue;
                int width = 1;
                while (At(x + width, z) == c) width++;
                Spots.Add(new Spot(l.Str("spot"), l.Str("id"), new Vec2(x + width / 2.0, z + 0.5), width));
                x += width - 1;
            }
    }

    private void ReadTables()
    {
        var seen = new HashSet<(int, int)>();
        for (int z = 0; z < Depth; z++)
            for (int x = 0; x < Width; x++)
            {
                if (At(x, z) != 'T' || seen.Contains((x, z))) continue;
                var cells = new List<(int X, int Z)>();
                var todo = new Queue<(int, int)>([(x, z)]);
                seen.Add((x, z));
                while (todo.TryDequeue(out var c))
                {
                    cells.Add(c);
                    foreach (var n in Around(c.Item1, c.Item2)) if (At(n.X, n.Z) == 'T' && seen.Add(n)) todo.Enqueue(n);
                }
                var seats = new List<SeatSpot>();
                foreach (var c in cells)
                    foreach (var n in Around(c.X, c.Z))
                        if (At(n.X, n.Z) == 'o')
                        {
                            Vec2 seat = new(n.X + 0.5, n.Z + 0.5), table = new(c.X + 0.5, c.Z + 0.5);
                            seats.Add(new SeatSpot(seat, seat.YawTo(table), seat + (table - seat) * 0.72));
                        }
                Tables.Add(new TableSpot(Tables.Count, new Vec2(cells.Average(c => c.X + 0.5), cells.Average(c => c.Z + 0.5)), seats));
            }
    }

    private static (int X, int Z)[] Around(int x, int z) => [(x - 1, z), (x + 1, z), (x, z - 1), (x, z + 1)];
}

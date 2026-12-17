using System.Text.Json.Nodes;
using SuperGame.Core;
using SuperGame.Modules.Tavern;

namespace SuperGame.Modules.EconomyMarket;

/// <summary>Supply and demand in its simplest form: a trend per dish and per day, pushed down by each sale.</summary>
[Slot("economy", "market")]
public sealed class MarketEconomy : ISystem, IPricing
{
    private sealed class Quote { public double Now = 1, Trend = 1; }

    private readonly Dictionary<string, Quote> _quotes = [];
    private int _day;

    public void Tick(World w, double dt)
    {
        if (_day != w.Day)
        {
            _day = w.Day;
            foreach (var q in _quotes.Values) q.Trend = RollTrend(w);
        }
        double k = Math.Min(1, w.Number("market.recovery") * dt);
        foreach (var q in _quotes.Values) q.Now += (q.Trend - q.Now) * k;
    }

    public double Price(World w, string itemId, double basePrice) => basePrice * Limit(w, Find(w, itemId).Now);
    public void Sold(World w, string itemId) => Find(w, itemId).Now = Limit(w, Find(w, itemId).Now * (1 - w.Number("market.sale_drop")));

    private static double Limit(World w, double v) => Math.Clamp(v, w.Number("market.min"), w.Number("market.max"));
    private static double RollTrend(World w) { double v = w.Number("market.volatility"); return Limit(w, 1 + w.Rng.Range(-v, v)); }

    private Quote Find(World w, string itemId)
    {
        if (_quotes.TryGetValue(itemId, out var q)) return q;
        double trend = RollTrend(w);
        return _quotes[itemId] = new Quote { Now = trend, Trend = trend };
    }

    public JsonObject? Save(World w) => new(_quotes.Select(q => KeyValuePair.Create(q.Key, (JsonNode?)Json.Round(q.Value.Now, 3))));
    public void Load(World w, JsonObject state) { foreach (var (id, _) in state) Find(w, id).Now = state.Num(id, 1); }
}

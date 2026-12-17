using System.Text.Json;
using System.Text.Json.Nodes;
using SuperGame.Core;

namespace SuperGame.Modules.Base;

/// <summary>One record per player, kept when the player leaves and comes back, and written in the save.</summary>
public sealed class Sheets<T> where T : class, new()
{
    private Dictionary<string, T> _all = [];

    public T this[Player p]
    {
        get
        {
            string key = p.SaveKey != "" ? p.SaveKey : "#" + p.Id;
            return _all.TryGetValue(key, out var sheet) ? sheet : _all[key] = new T();
        }
    }

    public void Reset(Player p) => _all[p.SaveKey != "" ? p.SaveKey : "#" + p.Id] = new T();

    public JsonObject Save() => new(_all.Where(s => !s.Key.StartsWith('#')).Select(s => KeyValuePair.Create(s.Key, JsonSerializer.SerializeToNode(s.Value))));

    public void Load(JsonObject state) =>
        _all = state.Where(s => s.Value is JsonObject).ToDictionary(s => s.Key, s => s.Value.Deserialize<T>() ?? new T());
}

namespace SuperGame.Tests;

/// <summary>
/// Plays every branch and prints how it goes, to tune the numbers:  dotnet run --project tests -- --balance [players] [days]
/// The bots never stop running and buy at random, so read it as "a very busy and not very clever player".
/// </summary>
public static class Balance
{
    public static void Print(int players, int days)
    {
        foreach (string profile in Game.Data.Profiles.Values.OrderBy(p => p.Order).Select(p => p.Id))
        {
            var game = new Game(profile, players);
            Console.WriteLine($"\n{profile}, {players} player(s)\n  day  served  angry  no room  earned  spent   gold  reputation  tables  staff  level");
            for (int day = 2; day <= days + 1; day++)
            {
                game.RunToDay(day);
                var y = game.Tavern.Yesterday!;
                Console.WriteLine($"  {day - 1,3}  {y.Served,6}  {y.Lost,5}  {y.TurnedAway,7}  {y.Earned,6:0}  {y.Spent,5:0}  {game.World.Gold,5:0}  {game.Tavern.Reputation,10:0}  {game.Tavern.Tables,6}  {game.Tavern.Staff.Count,5}  {game.Bots.Max(b => b.Level),5}");
            }
        }
    }
}

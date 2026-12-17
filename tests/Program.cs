using System.Diagnostics;
using System.Reflection;
using SuperGame.Tests;

// Runs every static method marked [Test].   dotnet run --project tests [-- part of a name]

if (args is ["--balance", ..]) { Balance.Print(args.Length > 1 ? int.Parse(args[1]) : 1, args.Length > 2 ? int.Parse(args[2]) : 6); return 0; }

string filter = args.FirstOrDefault() ?? "";
int failed = 0, passed = 0;
foreach (var test in Assembly.GetExecutingAssembly().GetTypes().SelectMany(t => t.GetMethods(BindingFlags.Static | BindingFlags.Public))
             .Where(m => m.GetCustomAttribute<TestAttribute>() != null))
{
    string name = $"{test.DeclaringType!.Name}.{test.Name}".Replace('_', ' ');
    if (!name.Contains(filter, StringComparison.OrdinalIgnoreCase)) continue;
    var clock = Stopwatch.StartNew();
    try
    {
        if (test.Invoke(null, null) is Task task) task.GetAwaiter().GetResult();
        Console.WriteLine($"  ok    {name} ({clock.ElapsedMilliseconds} ms)");
        passed++;
    }
    catch (Exception e)
    {
        var cause = e is TargetInvocationException { InnerException: { } inner } ? inner : e;
        Console.WriteLine($"  FAIL  {name}\n        {(cause is CheckFailed ? cause.Message : string.Join('\n', cause.ToString().Split('\n').Take(6)))}");
        failed++;
    }
}
Console.WriteLine($"\n{passed} passed, {failed} failed.");
return failed == 0 && passed > 0 ? 0 : 1;

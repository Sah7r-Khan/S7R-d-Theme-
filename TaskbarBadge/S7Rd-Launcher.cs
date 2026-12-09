// S7R-d windowless launcher. Compiled on your PC at install time (Add-Type, Windows subsystem),
// so starting an S7R-d script never shows a PowerShell/console window.
//   S7Rd-Launcher.exe "<script.ps1>" [arguments...]
// For the taskbar badge it first checks whether the badge is already running; if so it only
// signals it (Show / Options) and exits, so the 5-minute keep-alive task starts nothing.
using System;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Threading;

static class S7RdLauncher
{
    static string Quote(string s)
    {
        if (s.Length > 0 && s.IndexOfAny(new[] { ' ', '\t', '"' }) < 0) return s;
        return "\"" + s.Replace("\"", "\\\"") + "\"";
    }

    static bool BadgeRunning()
    {
        try
        {
            Mutex m;
            if (Mutex.TryOpenExisting(@"Local\S7Rd-TaskbarBadge", out m)) { m.Dispose(); return true; }
            return false;
        }
        catch (UnauthorizedAccessException) { return true; }
        catch { return false; }
    }

    static void Signal(string name)
    {
        try
        {
            EventWaitHandle h;
            if (EventWaitHandle.TryOpenExisting(@"Local\S7Rd-TaskbarBadge-" + name, out h)) { h.Set(); h.Dispose(); }
        }
        catch { }
    }

    [STAThread]
    static int Main(string[] args)
    {
        if (args.Length == 0) return 1;
        string script = Path.GetFullPath(args[0]);
        if (!File.Exists(script)) return 2;

        if (string.Equals(Path.GetFileName(script), "S7Rd-TaskbarBadge.ps1", StringComparison.OrdinalIgnoreCase) && BadgeRunning())
        {
            string ev = null;
            for (int i = 1; i < args.Length; i++)
            {
                if (string.Equals(args[i], "-Options", StringComparison.OrdinalIgnoreCase)) ev = "Options";
                else if (string.Equals(args[i], "-Show", StringComparison.OrdinalIgnoreCase) && ev == null) ev = "Show";
            }
            if (ev != null) Signal(ev);
            return 0;
        }

        var sb = new StringBuilder("-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File ");
        sb.Append(Quote(script));
        for (int i = 1; i < args.Length; i++) sb.Append(' ').Append(Quote(args[i]));

        string ps = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), @"WindowsPowerShell\v1.0\powershell.exe");
        var psi = new ProcessStartInfo(ps, sb.ToString());
        psi.UseShellExecute = false;
        psi.CreateNoWindow = true;
        psi.WorkingDirectory = Path.GetDirectoryName(script);
        try { Process.Start(psi); return 0; } catch { return 3; }
    }
}

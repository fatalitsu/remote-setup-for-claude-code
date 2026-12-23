// Remote Setup for Claude Code (unofficial).
// Written for the C# 5 compiler that ships with Windows, so it builds without any SDK.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Management;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Security.Principal;
using System.Text;
using System.Text.RegularExpressions;
using Microsoft.Win32;

[assembly: AssemblyTitle("Remote Setup for Claude Code (unofficial)")]
[assembly: AssemblyProduct("Remote Setup for Claude Code (unofficial)")]
[assembly: AssemblyVersion("1.0.0.0")]

static class Program
{
    const string ShortcutName = "Claude Remote Control.lnk";
    const string StateName = ".remote-setup.txt";
    const string CmdName = "start-remote.cmd";
    const string IconName = "remote.ico";

    static string folder;
    static string sessionName = "PC";
    static string desktopDir = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
    static string startupDir = Environment.GetFolderPath(Environment.SpecialFolder.Startup);
    static bool skipSleep, skipStyle, noStart;

    static int Main(string[] args)
    {
        int code;
        try { code = Run(args); }
        catch (Exception e)
        {
            Console.WriteLine();
            Console.WriteLine("Error: " + e.Message);
            code = 1;
        }
        if (!Console.IsInputRedirected && args.Length == 0)
        {
            Console.WriteLine();
            Console.Write("Press Enter to close.");
            Console.ReadLine();
        }
        return code;
    }

    static int Run(string[] args)
    {
        string mode = "setup";
        for (int i = 0; i < args.Length; i++)
        {
            switch (args[i])
            {
                case "--check": mode = "check"; break;
                case "--uninstall": mode = "uninstall"; break;
                case "--help": case "-h": case "/?": PrintHelp(); return 0;
                case "--skip-sleep": skipSleep = true; break;
                case "--skip-style": skipStyle = true; break;
                case "--no-start": noStart = true; break;
                case "--folder": folder = CleanFolder(Value(args, ref i)); break;
                case "--name": sessionName = Value(args, ref i); break;
                case "--desktop-dir": desktopDir = Path.GetFullPath(Value(args, ref i)); break;
                case "--startup-dir": startupDir = Path.GetFullPath(Value(args, ref i)); break;
                default: throw new Exception("Unknown option: " + args[i] + ". Use --help.");
            }
        }
        if (!Regex.IsMatch(sessionName, @"^[A-Za-z0-9][A-Za-z0-9 _-]{0,39}$"))
            throw new Exception("The session name can only use letters, digits, spaces, - and _ (40 characters at most).");

        // The native installer puts claude here. A program started before that install does not have it on PATH yet.
        string local = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), @".local\bin");
        Environment.SetEnvironmentVariable("PATH", Environment.GetEnvironmentVariable("PATH") + ";" + local);

        Console.WriteLine("Remote Setup for Claude Code (unofficial, not affiliated with Anthropic)");
        if (mode == "check") return Check();
        if (mode == "uninstall") return Uninstall();
        return Setup();
    }

    static string Value(string[] args, ref int i)
    {
        if (i + 1 >= args.Length) throw new Exception(args[i] + " needs a value.");
        return args[++i];
    }

    static void PrintHelp()
    {
        Console.WriteLine("Usage: RemoteSetup.exe [options]");
        Console.WriteLine();
        Console.WriteLine("  (no options)         Guided setup");
        Console.WriteLine("  --check              Show the current state, change nothing");
        Console.WriteLine("  --uninstall          Undo the setup; your work folder is kept");
        Console.WriteLine("  --folder <path>      Folder to use (default: C:\\Claude)");
        Console.WriteLine("  --name <name>        Name shown on your phone (default: PC)");
        Console.WriteLine("  --skip-sleep         Do not look at or change sleep settings");
        Console.WriteLine("  --skip-style         Keep the normal console font and colors");
        Console.WriteLine("  --no-start           Do not offer to start Remote Control at the end");
        Console.WriteLine("  --desktop-dir <path> Put the desktop shortcut somewhere else (for testing)");
        Console.WriteLine("  --startup-dir <path> Put the startup shortcut somewhere else (for testing)");
    }

    // ---------------------------------------------------------------- setup

    static int Setup()
    {
        if (new WindowsPrincipal(WindowsIdentity.GetCurrent()).IsInRole(WindowsBuiltInRole.Administrator))
            Console.WriteLine("Note: administrator rights are not needed. If you used another account to elevate, close this and run it normally.");

        Step("1/7", "Claude Code");
        string version = ClaudeVersion();
        if (version == null)
        {
            Console.WriteLine("Claude Code is not installed.");
            if (!Ask("Install it now with the official installer from claude.ai?", true))
            {
                Console.WriteLine("Install it yourself, then run this again: https://code.claude.com/docs/en/setup");
                return 1;
            }
            Attached("powershell.exe", "-NoProfile -Command \"irm https://claude.ai/install.ps1 | iex\"");
            version = ClaudeVersion();
            if (version == null) throw new Exception("Claude Code still cannot be found. Open a new window and run this again.");
        }
        Console.WriteLine("Found: " + version);

        List<string> blockers = Blockers();
        if (blockers.Count > 0)
        {
            Console.WriteLine("These settings can block Remote Control (values are not shown, nothing was changed):");
            foreach (string b in blockers) Console.WriteLine("  - " + b);
            if (!Ask("Continue anyway?", false)) return 1;
        }

        Step("2/7", "Sign in");
        if (!SignIn()) return 1;

        Step("3/7", "Folder");
        if (folder == null)
        {
            Console.Write("Folder for your remote sessions [C:\\Claude]: ");
            string typed = Console.ReadLine();
            folder = CleanFolder(string.IsNullOrWhiteSpace(typed) ? @"C:\Claude" : typed.Trim().Trim('"'));
        }
        Dictionary<string, string> state = LoadState();
        Directory.CreateDirectory(Path.Combine(folder, "work"));
        Create(state, CmdName, Encoding.ASCII.GetBytes(CmdText()));
        Create(state, "CLAUDE.md", Resource("CLAUDE.md"));
        Create(state, IconName, MakeIcon());
        SaveState(state);

        Step("4/7", "Shortcuts");
        if (Ask("Add a shortcut on the desktop?", true)) MakeShortcut(desktopDir);
        if (Ask("Start automatically when you sign in to Windows?", true)) MakeShortcut(startupDir);

        Step("5/7", "Look");
        if (skipStyle) Console.WriteLine("Skipped.");
        else if (Ask("Use the Newsreader font and an orange \"Connected\" line in the Remote Control window?", true)) WindowStyle.Apply(state, Resource(WindowStyle.FontFile));
        SaveState(state);

        Step("6/7", "Sleep");
        if (skipSleep) Console.WriteLine("Skipped.");
        else Sleep(state);

        Step("7/7", "Start");
        Console.WriteLine("The first start asks two questions: whether you trust the folder and whether to enable Remote Control.");
        Console.WriteLine("Then open the Claude app on your phone, go to Code and pick \"" + sessionName + "\".");
        if (noStart) Console.WriteLine("Not started. Open " + Path.Combine(folder, CmdName) + " when you are ready.");
        else if (ServerCount() > 0) Console.WriteLine("Remote Control is already running, so a second one was not started.");
        else if (Ask("Start it now?", true))
        {
            var p = new ProcessStartInfo(Path.Combine(folder, CmdName));
            p.UseShellExecute = true;
            p.WorkingDirectory = folder;
            Process.Start(p);
        }
        Console.WriteLine();
        Console.WriteLine("Done. To undo everything: RemoteSetup.exe --uninstall --folder \"" + folder + "\"");
        return 0;
    }

    // The sign-in itself happens in Claude Code and the browser. This program never sees a password or token.
    static bool SignIn()
    {
        if (SignedIn()) { Console.WriteLine("Already signed in with a claude.ai account."); return true; }
        Console.WriteLine("Remote Control needs a claude.ai account with a paid plan. API keys do not work.");
        if (!Ask("Open the official sign-in page in your browser?", true)) return false;
        Attached("cmd.exe", "/d /c claude auth login --claudeai");
        if (SignedIn()) { Console.WriteLine("Signed in."); return true; }
        Console.WriteLine("The sign-in did not finish. Run this again to retry.");
        return false;
    }

    static void Create(Dictionary<string, string> state, string name, byte[] content)
    {
        string path = Path.Combine(folder, name);
        if (File.Exists(path)) { Console.WriteLine("Kept existing " + path); return; }
        File.WriteAllBytes(path, content);
        state["file." + name] = Hash(content);
        Console.WriteLine("Created " + path);
    }

    static void Sleep(Dictionary<string, string> state)
    {
        long standby = AcValue("STANDBYIDLE"), hibernate = AcValue("HIBERNATEIDLE");
        if (standby < 0 || hibernate < 0) { Console.WriteLine("Could not read the power settings, so nothing was changed."); return; }
        Console.WriteLine("When plugged in: sleep " + Minutes(standby) + ", hibernate " + Minutes(hibernate) + ".");
        if (standby == 0 && hibernate == 0) { Console.WriteLine("The PC already stays awake. Nothing to change."); return; }
        Console.WriteLine("Your phone cannot reach the PC while it sleeps.");
        if (!Ask("Turn both off while plugged in? Battery settings stay as they are.", false)) return;
        string scheme = Scheme();
        state["sleep.scheme"] = scheme;
        state["sleep.standby"] = standby.ToString();
        state["sleep.hibernate"] = hibernate.ToString();
        SaveState(state);
        SetAc(scheme, 0, 0);
        Console.WriteLine(AcValue("STANDBYIDLE") == 0 && AcValue("HIBERNATEIDLE") == 0
            ? "Done. Uninstall restores the old values." : "Windows did not accept the change.");
    }

    // ------------------------------------------------------------ uninstall

    static int Uninstall()
    {
        if (folder == null) folder = @"C:\Claude";
        string cmd = Path.Combine(folder, CmdName);
        if (!Directory.Exists(folder)) throw new Exception(folder + " does not exist. Use --folder to point to the right one.");
        if (!Ask("Remove the shortcuts and setup files for " + folder + "? Your work is kept.", false)) return 1;

        foreach (string dir in new[] { desktopDir, startupDir })
        {
            string link = Path.Combine(dir, ShortcutName);
            if (!File.Exists(link)) continue;
            if (SamePath(ShortcutTarget(link), cmd)) { File.Delete(link); Console.WriteLine("Removed " + link); }
            else Console.WriteLine("Kept " + link + " (it points somewhere else)");
        }

        Dictionary<string, string> state = LoadState();
        foreach (string name in new[] { CmdName, "CLAUDE.md", IconName })
        {
            string path = Path.Combine(folder, name);
            if (!File.Exists(path)) continue;
            string hash;
            if (state.TryGetValue("file." + name, out hash) && hash == Hash(File.ReadAllBytes(path)))
            {
                File.Delete(path);
                Console.WriteLine("Removed " + path);
            }
            else Console.WriteLine("Kept " + path + " (changed, or not created by this program)");
        }

        WindowStyle.Remove(state);

        long standby, hibernate;
        if (state.ContainsKey("sleep.scheme") && long.TryParse(state["sleep.standby"], out standby) && long.TryParse(state["sleep.hibernate"], out hibernate)
            && Regex.IsMatch(state["sleep.scheme"], "^[0-9a-fA-F-]{36}$")
            && Ask("Restore the old sleep settings (sleep " + Minutes(standby) + ", hibernate " + Minutes(hibernate) + ")?", true))
            SetAc(state["sleep.scheme"], standby, hibernate);

        File.Delete(Path.Combine(folder, StateName));
        Console.WriteLine("Done. Your files in " + folder + " and your Claude sign-in were not touched.");
        Console.WriteLine("If a Remote Control window is still open, close it. To sign out: claude auth logout");
        return 0;
    }

    // ---------------------------------------------------------------- check

    static int Check()
    {
        if (folder == null) folder = @"C:\Claude";
        string version = ClaudeVersion();
        int servers = ServerCount();
        List<string> blockers = Blockers();
        Console.WriteLine("Claude Code:       " + (version ?? "not installed"));
        Console.WriteLine("Signed in:         " + (version != null && SignedIn() ? "yes, claude.ai" : "no"));
        Console.WriteLine("Blocking settings: " + (blockers.Count == 0 ? "none" : string.Join(", ", blockers.ToArray())));
        Console.WriteLine("Setup folder:      " + folder + (File.Exists(Path.Combine(folder, CmdName)) ? "" : " (not set up)"));
        Console.WriteLine("Desktop shortcut:  " + (File.Exists(Path.Combine(desktopDir, ShortcutName)) ? "yes" : "no"));
        Console.WriteLine("Starts with Windows: " + (File.Exists(Path.Combine(startupDir, ShortcutName)) ? "yes" : "no"));
        Console.WriteLine("Remote Control:    " + (servers > 0 ? "running" : "not running"));
        return servers > 0 ? 0 : 2;
    }

    // -------------------------------------------------------------- helpers

    static void Step(string number, string title)
    {
        Console.WriteLine();
        Console.WriteLine("[" + number + "] " + title);
    }

    static bool Ask(string question, bool yesByDefault)
    {
        Console.Write(question + (yesByDefault ? " [Y/n] " : " [y/N] "));
        string answer = Console.ReadLine();
        if (Console.IsInputRedirected) Console.WriteLine(answer);
        if (answer == null) return false;
        answer = answer.Trim().ToLowerInvariant();
        return answer.Length == 0 ? yesByDefault : answer == "y" || answer == "yes";
    }

    static string CleanFolder(string path)
    {
        if (!Path.IsPathRooted(path)) throw new Exception("Use a full path, for example C:\\Claude.");
        string full = Path.GetFullPath(path).TrimEnd('\\');
        if (full.Length < 4) throw new Exception("Use a folder, not a whole drive.");
        if (full.IndexOfAny(new[] { '%', '!', '^', '&' }) >= 0) throw new Exception("The folder name cannot contain % ! ^ or &.");
        string home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        string windows = Environment.GetFolderPath(Environment.SpecialFolder.Windows);
        if (SamePath(full, home) || SamePath(full, windows) || full.StartsWith(windows + "\\", StringComparison.OrdinalIgnoreCase))
            throw new Exception("Use a separate folder, not your home folder or Windows.");
        return full;
    }

    static bool SamePath(string a, string b)
    {
        return string.Equals(a, b, StringComparison.OrdinalIgnoreCase);
    }

    // Children start in System32, so a file named claude.exe next to this program is never picked up by accident.
    static ProcessStartInfo Info(string file, string arguments)
    {
        var p = new ProcessStartInfo(file, arguments);
        p.UseShellExecute = false;
        p.WorkingDirectory = Environment.SystemDirectory;
        return p;
    }

    static int Attached(string file, string arguments)
    {
        using (Process p = Process.Start(Info(file, arguments))) { p.WaitForExit(); return p.ExitCode; }
    }

    static string Capture(string file, string arguments)
    {
        ProcessStartInfo info = Info(file, arguments);
        info.RedirectStandardInput = true;
        info.RedirectStandardOutput = true;
        info.RedirectStandardError = true;
        info.CreateNoWindow = true;
        using (Process p = Process.Start(info))
        {
            p.StandardInput.Close();
            p.ErrorDataReceived += delegate { };
            p.BeginErrorReadLine();
            string text = p.StandardOutput.ReadToEnd();
            p.WaitForExit();
            return text;
        }
    }

    static string ClaudeVersion()
    {
        Match m = Regex.Match(Capture("cmd.exe", "/d /c claude --version"), @"\d+\.\d+\.\d+");
        return m.Success ? m.Value : null;
    }

    // Only two fields are read. The rest of the answer, such as the e-mail address, is dropped and never shown.
    static bool SignedIn()
    {
        string json = Capture("cmd.exe", "/d /c claude auth status --json");
        return Regex.IsMatch(json, "\"loggedIn\"\\s*:\\s*true") && Regex.IsMatch(json, "\"authMethod\"\\s*:\\s*\"claude\\.ai\"");
    }

    static List<string> Blockers()
    {
        var found = new List<string>();
        foreach (string name in new[] { "ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN", "ANTHROPIC_BASE_URL", "CLAUDE_CODE_OAUTH_TOKEN",
            "CLAUDE_CODE_USE_BEDROCK", "CLAUDE_CODE_USE_VERTEX", "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC", "CLAUDE_CODE_DISABLE_FEATURE_FLAGS" })
        {
            foreach (EnvironmentVariableTarget where in new[] { EnvironmentVariableTarget.User, EnvironmentVariableTarget.Machine })
            {
                string value = Environment.GetEnvironmentVariable(name, where);
                if (string.IsNullOrEmpty(value)) continue;
                Uri uri;
                if (name == "ANTHROPIC_BASE_URL" && Uri.TryCreate(value, UriKind.Absolute, out uri) && uri.Host == "api.anthropic.com") continue;
                found.Add(name + " (" + where + ")");
            }
        }
        return found;
    }

    static int ServerCount()
    {
        int count = 0;
        using (var search = new ManagementObjectSearcher("SELECT CommandLine FROM Win32_Process WHERE Name='claude.exe' OR Name='node.exe'"))
            foreach (ManagementObject p in search.Get())
                if (Regex.IsMatch((p["CommandLine"] as string) ?? "", "claude[^ ]*\"? +remote-control( |$)", RegexOptions.IgnoreCase)) count++;
        return count;
    }

    static byte[] Resource(string name)
    {
        using (Stream s = Assembly.GetExecutingAssembly().GetManifestResourceStream(name))
        using (var m = new MemoryStream()) { s.CopyTo(m); return m.ToArray(); }
    }

    static string CmdText()
    {
        string text = Encoding.ASCII.GetString(Resource(CmdName)).Replace("{{NAME}}", sessionName);
        return text.Replace("\r\n", "\n").Replace("\n", "\r\n");
    }

    static byte[] MakeIcon()
    {
        try
        {
            byte[] made = IconMaker.FromInstalledClaude();
            if (made != null) return made;
        }
        catch (Exception) { } // Cosmetic only: any problem falls back to the bundled icon.
        return Resource("app.ico");
    }

    static void MakeShortcut(string dir)
    {
        string link = Path.Combine(dir, ShortcutName), target = Path.Combine(folder, CmdName);
        if (File.Exists(link)) { Console.WriteLine("Kept existing " + link); return; }
        dynamic shortcut = Shell().CreateShortcut(link);
        shortcut.TargetPath = target;
        shortcut.WorkingDirectory = folder;
        shortcut.WindowStyle = 7; // minimized
        shortcut.Description = "Start Claude Code Remote Control";
        shortcut.IconLocation = Path.Combine(folder, IconName) + ",0";
        shortcut.Save();
        Console.WriteLine("Created " + link);
    }

    static string ShortcutTarget(string link) { return (string)Shell().CreateShortcut(link).TargetPath; }

    static dynamic Shell() { return Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell")); }

    static string Scheme() { return Regex.Match(Capture("powercfg.exe", "/getactivescheme"), "[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}").Value; }

    // powercfg output is translated, but the last two hex numbers are always the plugged-in and battery values.
    static long AcValue(string setting)
    {
        MatchCollection hex = Regex.Matches(Capture("powercfg.exe", "/qh SCHEME_CURRENT SUB_SLEEP " + setting), "0x([0-9a-fA-F]{8})");
        return hex.Count < 2 ? -1 : Convert.ToInt64(hex[hex.Count - 2].Groups[1].Value, 16);
    }

    static void SetAc(string scheme, long standby, long hibernate)
    {
        Capture("powercfg.exe", "/setacvalueindex " + scheme + " SUB_SLEEP STANDBYIDLE " + standby);
        Capture("powercfg.exe", "/setacvalueindex " + scheme + " SUB_SLEEP HIBERNATEIDLE " + hibernate);
        if (SamePath(scheme, Scheme())) Capture("powercfg.exe", "/setactive " + scheme);
    }

    static string Minutes(long seconds) { return seconds == 0 ? "never" : "after " + (seconds / 60) + " min"; }

    static string Hash(byte[] data)
    {
        using (var sha = System.Security.Cryptography.SHA256.Create()) return BitConverter.ToString(sha.ComputeHash(data)).Replace("-", "");
    }

    static Dictionary<string, string> LoadState()
    {
        var state = new Dictionary<string, string>();
        string path = Path.Combine(folder, StateName);
        if (File.Exists(path))
            foreach (string line in File.ReadAllLines(path))
            {
                int eq = line.IndexOf('=');
                if (eq > 0) state[line.Substring(0, eq)] = line.Substring(eq + 1);
            }
        return state;
    }

    static void SaveState(Dictionary<string, string> state)
    {
        var lines = new List<string>();
        foreach (KeyValuePair<string, string> s in state) lines.Add(s.Key + "=" + s.Value);
        File.WriteAllLines(Path.Combine(folder, StateName), lines.ToArray());
    }
}

// Font and colors for the window that the "Claude Remote Control" shortcuts open. Other consoles are not affected.
static class WindowStyle
{
    public const string FontFile = "NewsreaderTerminal-Regular.ttf";
    const string FontName = "Newsreader Terminal";
    const string FontValue = FontName + " (TrueType)";
    const string FontsKey = @"Software\Microsoft\Windows NT\CurrentVersion\Fonts";
    const string ConsoleKey = @"Console\Claude Remote Control"; // Windows looks this up by the shortcut's name
    const int Orange = 217 | 119 << 8 | 87 << 16;

    [DllImport("gdi32.dll", CharSet = CharSet.Unicode)] static extern int AddFontResourceW(string file);
    [DllImport("gdi32.dll", CharSet = CharSet.Unicode)] static extern bool RemoveFontResourceW(string file);
    [DllImport("user32.dll")] static extern IntPtr SendMessageTimeout(IntPtr window, uint message, IntPtr w, IntPtr l, uint flags, uint timeout, out IntPtr result);

    static string FontPath
    {
        get { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"Microsoft\Windows\Fonts\" + FontFile); }
    }

    public static void Apply(Dictionary<string, string> state, byte[] font)
    {
        using (RegistryKey fonts = Registry.CurrentUser.CreateSubKey(FontsKey))
        {
            if (fonts.GetValue(FontValue) != null || File.Exists(FontPath)) Console.WriteLine("Kept the installed " + FontName + " font");
            else
            {
                Directory.CreateDirectory(Path.GetDirectoryName(FontPath));
                File.WriteAllBytes(FontPath, font);
                fonts.SetValue(FontValue, FontPath);
                AddFontResourceW(FontPath);
                FontsChanged();
                state["style.font"] = "1";
                Console.WriteLine("Installed the " + FontName + " font for your user account");
            }
        }
        using (RegistryKey old = Registry.CurrentUser.OpenSubKey(ConsoleKey))
            if (old != null) { Console.WriteLine("Kept the existing window settings"); return; }
        using (RegistryKey window = Registry.CurrentUser.CreateSubKey(ConsoleKey))
        {
            window.SetValue("FaceName", FontName);
            window.SetValue("FontFamily", 0x16, RegistryValueKind.DWord);
            window.SetValue("FontWeight", 400, RegistryValueKind.DWord);
            window.SetValue("FontSize", 18 << 16, RegistryValueKind.DWord);
            window.SetValue("ColorTable03", Orange, RegistryValueKind.DWord); // Claude Code prints "Connected" in color 3
        }
        state["style.window"] = "1";
        Console.WriteLine("Set the window font and color. They show when you start from a shortcut.");
    }

    public static void Remove(Dictionary<string, string> state)
    {
        if (state.ContainsKey("style.window"))
        {
            Registry.CurrentUser.DeleteSubKeyTree(ConsoleKey, false);
            Console.WriteLine("Removed the window font and color");
        }
        if (!state.ContainsKey("style.font")) return;
        using (RegistryKey fonts = Registry.CurrentUser.CreateSubKey(FontsKey)) fonts.DeleteValue(FontValue, false);
        RemoveFontResourceW(FontPath);
        FontsChanged();
        try { File.Delete(FontPath); Console.WriteLine("Removed the " + FontName + " font"); }
        catch (Exception) { Console.WriteLine("The font is still in use. After a restart you can delete " + FontPath); }
    }

    static void FontsChanged()
    {
        IntPtr result;
        SendMessageTimeout((IntPtr)0xffff, 0x1D, IntPtr.Zero, IntPtr.Zero, 2, 1000, out result);
    }
}

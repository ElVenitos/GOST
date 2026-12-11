using System;
using System.Collections;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Text;
using System.Web.Script.Serialization;
using System.Runtime.InteropServices;

namespace GostApp
{
    public class BuildResult
    {
        public bool Ok;
        public string Docx = "";
        public string Pdf = "";
        public string Log = "";
        public List<string> Warnings = new List<string>();
        public int ExitCode;
        public string Stdout = "";
    }

    public static class GostCore
    {
        public static string Version
        {
            get
            {
                System.Reflection.Assembly a = System.Reflection.Assembly.GetExecutingAssembly();
                System.Version v = a.GetName().Version;
                return (v == null) ? "1.0.0" : v.ToString(3);
            }
        }

        public static string RootDir
        {
            get
            {
                string baseDir = AppDomain.CurrentDomain.BaseDirectory;
                return baseDir.TrimEnd('\\', '/');
            }
        }
        public static string InternalDir { get { return Path.Combine(RootDir, "internal"); } }
        public static string SettingsPath { get { return Path.Combine(RootDir, "gost-settings.json"); } }
        public static string ProfilesPath { get { return Path.Combine(RootDir, "gost-profiles.json"); } }
        public static string BuildScript { get { return Path.Combine(InternalDir, "build_gost.ps1"); } }
        public static string LogPath { get { return Path.Combine(InternalDir, "last_run.log"); } }

        // ---------- JSON helpers ----------

        static readonly JavaScriptSerializer Js = new JavaScriptSerializer();

        public static string Quote(string s)
        {
            if (s == null) return "null";
            StringBuilder sb = new StringBuilder(s.Length + 2);
            sb.Append('"');
            foreach (char c in s)
            {
                switch (c)
                {
                    case '"': sb.Append("\\\""); break;
                    case '\\': sb.Append("\\\\"); break;
                    case '\b': sb.Append("\\b"); break;
                    case '\f': sb.Append("\\f"); break;
                    case '\n': sb.Append("\\n"); break;
                    case '\r': sb.Append("\\r"); break;
                    case '\t': sb.Append("\\t"); break;
                    default:
                        if (c < 32) sb.Append("\\u").Append(((int)c).ToString("x4"));
                        else sb.Append(c);
                        break;
                }
            }
            sb.Append('"');
            return sb.ToString();
        }

        public static string PrettyJson(object o)
        {
            StringBuilder sb = new StringBuilder();
            WriteJson(sb, o, 0);
            return sb.ToString();
        }

        static void WriteJson(StringBuilder sb, object o, int indent)
        {
            string pad = new string(' ', indent * 2);
            string padIn = new string(' ', (indent + 1) * 2);
            if (o == null) { sb.Append("null"); return; }
            if (o is bool) { sb.Append(((bool)o) ? "true" : "false"); return; }
            if (o is string) { sb.Append(Quote((string)o)); return; }
            if (o is IDictionary)
            {
                IDictionary d = (IDictionary)o;
                if (d.Count == 0) { sb.Append("{}"); return; }
                sb.Append("{\n");
                bool first = true;
                foreach (DictionaryEntry e in d)
                {
                    if (!first) sb.Append(",\n");
                    first = false;
                    sb.Append(padIn).Append(Quote(Convert.ToString(e.Key))).Append(": ");
                    WriteJson(sb, e.Value, indent + 1);
                }
                sb.Append("\n").Append(pad).Append("}");
                return;
            }
            if (o is IEnumerable)
            {
                bool first = true;
                sb.Append('[');
                foreach (object item in (IEnumerable)o)
                {
                    if (!first) sb.Append(',');
                    first = false;
                    sb.Append('\n').Append(padIn);
                    WriteJson(sb, item, indent + 1);
                }
                if (first) { sb.Append(']'); return; }
                sb.Append('\n').Append(pad).Append(']');
                return;
            }
            if (o is IFormattable)
            {
                sb.Append(((IFormattable)o).ToString(null, CultureInfo.InvariantCulture));
                return;
            }
            sb.Append(Quote(o.ToString()));
        }

        public static Dictionary<string, object> ReadJsonDict(string path)
        {
            string text = File.ReadAllText(path, Encoding.UTF8);
            object o = Js.Deserialize<object>(text);
            if (o is Dictionary<string, object>) return (Dictionary<string, object>)o;
            throw new InvalidDataException("JSON root is not an object: " + path);
        }

        public static void WriteJsonFile(string path, object o)
        {
            File.WriteAllText(path, PrettyJson(o), new UTF8Encoding(false));
        }

        // ---------- settings / profiles ----------

        public static Dictionary<string, object> LoadSettings()
        {
            return ReadJsonDict(SettingsPath);
        }

        public static Dictionary<string, object> LoadTitlepage(Dictionary<string, object> settings)
        {
            object tp;
            if (settings != null && settings.TryGetValue("titlepage", out tp) && tp is Dictionary<string, object>)
                return (Dictionary<string, object>)tp;
            return new Dictionary<string, object>();
        }

        public static Dictionary<string, object> LoadProfiles()
        {
            if (!File.Exists(ProfilesPath))
                return new Dictionary<string, object>();
            try { return ReadJsonDict(ProfilesPath); }
            catch { return new Dictionary<string, object>(); }
        }

        public static List<string> ProfileNames(Dictionary<string, object> profiles)
        {
            List<string> names = new List<string>();
            object list;
            if (profiles != null && profiles.TryGetValue("profiles", out list) && list is IEnumerable)
            {
                foreach (object p in (IEnumerable)list)
                {
                    Dictionary<string, object> d = p as Dictionary<string, object>;
                    if (d != null)
                    {
                        object n;
                        if (d.TryGetValue("name", out n) && n != null) names.Add(Convert.ToString(n));
                    }
                }
            }
            return names;
        }

        public static Dictionary<string, object> FindProfile(Dictionary<string, object> profiles, string name)
        {
            object list;
            if (profiles != null && profiles.TryGetValue("profiles", out list) && list is IEnumerable)
            {
                foreach (object p in (IEnumerable)list)
                {
                    Dictionary<string, object> d = p as Dictionary<string, object>;
                    if (d != null)
                    {
                        object n;
                        if (d.TryGetValue("name", out n) && string.Equals(Convert.ToString(n), name, StringComparison.Ordinal))
                            return d;
                    }
                }
            }
            return null;
        }

        // Materialize a profile's fields into gost-settings.json titlepage and mark it active.
        public static void ApplyProfile(string name)
        {
            Dictionary<string, object> profiles = LoadProfiles();
            Dictionary<string, object> prof = FindProfile(profiles, name);
            if (prof == null) throw new ArgumentException("Profile not found: " + name);
            Dictionary<string, object> settings = LoadSettings();
            Dictionary<string, object> tp = LoadTitlepage(settings);
            foreach (KeyValuePair<string, object> e in prof)
            {
                string k = e.Key;
                if (k == "name") continue;
                tp[k] = e.Value;
            }
            settings["titlepage"] = tp;
            WriteJsonFile(SettingsPath, settings);
            profiles["active"] = name;
            WriteJsonFile(ProfilesPath, profiles);
        }

        // Save current titlepage fields from the editor under a profile name (create or overwrite).
        public static void SaveProfile(string name, Dictionary<string, object> fields)
        {
            Dictionary<string, object> profiles = LoadProfiles();
            // JavaScriptSerializer отдаёт массивы как Object[], а не List<object>,
            // поэтому переносим существующие профили в новый список через IList.
            object list;
            List<object> arr = new List<object>();
            if (profiles.TryGetValue("profiles", out list) && list is IList)
                foreach (object o in (IList)list) arr.Add(o);
            Dictionary<string, object> existing = FindProfile(profiles, name);
            Dictionary<string, object> entry = existing ?? new Dictionary<string, object>();
            entry["name"] = name;
            foreach (KeyValuePair<string, object> e in fields) entry[e.Key] = e.Value;
            if (existing == null) arr.Add(entry);
            profiles["profiles"] = arr;
            profiles["active"] = name;
            WriteJsonFile(ProfilesPath, profiles);
        }

        // Delete a profile by name. Returns false if the profile does not exist.
        public static bool DeleteProfile(string name)
        {
            Dictionary<string, object> p = LoadProfiles();
            Dictionary<string, object> prof = FindProfile(p, name);
            if (prof == null) return false;
            // массив приходит как Object[] (фиксированный размер): пересобираем список без него
            object list;
            List<object> arr = new List<object>();
            bool removed = false;
            if (p.TryGetValue("profiles", out list) && list is IList)
                foreach (object o in (IList)list)
                {
                    if (!removed && ReferenceEquals(o, prof)) { removed = true; continue; }
                    arr.Add(o);
                }
            p["profiles"] = arr;
            object act;
            if (p.TryGetValue("active", out act) && string.Equals(Convert.ToString(act), name, StringComparison.Ordinal))
                p["active"] = "";
            WriteJsonFile(ProfilesPath, p);
            return true;
        }

        // ---------- build ----------

        static string QuoteArg(string s)
        {
            if (string.IsNullOrEmpty(s)) return "\"\"";
            StringBuilder sb = new StringBuilder("\"");
            int slashes = 0;
            foreach (char c in s)
            {
                if (c == '\\') { slashes++; continue; }
                if (c == '"')
                {
                    sb.Append('\\', slashes * 2 + 1).Append('"');
                    slashes = 0;
                }
                else
                {
                    if (slashes > 0) { sb.Append('\\', slashes); slashes = 0; }
                    sb.Append(c);
                }
            }
            if (slashes > 0) sb.Append('\\', slashes * 2);
            sb.Append('"');
            return sb.ToString();
        }

        public static BuildResult RunBuild(string inputFile, bool fromClipboard, bool noPdf, bool echo, bool noTitlepage)
        {
            string resultJson = Path.Combine(Path.GetTempPath(), "gost_result_" + Guid.NewGuid().ToString("N") + ".json");
            StringBuilder args = new StringBuilder();
            args.Append("-NoProfile -ExecutionPolicy Bypass -File ").Append(QuoteArg(BuildScript)).Append(' ');
            if (fromClipboard) args.Append("-FromClipboard ");
            else if (!string.IsNullOrEmpty(inputFile)) args.Append("-InputFile ").Append(QuoteArg(inputFile)).Append(' ');
            if (noPdf) args.Append("-NoPdf ");
            if (noTitlepage) args.Append("-NoTitlepage ");
            args.Append("-ResultJson ").Append(QuoteArg(resultJson));

            BuildResult r = RunPs(args.ToString(), echo);
            try
            {
                if (File.Exists(resultJson))
                {
                    Dictionary<string, object> d = ReadJsonDict(resultJson);
                    object ok;
                    if (d.TryGetValue("ok", out ok)) r.Ok = ok is bool && (bool)ok;
                    object v;
                    if (d.TryGetValue("docx", out v) && v != null) r.Docx = Convert.ToString(v);
                    if (d.TryGetValue("pdf", out v) && v != null) r.Pdf = Convert.ToString(v);
                    if (d.TryGetValue("log", out v) && v != null) r.Log = Convert.ToString(v);
                    object w;
                    if (d.TryGetValue("warnings", out w) && w is IEnumerable)
                        foreach (object item in (IEnumerable)w) r.Warnings.Add(Convert.ToString(item));
                }
                else if (r.ExitCode == 0)
                {
                    r.Ok = true; // engine too old to write result json; trust exit code
                }
            }
            catch (Exception ex)
            {
                r.Warnings.Add("cannot parse result json: " + ex.Message);
            }
            finally
            {
                try { if (File.Exists(resultJson)) File.Delete(resultJson); } catch { }
            }
            return r;
        }

        static BuildResult RunPs(string psArgs, bool echo)
        {
            BuildResult r = new BuildResult();
            using (Process p = new Process())
            {
                p.StartInfo.FileName = "powershell.exe";
                p.StartInfo.Arguments = psArgs;
                p.StartInfo.UseShellExecute = false;
                p.StartInfo.CreateNoWindow = true;
                p.StartInfo.RedirectStandardOutput = true;
                p.StartInfo.RedirectStandardError = true;
                StringBuilder outBuf = new StringBuilder();
                StringBuilder errBuf = new StringBuilder();
                p.OutputDataReceived += delegate(object s, DataReceivedEventArgs e) { if (e.Data != null) { outBuf.AppendLine(e.Data); if (echo) Console.Out.WriteLine(e.Data); } };
                p.ErrorDataReceived += delegate(object s, DataReceivedEventArgs e) { if (e.Data != null) errBuf.AppendLine(e.Data); };
                p.Start();
                p.BeginOutputReadLine();
                p.BeginErrorReadLine();
                p.WaitForExit();
                r.ExitCode = p.ExitCode;
                r.Stdout = outBuf.ToString();
                string err = errBuf.ToString();
                if (err.Length > 0 && r.ExitCode != 0) r.Warnings.Add("stderr: " + err.Trim());
            }
            return r;
        }

        // ---------- doctor ----------

        public static List<KeyValuePair<string, string>> Doctor()
        {
            List<KeyValuePair<string, string>> checks = new List<KeyValuePair<string, string>>();
            Action<string, bool, string> add = (name, ok, detail) =>
                checks.Add(new KeyValuePair<string, string>(name + (ok ? " | OK" : " | FAIL"), detail));

            string pandoc = Path.Combine(InternalDir, "bin", "pandoc.exe");
            add("pandoc (bundled)", File.Exists(pandoc), pandoc);
            string py = Path.Combine(InternalDir, "python", "python.exe");
            add("python (bundled)", File.Exists(py), py);
            add("template", File.Exists(Path.Combine(InternalDir, "gost-template.docx")), "gost-template.docx");
            add("lua filter", File.Exists(Path.Combine(InternalDir, "gost-clean.lua")), "gost-clean.lua");
            add("openxml template", File.Exists(Path.Combine(InternalDir, "gost.openxml")), "gost.openxml");
            add("titlepage skeleton", File.Exists(Path.Combine(InternalDir, "titlepage-skeleton.xml")), "titlepage-skeleton.xml");
            add("emblem", File.Exists(Path.Combine(InternalDir, "emblem.png")), "emblem.png");
            bool settingsOk = true; string settingsDetail = "gost-settings.json";
            try
            {
                Dictionary<string, object> s = LoadSettings();
                object toc;
                if (!s.TryGetValue("toc_title", out toc) || string.IsNullOrWhiteSpace(Convert.ToString(toc)))
                { settingsOk = false; settingsDetail += ": toc_title missing"; }
            }
            catch (Exception ex) { settingsOk = false; settingsDetail += ": " + ex.Message; }
            add("settings parse", settingsOk, settingsDetail);
            bool profilesOk = true; string profilesDetail = "gost-profiles.json";
            try { if (File.Exists(ProfilesPath)) LoadProfiles(); }
            catch (Exception ex) { profilesOk = false; profilesDetail += ": " + ex.Message; }
            add("profiles parse", profilesOk, profilesDetail);

            string word = "not found";
            bool wordOk = false;
            try
            {
                Type t = Type.GetTypeFromProgID("Word.Application");
                if (t != null)
                {
                    object w = Activator.CreateInstance(t);
                    if (w != null)
                    {
                        wordOk = true;
                        try
                        {
                            object ver = t.InvokeMember("Version", System.Reflection.BindingFlags.GetProperty, null, w, null);
                            word = "Word " + ver;
                        }
                        catch { word = "Word (COM ok)"; }
                        try { t.InvokeMember("Quit", System.Reflection.BindingFlags.InvokeMethod, null, w, null); } catch { }
                        Marshal.FinalReleaseComObject(w);
                    }
                }
            }
            catch (Exception ex) { word = "COM error: " + ex.Message; }
            checks.Add(new KeyValuePair<string, string>("ms word (PDF) | " + (wordOk ? "OK" : "WARN"), word));
            return checks;
        }

        // ---------- CLI ----------

        [DllImport("kernel32.dll")]
        static extern bool AttachConsole(int dwProcessId);
        [DllImport("kernel32.dll")]
        static extern bool AllocConsole();
        const int ATTACH_PARENT_PROCESS = -1;

        // WinExe: консоли нет. Привязываемся к родительской (запуск из cmd/powershell),
        // иначе создаём свою и перенаправляем на неё stdout/stderr.
        static Encoding _origConsoleEncoding;

        static void AttachParentConsole()
        {
            try
            {
                _origConsoleEncoding = Console.OutputEncoding;
                if (!AttachConsole(ATTACH_PARENT_PROCESS)) AllocConsole();
                Console.SetOut(new StreamWriter(Console.OpenStandardOutput(), new UTF8Encoding(false)) { AutoFlush = true });
                Console.SetError(new StreamWriter(Console.OpenStandardError(), new UTF8Encoding(false)) { AutoFlush = true });
                Console.OutputEncoding = Encoding.UTF8;
            }
            catch { }
        }

        static void RestoreConsole()
        {
            try { if (_origConsoleEncoding != null) Console.OutputEncoding = _origConsoleEncoding; }
            catch { }
        }

        static void Usage()
        {
            Console.WriteLine("GOST.exe — генератор отчётов ГОСТ (Markdown -> DOCX/PDF).");
            Console.WriteLine();
            Console.WriteLine("Использование:");
            Console.WriteLine("  GOST.exe                              GUI (окно)");
            Console.WriteLine("  GOST.exe build --input <файл.md>      собрать из файла");
            Console.WriteLine("  GOST.exe build --clipboard            собрать из буфера обмена");
            Console.WriteLine("      [--no-pdf] [--no-titlepage] [--out <папка>] [--json]");
            Console.WriteLine("  GOST.exe settings show [--json]       показать настройки");
            Console.WriteLine("  GOST.exe settings set <ключ> <значение>  изменить настройку");
            Console.WriteLine("      ключи: toc_title, titlepage.work_title, titlepage.discipline, ...");
            Console.WriteLine("  GOST.exe settings profiles [--json]   список профилей");
            Console.WriteLine("  GOST.exe settings use <имя>           применить профиль");
            Console.WriteLine("  GOST.exe settings delete <имя>        удалить профиль");
            Console.WriteLine("  GOST.exe doctor [--json]              проверка окружения");
            Console.WriteLine("  GOST.exe version                      версия");
            Console.WriteLine();
            Console.WriteLine("Коды выхода: 0 — успех, 1 — ошибка сборки, 2 — ошибка аргументов/окружения.");
        }

        public static int CliMain(string[] args)
        {
            AttachParentConsole();
            try { return CliMainCore(args); }
            catch (Exception ex)
            {
                Console.Error.WriteLine("ERROR: " + ex.Message);
                return 2;
            }
            finally { RestoreConsole(); }
        }

        static int CliMainCore(string[] args)
        {
            if (args.Length == 0) { RunGui(); return 0; }
            string cmd = args[0].ToLowerInvariant();
            switch (cmd)
            {
                case "build": return CliBuild(args);
                case "settings": return CliSettings(args);
                case "doctor": return CliDoctor(args);
                case "version": case "--version": case "-v":
                    Console.WriteLine("GOST " + Version); return 0;
                case "help": case "--help": case "-h": case "?":
                    Usage(); return 0;
                default:
                    Console.Error.WriteLine("Неизвестная команда: " + args[0]);
                    Usage();
                    return 2;
            }
        }

        static int CliBuild(string[] args)
        {
            string input = "";
            bool clipboard = false, noPdf = false, json = false, noTitlepage = false;
            string outDir = "";
            for (int i = 1; i < args.Length; i++)
            {
                switch (args[i].ToLowerInvariant())
                {
                    case "--input": if (++i >= args.Length) { Console.Error.WriteLine("--input требует путь"); return 2; } input = args[i]; break;
                    case "--clipboard": clipboard = true; break;
                    case "--no-pdf": noPdf = true; break;
                    case "--no-titlepage": noTitlepage = true; break;
                    case "--out": if (++i >= args.Length) { Console.Error.WriteLine("--out требует папку"); return 2; } outDir = args[i]; break;
                    case "--json": json = true; break;
                    default: Console.Error.WriteLine("Неизвестный флаг build: " + args[i]); return 2;
                }
            }
            if (!clipboard && string.IsNullOrEmpty(input))
            {
                Console.Error.WriteLine("Укажите --input <файл.md> или --clipboard");
                return 2;
            }
            BuildResult r = RunBuild(input, clipboard, noPdf, !json, noTitlepage);
            string finalDocx = r.Docx, finalPdf = r.Pdf;
            if (!string.IsNullOrEmpty(outDir))
            {
                try
                {
                    Directory.CreateDirectory(outDir);
                    string outFull = Path.GetFullPath(outDir);
                    if (r.Ok && !string.IsNullOrEmpty(r.Docx) && File.Exists(r.Docx))
                    {
                        string dst = Path.Combine(outFull, Path.GetFileName(r.Docx));
                        if (!string.Equals(Path.GetFullPath(r.Docx), dst, StringComparison.OrdinalIgnoreCase))
                        { File.Copy(r.Docx, dst, true); finalDocx = dst; }
                    }
                    if (!string.IsNullOrEmpty(r.Pdf) && File.Exists(r.Pdf))
                    {
                        string dst = Path.Combine(outFull, Path.GetFileName(r.Pdf));
                        if (!string.Equals(Path.GetFullPath(r.Pdf), dst, StringComparison.OrdinalIgnoreCase))
                        { File.Copy(r.Pdf, dst, true); finalPdf = dst; }
                    }
                }
                catch (Exception ex) { r.Warnings.Add("--out copy failed: " + ex.Message); }
            }
            if (json)
            {
                Dictionary<string, object> o = new Dictionary<string, object>();
                o["ok"] = r.Ok;
                o["docx"] = finalDocx;
                o["pdf"] = finalPdf;
                o["pdf_requested"] = !noPdf;
                o["warnings"] = r.Warnings;
                o["log"] = r.Log;
                Console.WriteLine(PrettyJson(o));
            }
            else
            {
                if (r.Ok)
                {
                    Console.WriteLine("Готово: " + finalDocx);
                    if (!string.IsNullOrEmpty(finalPdf)) Console.WriteLine("PDF: " + finalPdf);
                    foreach (string w in r.Warnings) Console.WriteLine("WARNING: " + w);
                }
                else
                {
                    Console.Error.WriteLine("Сборка не удалась. Журнал: " + r.Log);
                    foreach (string w in r.Warnings) Console.Error.WriteLine("WARNING: " + w);
                }
            }
            return r.Ok ? 0 : 1;
        }

        static bool HasArg(string[] args, string flag)
        {
            foreach (string a in args)
                if (string.Equals(a, flag, StringComparison.OrdinalIgnoreCase)) return true;
            return false;
        }

        static object CoerceValue(string val)
        {
            if (val == null) return null;
            string t = val.Trim();
            if (string.Equals(t, "true", StringComparison.OrdinalIgnoreCase)) return true;
            if (string.Equals(t, "false", StringComparison.OrdinalIgnoreCase)) return false;
            return val;
        }

        static int CliSettings(string[] args)
        {
            if (args.Length < 2) { Console.Error.WriteLine("settings: show|set|profiles|use|delete"); return 2; }
            string sub = args[1].ToLowerInvariant();
            bool json = HasArg(args, "--json");
            if (sub == "show")
            {
                Console.WriteLine(PrettyJson(LoadSettings()));
                return 0;
            }
            if (sub == "set")
            {
                List<string> valParts = new List<string>();
                for (int i = 3; i < args.Length; i++)
                    if (!string.Equals(args[i], "--json", StringComparison.OrdinalIgnoreCase))
                        valParts.Add(args[i]);
                if (args.Length < 4 || valParts.Count == 0) { Console.Error.WriteLine("settings set <ключ> <значение>"); return 2; }
                string key = args[2];
                // значение может содержать пробелы: склеиваем все остальные аргументы
                string val = string.Join(" ", valParts.ToArray());
                object typedVal = CoerceValue(val);
                Dictionary<string, object> s = LoadSettings();
                if (key.IndexOf('.') >= 0)
                {
                    string[] parts = key.Split('.');
                    Dictionary<string, object> cur = s;
                    for (int i = 0; i < parts.Length - 1; i++)
                    {
                        object nx;
                        if (!cur.TryGetValue(parts[i], out nx) || !(nx is Dictionary<string, object>))
                        { nx = new Dictionary<string, object>(); cur[parts[i]] = nx; }
                        cur = (Dictionary<string, object>)nx;
                    }
                    cur[parts[parts.Length - 1]] = typedVal;
                }
                else s[key] = typedVal;
                WriteJsonFile(SettingsPath, s);
                Console.WriteLine("ОК: " + key + " = " + val);
                return 0;
            }
            if (sub == "profiles")
            {
                Dictionary<string, object> p = LoadProfiles();
                List<string> names = ProfileNames(p);
                object act;
                string active = (p != null && p.TryGetValue("active", out act) && act != null) ? Convert.ToString(act) : "";
                if (json)
                {
                    Dictionary<string, object> o = new Dictionary<string, object>();
                    o["active"] = active;
                    o["profiles"] = names;
                    Console.WriteLine(PrettyJson(o));
                }
                else
                {
                    foreach (string n in names) Console.WriteLine(n == active ? "* " + n : "  " + n);
                    if (names.Count == 0) Console.WriteLine("(профилей нет)");
                }
                return 0;
            }
            if (sub == "use")
            {
                if (args.Length < 3) { Console.Error.WriteLine("settings use <имя>"); return 2; }
                ApplyProfile(args[2]);
                Console.WriteLine("Профиль применён: " + args[2]);
                return 0;
            }
            if (sub == "delete")
            {
                if (args.Length < 3) { Console.Error.WriteLine("settings delete <имя>"); return 2; }
                string name = args[2];
                if (!DeleteProfile(name)) { Console.Error.WriteLine("Профиль не найден: " + name); return 2; }
                Console.WriteLine("Профиль удалён: " + name);
                return 0;
            }
            Console.Error.WriteLine("settings: show|set|profiles|use|delete");
            return 2;
        }

        static int CliDoctor(string[] args)
        {
            bool json = HasArg(args, "--json");
            List<KeyValuePair<string, string>> checks = Doctor();
            bool fail = false;
            foreach (KeyValuePair<string, string> c in checks)
                if (c.Key.EndsWith(" | FAIL")) fail = true;
            if (json)
            {
                List<object> arr = new List<object>();
                foreach (KeyValuePair<string, string> c in checks)
                {
                    Dictionary<string, object> o = new Dictionary<string, object>();
                    o["name"] = c.Key.Split('|')[0].Trim();
                    o["status"] = c.Key.Contains("FAIL") ? "fail" : (c.Key.Contains("WARN") ? "warn" : "ok");
                    o["detail"] = c.Value;
                    arr.Add(o);
                }
                Dictionary<string, object> root = new Dictionary<string, object>();
                root["ok"] = !fail;
                root["checks"] = arr;
                Console.WriteLine(PrettyJson(root));
            }
            else
            {
                foreach (KeyValuePair<string, string> c in checks)
                    Console.WriteLine(c.Key.PadRight(34) + c.Value);
                Console.WriteLine(fail ? "Итог: есть ошибки." : "Итог: окружение пригодно.");
            }
            return fail ? 1 : 0;
        }

        // ---------- GUI entry ----------

        public static void RunGui()
        {
            App app = new App();
            app.InitializeComponent();
            MainWindow w = new MainWindow();
            app.Run(w);
        }
    }
}
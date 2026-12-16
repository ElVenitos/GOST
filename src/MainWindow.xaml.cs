using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

namespace GostApp
{
    public partial class MainWindow : Window
    {
        class FieldDef
        {
            public string Key;
            public string Label;
            public bool Required;
        }

        static readonly FieldDef[] Fields = new FieldDef[]
        {
            new FieldDef { Key = "work_title",  Label = "Работа",                Required = true  },
            new FieldDef { Key = "discipline",  Label = "Дисциплина",            Required = true  },
            new FieldDef { Key = "teacher",     Label = "Преподаватель",         Required = true  },
            new FieldDef { Key = "student",     Label = "Студент",               Required = true  },
            new FieldDef { Key = "group",       Label = "Группа",                Required = true  },
            new FieldDef { Key = "institute",   Label = "Институт",              Required = false },
            new FieldDef { Key = "department",  Label = "Кафедра",               Required = false },
            new FieldDef { Key = "header1",     Label = "Шапка 1",               Required = false },
            new FieldDef { Key = "header2",     Label = "Шапка 2",               Required = false },
            new FieldDef { Key = "header3",     Label = "Шапка 3",               Required = false },
            new FieldDef { Key = "header4",     Label = "Шапка 4",               Required = false },
            new FieldDef { Key = "city",        Label = "Город",                 Required = false },
            new FieldDef { Key = "year",        Label = "Год",                   Required = false },
        };

        Dictionary<string, TextBox> _inputs = new Dictionary<string, TextBox>();
        string _droppedFile = "";
        BuildResult _last;
        bool _busy;
        bool _loading;

        public MainWindow()
        {
            InitializeComponent();
            BuildSettingsFields();
            CmbStyle.Items.Add("ГОСТ");
            CmbStyle.Items.Add("Альтернативный");
            CmbStyle.SelectedIndex = 0;
            FooterVersion.Text = "GOST · v" + GostCore.Version;
            SourceInitialized += OnSourceInitialized;
            Loaded += OnLoaded;
            DragOver += OnDragOver;
            DragLeave += OnDragLeave;
            Drop += OnDrop;
        }

        // Тёмная рамка заголовка окна (Win10 20H1+ / Win11)
        [System.Runtime.InteropServices.DllImport("dwmapi.dll")]
        static extern int DwmSetWindowAttribute(System.IntPtr hwnd, int attr, ref int value, int size);

        void OnSourceInitialized(object sender, EventArgs e)
        {
            try
            {
                System.IntPtr hwnd = new System.Windows.Interop.WindowInteropHelper(this).Handle;
                int on = 1;
                if (DwmSetWindowAttribute(hwnd, 20, ref on, 4) != 0)
                    DwmSetWindowAttribute(hwnd, 19, ref on, 4); // запасной атрибут для старых сборок
            }
            catch { }
        }

        void Settings_Toggle(object sender, RoutedEventArgs e)
        {
            SettingsBody.Visibility = SettingsToggle.IsChecked == true
                ? Visibility.Visible : Visibility.Collapsed;
        }

        void OnLoaded(object sender, RoutedEventArgs e)
        {
            _loading = true;
            try
            {
                Dictionary<string, object> s = GostCore.LoadSettings();
                Dictionary<string, object> tp = GostCore.LoadTitlepage(s);
                foreach (FieldDef f in Fields)
                {
                    object v;
                    if (tp.TryGetValue(f.Key, out v) && v != null)
                        _inputs[f.Key].Text = Convert.ToString(v);
                }
                object en;
                if (tp.TryGetValue("enabled", out en) && en is bool) ChkTitle.IsChecked = (bool)en;
                object pdf;
                if (s.TryGetValue("pdf", out pdf) && pdf is bool) ChkPdf.IsChecked = (bool)pdf;
                object st;
                if (s.TryGetValue("style", out st) && st != null)
                    CmbStyle.SelectedIndex = (Convert.ToString(st) == "alt") ? 1 : 0;
            }
            catch (Exception ex)
            {
                SetSettingsMsg("Не удалось загрузить настройки: " + ex.Message, true);
            }
            finally
            {
                _loading = false;
            }
            RefreshProfiles();
        }

        void BuildSettingsFields()
        {
            Grid g = new Grid();
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            int row = 0;
            foreach (FieldDef f in Fields)
            {
                g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
                TextBlock lbl = new TextBlock();
                lbl.Text = f.Label + (f.Required ? " *" : "");
                lbl.Style = (Style)FindResource("FieldLabel");
                lbl.Margin = new Thickness(0, 0, 10, 8);
                Grid.SetRow(lbl, row);
                Grid.SetColumn(lbl, 0);
                g.Children.Add(lbl);

                TextBox tb = new TextBox();
                tb.Style = (Style)FindResource("Input");
                tb.Margin = new Thickness(0, 0, 0, 8);
                Grid.SetRow(tb, row);
                Grid.SetColumn(tb, 1);
                g.Children.Add(tb);
                _inputs[f.Key] = tb;
                row++;
            }
            SettingsFields.Children.Add(g);
        }

        void RefreshProfiles()
        {
            string prev = CmbProfiles.Text;
            CmbProfiles.Items.Clear();
            try
            {
                Dictionary<string, object> p = GostCore.LoadProfiles();
                List<string> names = GostCore.ProfileNames(p);
                foreach (string n in names) CmbProfiles.Items.Add(n);
                object act;
                string active = (p != null && p.TryGetValue("active", out act) && act != null) ? Convert.ToString(act) : "";
                if (!string.IsNullOrEmpty(active) && names.Contains(active)) CmbProfiles.Text = active;
                else if (!string.IsNullOrEmpty(prev) && names.Contains(prev)) CmbProfiles.Text = prev;
                else if (names.Count > 0) CmbProfiles.Text = names[0];
            }
            catch { }
        }

        // ---------- сборка ----------

        void SetBusy(bool busy)
        {
            _busy = busy;
            BtnClipboard.IsEnabled = !busy;
            BtnFile.IsEnabled = !busy;
            BtnApplySettings.IsEnabled = !busy;
            BtnLoadProfile.IsEnabled = !busy;
            BtnSaveProfile.IsEnabled = !busy;
            BtnDeleteProfile.IsEnabled = !busy;
            BuildState.Visibility = busy ? Visibility.Visible : Visibility.Collapsed;
        }

        async void StartBuild(string inputFile, bool fromClipboard)
        {
            if (_busy) return;
            SetBusy(true);
            ResultCard.Visibility = Visibility.Collapsed;
            bool wantPdf = ChkPdf.IsChecked == true;
            bool noTitle = ChkTitle.IsChecked != true; // чекбокс «Вставлять титульный лист» управляет сборкой напрямую
            string style = (CmbStyle.SelectedIndex == 1) ? "alt" : "gost";
            Stopwatch sw = Stopwatch.StartNew();
            try
            {
                BuildResult r = await Task.Run(delegate { return GostCore.RunBuild(inputFile, fromClipboard, !wantPdf, false, noTitle, "", style); });
                ShowResult(r, sw.Elapsed);
            }
            catch (Exception ex)
            {
                ResultCard.Visibility = Visibility.Visible;
                ResultText.Foreground = (Brush)FindResource("Err");
                ResultText.Text = "Сборка завершилась с ошибкой: " + ex.Message + "\nЗаняла: " + FormatDuration(sw.Elapsed);
            }
            finally
            {
                SetBusy(false);
            }
        }

        void BuildClipboard_Click(object sender, RoutedEventArgs e) { StartBuild("", true); }

        void BuildFile_Click(object sender, RoutedEventArgs e)
        {
            Microsoft.Win32.OpenFileDialog dlg = new Microsoft.Win32.OpenFileDialog();
            dlg.Filter = "Markdown (*.md)|*.md|Все файлы (*.*)|*.*";
            dlg.Title = "Выберите Markdown-файл отчёта";
            if (dlg.ShowDialog(this) == true)
            {
                SetFileSelected(dlg.FileName);
                StartBuild(dlg.FileName, false);
            }
        }

        static string FormatDuration(TimeSpan t)
        {
            if (t.TotalSeconds < 60) return ((int)Math.Round(t.TotalSeconds)) + " с";
            return (int)t.TotalMinutes + " мин " + t.Seconds + " с";
        }

        void ShowResult(BuildResult r, TimeSpan took)
        {
            _last = r;
            ResultCard.Visibility = Visibility.Visible;
            // Цвета по строкам: успех — зелёный, предупреждения — жёлтые, ошибки — красные.
            Brush ok = (Brush)FindResource("Ok");
            Brush warn = (Brush)FindResource("Warn");
            Brush err = (Brush)FindResource("Err");
            Brush muted = (Brush)FindResource("MutedBrush");
            ResultText.Inlines.Clear();
            var inl = ResultText.Inlines;
            if (r.Ok)
            {
                inl.Add(new System.Windows.Documents.Run("Готово: " + r.Docx + "\n") { Foreground = ok });
                if (!string.IsNullOrEmpty(r.Pdf)) inl.Add(new System.Windows.Documents.Run("PDF: " + r.Pdf + "\n") { Foreground = ok });
                inl.Add(new System.Windows.Documents.Run("Заняла: " + FormatDuration(took) + "\n") { Foreground = muted });
            }
            else
            {
                inl.Add(new System.Windows.Documents.Run("Сборка не удалась.\n") { Foreground = err });
            }
            if (r.Warnings.Count > 0)
            {
                inl.Add(new System.Windows.Documents.Run("Предупреждения:\n") { Foreground = warn });
                foreach (string w in r.Warnings)
                    inl.Add(new System.Windows.Documents.Run("  — " + w + "\n") { Foreground = warn });
            }
            if (!string.IsNullOrEmpty(r.Log))
                inl.Add(new System.Windows.Documents.Run("Журнал: " + r.Log) { Foreground = muted });
            BtnOpenPdf.Visibility = (r.Ok && !string.IsNullOrEmpty(r.Pdf) && File.Exists(r.Pdf))
                ? Visibility.Visible : Visibility.Collapsed;
        }

        // ---------- drag & drop ----------

        void OnDragOver(object sender, DragEventArgs e)
        {
            if (e.Data.GetDataPresent(DataFormats.FileDrop))
            {
                string[] files = e.Data.GetData(DataFormats.FileDrop) as string[];
                if (files != null && files.Length == 1 && files[0].ToLowerInvariant().EndsWith(".md") && !Directory.Exists(files[0]))
                {
                    e.Effects = DragDropEffects.Copy;
                    DropZone.BorderBrush = (Brush)FindResource("Accent");
                    DropHint.Text = "Отпустите файл — он станет источником";
                    e.Handled = true;
                    return;
                }
            }
            e.Effects = DragDropEffects.None;
            e.Handled = true;
        }

        void OnDragLeave(object sender, DragEventArgs e)
        {
            if (string.IsNullOrEmpty(_droppedFile))
            {
                DropZone.BorderBrush = (Brush)FindResource("FieldBorder");
                DropHint.Text = "Перетащите .md-файл сюда — сборка начнётся сразу";
            }
        }

        // Явная индикация выбранного файла: акцентная рамка зоны + имя файла
        void SetFileSelected(string path)
        {
            _droppedFile = path;
            DropZone.BorderBrush = (Brush)FindResource("Accent");
            DropHint.Foreground = (Brush)FindResource("Accent");
            DropHint.Text = "Файл выбран: " + Path.GetFileName(path);
            SrcLabel.Foreground = (Brush)FindResource("Fg");
            SrcLabel.Text = path;
        }

        void OnDrop(object sender, DragEventArgs e)
        {
            if (_busy || !e.Data.GetDataPresent(DataFormats.FileDrop)) return;
            string[] files = e.Data.GetData(DataFormats.FileDrop) as string[];
            if (files == null || files.Length != 1 || !files[0].ToLowerInvariant().EndsWith(".md") || Directory.Exists(files[0])) return;
            SetFileSelected(files[0]);
            StartBuild(files[0], false);
        }

        // ---------- настройки ----------

        void ChkTitle_Changed(object sender, RoutedEventArgs e)
        {
            if (_loading) return;
            try
            {
                Dictionary<string, object> s = GostCore.LoadSettings();
                Dictionary<string, object> tp = GostCore.LoadTitlepage(s);
                tp["enabled"] = ChkTitle.IsChecked == true;
                s["titlepage"] = tp;
                GostCore.WriteJsonFile(GostCore.SettingsPath, s);
            }
            catch (Exception ex)
            {
                SetSettingsMsg("Ошибка сохранения: " + ex.Message, true);
            }
        }

        // «Также собрать PDF» — состояние тоже живёт в gost-settings.json (ключ "pdf").
        void ChkPdf_Changed(object sender, RoutedEventArgs e)
        {
            if (_loading) return;
            try
            {
                Dictionary<string, object> s = GostCore.LoadSettings();
                s["pdf"] = ChkPdf.IsChecked == true;
                GostCore.WriteJsonFile(GostCore.SettingsPath, s);
            }
            catch (Exception ex)
            {
                SetSettingsMsg("Ошибка сохранения: " + ex.Message, true);
            }
        }

        // Выбранный стиль оформления — в gost-settings.json (ключ "style": "gost"|"alt").
        void CmbStyle_Changed(object sender, SelectionChangedEventArgs e)
        {
            if (_loading) return;
            try
            {
                Dictionary<string, object> s = GostCore.LoadSettings();
                s["style"] = (CmbStyle.SelectedIndex == 1) ? "alt" : "gost";
                GostCore.WriteJsonFile(GostCore.SettingsPath, s);
            }
            catch (Exception ex)
            {
                SetSettingsMsg("Ошибка сохранения: " + ex.Message, true);
            }
        }

        void SetSettingsMsg(string text, bool isError)
        {
            SettingsMsg.Foreground = (Brush)FindResource(isError ? "Err" : "Ok");
            SettingsMsg.Text = text;
        }

        Dictionary<string, object> CollectFields()
        {
            Dictionary<string, object> d = new Dictionary<string, object>();
            foreach (FieldDef f in Fields) d[f.Key] = _inputs[f.Key].Text;
            return d;
        }

        void SaveSettings_Click(object sender, RoutedEventArgs e)
        {
            List<string> missing = new List<string>();
            Dictionary<string, object> fields = CollectFields();
            foreach (FieldDef f in Fields)
                if (f.Required && string.IsNullOrWhiteSpace(Convert.ToString(fields[f.Key])))
                    missing.Add(f.Label);
            if (missing.Count > 0)
            {
                SetSettingsMsg("Заполните: " + string.Join(", ", missing.ToArray()), true);
                return;
            }
            try
            {
                Dictionary<string, object> s = GostCore.LoadSettings();
                Dictionary<string, object> tp = GostCore.LoadTitlepage(s);
                foreach (KeyValuePair<string, object> kv in fields) tp[kv.Key] = kv.Value;
                tp["enabled"] = ChkTitle.IsChecked == true;
                s["titlepage"] = tp;
                object toc;
                if (!s.TryGetValue("toc_title", out toc) || string.IsNullOrWhiteSpace(Convert.ToString(toc)))
                    s["toc_title"] = "СОДЕРЖАНИЕ";
                GostCore.WriteJsonFile(GostCore.SettingsPath, s);
                string prof = CmbProfiles.Text;
                if (!string.IsNullOrEmpty(prof))
                {
                    Dictionary<string, object> p = GostCore.LoadProfiles();
                    if (GostCore.FindProfile(p, prof) != null)
                    {
                        p["active"] = prof;
                        GostCore.WriteJsonFile(GostCore.ProfilesPath, p);
                    }
                }
                SetSettingsMsg("Сохранено.", false);
            }
            catch (Exception ex)
            {
                SetSettingsMsg("Ошибка сохранения: " + ex.Message, true);
            }
        }

        void ApplyProfile_Click(object sender, RoutedEventArgs e)
        {
            string name = CmbProfiles.Text;
            if (string.IsNullOrEmpty(name)) { SetSettingsMsg("Выберите профиль.", true); return; }
            Dictionary<string, object> prof = GostCore.FindProfile(GostCore.LoadProfiles(), name);
            if (prof == null) { SetSettingsMsg("Профиль не найден: " + name, true); return; }
            foreach (FieldDef f in Fields)
            {
                object v;
                _inputs[f.Key].Text = (prof.TryGetValue(f.Key, out v) && v != null) ? Convert.ToString(v) : "";
            }
            object en;
            if (prof.TryGetValue("enabled", out en) && en is bool)
            {
                _loading = true;
                try { ChkTitle.IsChecked = (bool)en; }
                finally { _loading = false; }
            }
            SetSettingsMsg("Профиль «" + name + "» загружен в редактор. Нажмите «Применить к сборке».", false);
        }

        void SaveProfile_Click(object sender, RoutedEventArgs e)
        {
            string name = CmbProfiles.Text;
            if (string.IsNullOrEmpty(name))
            {
                SetSettingsMsg("Введите имя профиля в списке.", true);
                return;
            }
            try
            {
                Dictionary<string, object> fields = CollectFields();
                fields["enabled"] = ChkTitle.IsChecked == true;
                GostCore.SaveProfile(name, fields);
                RefreshProfiles();
                SetSettingsMsg("Профиль «" + name + "» сохранён.", false);
            }
            catch (Exception ex)
            {
                SetSettingsMsg("Ошибка: " + ex.Message, true);
            }
        }

        void DeleteProfile_Click(object sender, RoutedEventArgs e)
        {
            string name = CmbProfiles.Text;
            if (string.IsNullOrEmpty(name))
            {
                SetSettingsMsg("Выберите профиль для удаления.", true);
                return;
            }
            try
            {
                if (!GostCore.DeleteProfile(name))
                {
                    SetSettingsMsg("Профиль не найден: " + name, true);
                    return;
                }
                CmbProfiles.Text = "";
                RefreshProfiles();
                SetSettingsMsg("Профиль «" + name + "» удалён.", false);
            }
            catch (Exception ex)
            {
                SetSettingsMsg("Ошибка удаления: " + ex.Message, true);
            }
        }

        // ---------- открытие результатов ----------

        void OpenShell(string fileName, string args)
        {
            try
            {
                Process p = Process.Start(new ProcessStartInfo(fileName, args ?? "") { UseShellExecute = true });
                if (p != null) p.Dispose();
            }
            catch (Exception ex)
            {
                ResultCard.Visibility = Visibility.Visible;
                ResultText.Foreground = (Brush)FindResource("Err");
                ResultText.Text = "Не удалось открыть: " + ex.Message;
            }
        }

        void OpenDocx_Click(object sender, RoutedEventArgs e)
        {
            if (_last == null || string.IsNullOrEmpty(_last.Docx) || !File.Exists(_last.Docx))
            {
                ResultCard.Visibility = Visibility.Visible;
                ResultText.Foreground = (Brush)FindResource("Err");
                ResultText.Text = "Файл DOCX не найден (возможно, был перемещён или удалён).";
                return;
            }
            OpenShell(_last.Docx, null);
        }

        void OpenPdf_Click(object sender, RoutedEventArgs e)
        {
            if (_last == null || string.IsNullOrEmpty(_last.Pdf) || !File.Exists(_last.Pdf))
            {
                ResultCard.Visibility = Visibility.Visible;
                ResultText.Foreground = (Brush)FindResource("Err");
                ResultText.Text = "Файл PDF не найден (возможно, был перемещён или удалён).";
                return;
            }
            OpenShell(_last.Pdf, null);
        }

        void OpenFolder_Click(object sender, RoutedEventArgs e)
        {
            string target = (_last != null && _last.Ok && !string.IsNullOrEmpty(_last.Docx) && File.Exists(_last.Docx))
                ? _last.Docx
                : Path.Combine(GostCore.RootDir, "result_docx");
            if (!File.Exists(target) && !Directory.Exists(target))
            {
                ResultCard.Visibility = Visibility.Visible;
                ResultText.Foreground = (Brush)FindResource("Err");
                ResultText.Text = "Папка результатов не найдена: " + target;
                return;
            }
            OpenShell("explorer.exe", "/select,\"" + target + "\"");
        }
    }
}
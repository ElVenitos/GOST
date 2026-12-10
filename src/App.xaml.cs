using System;
using System.Runtime.InteropServices;
using System.Windows;

namespace GostApp
{
    public partial class App : Application
    {
        [STAThread]
        public static void Main()
        {
            string[] all = Environment.GetCommandLineArgs();
            if (all.Length > 1)
            {
                string[] args = new string[all.Length - 1];
                Array.Copy(all, 1, args, 0, args.Length);
                Environment.Exit(GostCore.CliMain(args));
            }
            // GUI-режим: WinExe — окно консоли не создаётся, мигать нечему.
            App app = new App();
            app.InitializeComponent();
            app.Run();
        }
    }
}
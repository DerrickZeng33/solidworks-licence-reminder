using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Reflection;
using System.Runtime.CompilerServices;
using System.Runtime.InteropServices;
using System.Windows.Forms;
using DSldWorksEvents_Event = SolidWorks.Interop.sldworks.DSldWorksEvents_Event;
using SolidWorks.Interop.swpublished;

[assembly: AssemblyVersion("1.0.0.0")]
[assembly: ComVisible(false)]
[assembly: InternalsVisibleTo("ReminderTests")]

namespace LicenceReminder
{
    [ComVisible(true), Guid("4F3F460E-8CCB-4A1F-8E8D-74CF2CC07A0E")]
    [ClassInterface(ClassInterfaceType.None)]
    public sealed class ReminderAddin : ISwAddin
    {
        private readonly Func<bool> eligible;
        private readonly Func<bool> confirm;
        private readonly Action launch;
        private DSldWorksEvents_Event events;
        private bool handled;

        public ReminderAddin() : this(Desktop.CanPrompt, Desktop.Ask, Desktop.LaunchWizard) { }

        internal ReminderAddin(Func<bool> eligible, Func<bool> confirm, Action launch)
        {
            this.eligible = eligible;
            this.confirm = confirm;
            this.launch = launch;
        }

        public bool ConnectToSW(object application, int cookie)
        {
            handled = false;
            events = (DSldWorksEvents_Event)application;
            events.DestroyNotify += OnClosing;
            return true;
        }

        public bool DisconnectFromSW()
        {
            if (events != null)
            {
                events.DestroyNotify -= OnClosing;
                events = null;
            }
            return true;
        }

        private int OnClosing()
        {
            if (handled) return 0;
            handled = true;
            try
            {
                if (eligible() && confirm() && eligible()) launch();
            }
            catch (Exception error)
            {
                // A reminder must never prevent the host from exiting.
                Trace.TraceError("Licence reminder: {0}", error.Message);
            }
            return 0;
        }
    }

    internal static class Desktop
    {
        private const string Title = "SOLIDWORKS Licence Reminder";
        private const string Question = "Would you like to deactivate your SOLIDWORKS licence\r\nto use it on another computer?";
        private const string WizardPath = @"setup\i386\swactwiz.exe";
        private const int SmShuttingDown = 0x2000;

        [DllImport("user32.dll")]
        private static extern int GetSystemMetrics(int index);

        internal static bool CanPrompt()
        {
            return Environment.UserInteractive && GetSystemMetrics(SmShuttingDown) == 0
                && !OtherProcess("SLDWORKS") && !OtherProcess(Path.GetFileNameWithoutExtension(WizardPath));
        }

        internal static bool OtherProcess(string name)
        {
            int current;
            using (var host = Process.GetCurrentProcess()) current = host.Id;
            bool found = false;
            foreach (var process in Process.GetProcessesByName(name))
                using (process) found |= process.Id != current;
            return found;
        }

        internal static bool Ask()
        {
            using (var dialog = new Form())
            {
                dialog.Text = Title;
                dialog.FormBorderStyle = FormBorderStyle.FixedDialog;
                dialog.StartPosition = FormStartPosition.CenterScreen;
                dialog.ShowIcon = dialog.MinimizeBox = dialog.MaximizeBox = false;
                dialog.Font = SystemFonts.MessageBoxFont;
                dialog.AutoSize = true;
                dialog.AutoSizeMode = AutoSizeMode.GrowAndShrink;
                dialog.Padding = new Padding(18, 16, 18, 14);
                var body = new TableLayoutPanel { AutoSize = true, Dock = DockStyle.Fill, ColumnCount = 1 };
                var text = new Label { AutoSize = true, Text = Question, Margin = new Padding(0, 0, 0, 18) };
                var buttons = new FlowLayoutPanel { AutoSize = true, Anchor = AnchorStyles.Right, Margin = Padding.Empty };
                var yes = new Button { Text = "&Yes", DialogResult = DialogResult.Yes, Size = new Size(88, 30) };
                var no = new Button { Text = "&No", DialogResult = DialogResult.No, Size = yes.Size };
                buttons.Controls.AddRange(new Control[] { yes, no });
                body.Controls.Add(text);
                body.Controls.Add(buttons);
                dialog.Controls.Add(body);
                dialog.CancelButton = no;
                dialog.ActiveControl = no;
                return dialog.ShowDialog() == DialogResult.Yes;
            }
        }

        internal static ProcessStartInfo WizardCommand(string executable)
        {
            var wizard = Path.Combine(Path.GetDirectoryName(executable), WizardPath);
            return new ProcessStartInfo(wizard) { WorkingDirectory = Path.GetDirectoryName(wizard), UseShellExecute = true };
        }

        internal static void LaunchWizard()
        {
            try
            {
                using (var host = Process.GetCurrentProcess())
                using (Process.Start(WizardCommand(host.MainModule.FileName))) { }
            }
            catch (System.ComponentModel.Win32Exception error)
            {
                const int Cancelled = 1223;
                if (error.NativeErrorCode != Cancelled)
                    MessageBox.Show("Could not open the SOLIDWORKS Activation Wizard.\r\n" + error.Message,
                        Title, MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
        }
    }
}

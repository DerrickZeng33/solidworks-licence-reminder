using System;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Windows.Forms;
using System.Runtime.Remoting.Messaging;
using System.Runtime.Remoting.Proxies;
using SolidWorks.Interop.sldworks;
using SolidWorks.Interop.swpublished;
using LicenceReminder;

sealed class Session : RealProxy
{
    public Session() : base(typeof(DSldWorksEvents_Event)) { }
    public DSldWorksEvents_DestroyNotifyEventHandler Closing;

    public override IMessage Invoke(IMessage call)
    {
        var msg = (IMethodCallMessage)call;
        switch (msg.MethodName)
        {
            case "add_DestroyNotify": Closing += (DSldWorksEvents_DestroyNotifyEventHandler)msg.Args[0]; break;
            case "remove_DestroyNotify": Closing -= (DSldWorksEvents_DestroyNotifyEventHandler)msg.Args[0]; break;
            default: throw new Exception("Unexpected SOLIDWORKS subscription: " + msg.MethodName);
        }
        return new ReturnMessage(null, null, 0, msg.LogicalCallContext, msg);
    }
}

static class ReminderTests
{
    static void Check(string name, bool ok)
    {
        if (!ok) throw new Exception("FAIL " + name);
        Console.WriteLine("PASS " + name);
    }

    [STAThread]
    static int Main(string[] args)
    {
        if (args.Length == 1 && args[0] == "--sibling") { Console.ReadLine(); return 0; }
        try { Run(); TestDesktop(args); return 0; }
        catch (Exception e) { Console.Error.WriteLine(e); return 1; }
    }

    static void Run()
    {
        var type = typeof(ReminderAddin);
        Check("Installer CLSID and public COM class match", type.GUID == new Guid("4F3F460E-8CCB-4A1F-8E8D-74CF2CC07A0E")
              && type.FullName == "LicenceReminder.ReminderAddin" && Marshal.IsTypeVisibleFromCom(type));
        var instance = new ReminderAddin();
        IntPtr contract = Marshal.GetComInterfaceForObject(instance, typeof(ISwAddin));
        Check("SOLIDWORKS ISwAddin COM interface available", contract != IntPtr.Zero);
        Marshal.Release(contract);
        var loading = new Session();
        Check("Public constructor subscribes and disconnects cleanly",
              instance.ConnectToSW(loading.GetTransparentProxy(), 1) && loading.Closing != null
              && instance.DisconnectFromSW() && loading.Closing == null);
        var session = new Session();
        int prompts = 0, starts = 0;
        ISwAddin addin = new ReminderAddin(() => true, () => { prompts++; return true; }, () => starts++);
        Check("Load subscribes only to session exit", addin.ConnectToSW(session.GetTransparentProxy(), 1)
              && session.Closing != null && prompts == 0);
        Check("Yes launches once and accepts shutdown", session.Closing() == 0 && starts == 1 && prompts == 1);
        Check("Repeated closing event is silent", session.Closing() == 0 && starts == 1 && prompts == 1);
        Check("Unload releases the subscription", addin.DisconnectFromSW() && session.Closing == null);

        bool ready = true;
        addin = new ReminderAddin(() => ready, () => { prompts++; return false; }, () => starts++);
        addin.ConnectToSW(session.GetTransparentProxy(), 2);
        session.Closing();
        Check("No leaves licence alone", prompts == 2 && starts == 1);
        addin.DisconnectFromSW();
        ready = false;
        addin.ConnectToSW(session.GetTransparentProxy(), 3);
        session.Closing();
        Check("Ineligible exit stays silent", prompts == 2 && starts == 1);
        addin.DisconnectFromSW();
        ready = true;
        addin.ConnectToSW(session.GetTransparentProxy(), 4);
        addin.DisconnectFromSW();
        Check("Manually disabling add-in is silent", prompts == 2 && starts == 1 && session.Closing == null);

        addin = new ReminderAddin(() => ready, () => { ready = false; return true; }, () => starts++);
        addin.ConnectToSW(session.GetTransparentProxy(), 5);
        session.Closing();
        Check("A new session while answering prevents launch", starts == 1);
        addin.DisconnectFromSW();

        addin = new ReminderAddin(() => true, () => true, () => { throw new InvalidOperationException(); });
        addin.ConnectToSW(session.GetTransparentProxy(), 6);
        Check("Failure cannot veto exit", session.Closing() == 0);
        addin.DisconnectFromSW();
    }

    [DllImport("user32.dll")]
    static extern bool PostMessage(IntPtr target, int message, int key, IntPtr data);

    [DllImport("user32.dll")]
    static extern bool PrintWindow(IntPtr window, IntPtr surface, int flags);

    [DllImport("user32.dll")]
    static extern IntPtr ChildWindowFromPoint(IntPtr parent, Point point);

    static void TestDesktop(string[] args)
    {
        var wizard = Desktop.WizardCommand(@"D:\Example SW\SOLIDWORKS\SLDWORKS.exe");
        Check("Official wizard opens from host location with no arguments",
              wizard.FileName == @"D:\Example SW\SOLIDWORKS\setup\i386\swactwiz.exe"
              && wizard.WorkingDirectory == @"D:\Example SW\SOLIDWORKS\setup\i386" && wizard.Arguments == "");
        using (var self = Process.GetCurrentProcess())
        {
            Check("Last instance excludes itself", !Desktop.OtherProcess(self.ProcessName));
            var start = new ProcessStartInfo(self.MainModule.FileName, "--sibling")
                { UseShellExecute = false, RedirectStandardInput = true, CreateNoWindow = true };
            using (var sibling = Process.Start(start))
            {
                try { Check("Second instance detected", Desktop.OtherProcess(self.ProcessName)); }
                finally { sibling.StandardInput.Close(); sibling.WaitForExit(); }
            }
            Check("Last instance after sibling exits", !Desktop.OtherProcess(self.ProcessName));
        }
        Check("Desktop ready for isolated dialog tests with SOLIDWORKS closed", Desktop.CanPrompt());
        Application.EnableVisualStyles();
        foreach (var choice in new[] { "Yes", "No", "Close", "Escape", "Enter" })
        {
            int shown = 0, launches = 0;
            var session = new Session();
            ISwAddin addin = new ReminderAddin(Desktop.CanPrompt, Desktop.Ask, () => launches++);
            addin.ConnectToSW(session.GetTransparentProxy(), 7);
            Exception failure = null;
            using (var control = new Control())
            {
                control.CreateControl();
                control.BeginInvoke(new Action(delegate {
                    var form = Application.OpenForms[0];
                    shown++;
                    try
                    {
                        var row = form.Controls[0].Controls[1];
                        var yes = (Button)row.Controls[0];
                        var no = (Button)row.Controls[1];
                        if (choice == "Yes")
                        {
                            form.Refresh();
                            if (args.Length == 1) Capture(form, args[0]);
                            Check("No receives initial focus", no.Focused);
                            Check("Separate visible choices", yes.Visible && no.Visible && yes.Right < no.Left
                                && yes.Text == "&Yes" && no.Text == "&No");
                            Check("Button edges and gap have distinct hit targets",
                                ChildWindowFromPoint(row.Handle, new Point(yes.Right - 2, yes.Top + 4)) == yes.Handle
                                && ChildWindowFromPoint(row.Handle, new Point(no.Left + 1, no.Bottom - 4)) == no.Handle
                                && ChildWindowFromPoint(row.Handle, new Point(yes.Right + 1, yes.Top + 4)) == row.Handle);
                            yes.PerformClick();
                        }
                        else if (choice == "No") no.PerformClick();
                        else if (choice == "Close") form.Close();
                        else if (!PostMessage(no.Handle, 0x0100, (int)(choice == "Escape" ? Keys.Escape : Keys.Enter), IntPtr.Zero))
                            throw new Exception("Cannot send dialog key");
                    }
                    catch (Exception e) { failure = e; form.Close(); }
                }));
                int result = session.Closing();
                addin.DisconnectFromSW();
                if (failure != null) throw failure;
                Check("Exit event through dialog " + choice, shown == 1 && result == 0
                    && launches == (choice == "Yes" ? 1 : 0) && Application.OpenForms.Count == 0);
            }
        }
    }

    static void Capture(Form form, string path)
    {
        using (var pic = new Bitmap(form.Width, form.Height, PixelFormat.Format24bppRgb))
        using (var g = Graphics.FromImage(pic))
        {
            var dc = g.GetHdc();
            try { if (!PrintWindow(form.Handle, dc, 2)) throw new Exception("Capture failed"); }
            finally { g.ReleaseHdc(dc); }
            pic.Save(path, ImageFormat.Png);
        }
    }
}

// Acik pencerelerin yerini, sirasini ve adini Mac'e bildirir; Mac her birini ayri pencerede gosterir.
// Satirlar cekirdek/mac/pencereler.m basinda anlatilir. Windows'un kendi C# derleyicisiyle (C# 5) derlenir.
using System;
using System.Collections.Generic;
using System.IO;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows.Automation;

static class Pencereler
{
    const string Adres = "10.0.2.102";
    [StructLayout(LayoutKind.Sequential)] struct RECT { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] struct MSG { public IntPtr h; public uint m; public IntPtr w, l; public uint t; public int x, y; }
    delegate void WinEventProc(IntPtr k, uint olay, IntPtr h, int nesne, int cocuk, uint is_, uint an);
    [DllImport("user32", CharSet = CharSet.Unicode)] static extern IntPtr FindWindowEx(IntPtr a, IntPtr h, string s, string b);
    [DllImport("user32")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32")] static extern bool IsZoomed(IntPtr h);
    [DllImport("user32")] static extern bool IsWindow(IntPtr h);
    [DllImport("user32")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("user32", CharSet = CharSet.Unicode)] static extern int InternalGetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32")] static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32")] static extern bool GetLayeredWindowAttributes(IntPtr h, out uint renk, out byte alfa, out uint b);
    [DllImport("user32")] static extern int GetSystemMetrics(int i);
    [DllImport("user32")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32")] static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32")] static extern bool BringWindowToTop(IntPtr h);
    [DllImport("user32")] static extern uint GetWindowThreadProcessId(IntPtr h, IntPtr p);
    [DllImport("user32")] static extern bool AttachThreadInput(uint a, uint b, bool c);
    [DllImport("kernel32")] static extern uint GetCurrentThreadId();
    [DllImport("user32")] static extern IntPtr SetWinEventHook(uint a, uint b, IntPtr m, WinEventProc p, uint s, uint i, uint f);
    [DllImport("user32")] static extern bool UnhookWinEvent(IntPtr k);
    [DllImport("user32")] static extern int GetMessage(out MSG m, IntPtr h, uint a, uint b);
    [DllImport("user32")] static extern IntPtr DispatchMessage(ref MSG m);
    [DllImport("user32")] static extern bool PostThreadMessage(uint t, uint m, IntPtr w, IntPtr l);
    [DllImport("user32")] static extern IntPtr SetTimer(IntPtr h, IntPtr n, uint ms, IntPtr p);
    [DllImport("user32", SetLastError = true)] static extern IntPtr OpenInputDesktop(uint f, bool k, uint hak);
    [DllImport("user32")] static extern bool CloseDesktop(IntPtr d);
    [DllImport("user32", CharSet = CharSet.Unicode)] static extern bool GetUserObjectInformation(IntPtr d, int i, StringBuilder s, int n, out int g);
    [DllImport("user32")] static extern bool SetProcessDpiAwarenessContext(IntPtr c);
    [DllImport("user32")] static extern bool SetProcessDPIAware();
    [DllImport("dwmapi")] static extern int DwmGetWindowAttribute(IntPtr h, int a, out RECT r, int n);
    [DllImport("dwmapi")] static extern int DwmGetWindowAttribute(IntPtr h, int a, out int d, int n);

    const uint WM_APP = 0x8000, WM_TIMER = 0x113, WM_ISLE = WM_APP + 1, WM_BASLA = WM_APP + 2, WM_DUR = WM_APP + 3, WM_ON = WM_APP + 4;
    static uint ana;
    static int bekliyor;
    static volatile Stream kanal;
    static bool etkin, guvenli;
    static string son = "";
    static readonly List<IntPtr> kancalar = new List<IntPtr>();
    static readonly WinEventProc olayAl = Olay;
    static readonly bool yeniWindows = YeniWindows();

    static bool YeniWindows()
    {
        try { return int.Parse((string)Microsoft.Win32.Registry.GetValue(@"HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion", "CurrentBuildNumber", "0")) >= 22000; }
        catch { return false; }
    }

    static void Olay(IntPtr k, uint olay, IntPtr h, int nesne, int cocuk, uint i, uint an)
    {
        if (nesne == 0 && cocuk == 0) Iste();
    }

    static void Iste()
    {
        if (Interlocked.Exchange(ref bekliyor, 1) == 0) PostThreadMessage(ana, WM_ISLE, IntPtr.Zero, IntPtr.Zero);
    }

    // Kilit ekrani ve yonetici onayi ayri bir masaustundedir; oradaki pencereler gorulemez.
    static bool GuvenliEkran()
    {
        IntPtr d = OpenInputDesktop(0, false, 1);
        if (d == IntPtr.Zero) return true;
        StringBuilder s = new StringBuilder(64); int g;
        bool b = GetUserObjectInformation(d, 2, s, 128, out g) && s.ToString() != "Default";
        CloseDesktop(d);
        return b;
    }

    // null: gosterilecek pencere degil
    static string Satir(IntPtr h, int en, int boy)
    {
        if (!IsWindowVisible(h) || IsIconic(h)) return null;
        int gizli;
        if (DwmGetWindowAttribute(h, 14, out gizli, 4) == 0 && gizli != 0) return null;
        StringBuilder sb = new StringBuilder(128);
        GetClassName(h, sb, 128);
        string sinif = sb.ToString();
        // Masaustu ile Windows'un gorunmeyen katmanlari
        if (sinif == "Progman" || sinif == "WorkerW" || sinif == "Shell_LightDismissOverlay" || sinif == "EdgeUiInputWndClass" || sinif == "ApplicationManager_ImmersiveShellWindow") return null;
        int bicim = GetWindowLong(h, -16), ek = GetWindowLong(h, -20);
        if ((ek & 0x80000) != 0)
        {
            if ((ek & 0x20) != 0) return null;    // tiklamayi gecirir: goruntu ustune cizen ekler
            uint renk, b; byte alfa;
            if (GetLayeredWindowAttributes(h, out renk, out alfa, out b) && (b & 2) != 0 && alfa == 0) return null;
        }
        RECT r;
        if (DwmGetWindowAttribute(h, 9, out r, 16) != 0 && !GetWindowRect(h, out r)) return null;
        bool acilan = sinif == "Xaml_WindowedPopupClass";
        if (acilan)
        {
            // Golge payi; menude ve ipucunda sabittir.
            bool menu = r.B - r.T > 60;
            r.L += menu ? 10 : 4; r.R -= menu ? 10 : 4; r.T += menu ? 2 : 1; r.B -= menu ? 18 : 8;
        }
        bool panel = sinif == "Windows.UI.Core.CoreWindow" || sinif == "ControlCenterWindow" || sinif == "TopLevelWindowForOverflowXamlIsland" || sinif == "XamlExplorerHostIslandWindow";
        if (panel && !PanelYeri(h, ref r)) return null;
        bool kirpik = r.L < 0 || r.T < 0 || r.R > en || r.B > boy;
        r.L = Math.Max(r.L, 0); r.T = Math.Max(r.T, 0); r.R = Math.Min(r.R, en); r.B = Math.Min(r.B, boy);
        if (r.R - r.L < 2 || r.B - r.T < 2) return null;
        bool cubuk = sinif == "Shell_TrayWnd" || sinif == "Shell_SecondaryTrayWnd";
        bool acilir = (bicim & unchecked((int)0x80000000)) != 0, basliksiz = (bicim & 0xC00000) != 0xC00000;
        int tur = cubuk ? 2 : !basliksiz || (ek & 0x40000) != 0 || (!acilir && (ek & 0x80) == 0) ? 0 : 1;
        int kose = !yeniWindows || cubuk || kirpik || IsZoomed(h) ? 0 : panel || acilan ? (r.B - r.T > 60 ? 8 : 4) : sinif == "#32768" || (bicim & 0x40000) != 0 || !basliksiz ? 8 : 0;
        sb = new StringBuilder(201);
        InternalGetWindowText(h, sb, 200);
        string ad = sb.ToString().Replace('\n', ' ').Replace('\r', ' ');
        return "P " + h.ToInt64() + " " + r.L + " " + r.T + " " + (r.R - r.L) + " " + (r.B - r.T) + " " + kose + " " + tur + " " + ad + "\n";
    }

    // ---- Paneller: Baslat, bildirimler, hizli ayarlar, yeni menuler ----
    // Pencereleri gorunen kartlarindan buyuktur, cevresi saydamdir. Kartin yeri erisilebilirlik bilgisinden okunur;
    // yavas olabildigi icin ayri is parcaciginda.

    sealed class Panel { public RECT Pencere, Kart; public bool Hazir; public int Bakis, Istek, Hata; }
    static readonly Dictionary<IntPtr, Panel> paneller = new Dictionary<IntPtr, Panel>();
    static readonly AutoResetEvent panelIsi = new AutoResetEvent(false);
    static volatile bool panelVar;

    static bool Ayni(RECT a, RECT b) { return a.L == b.L && a.T == b.T && a.R == b.R && a.B == b.B; }

    static bool PanelYeri(IntPtr h, ref RECT r)
    {
        panelVar = true;
        lock (paneller)
        {
            Panel p;
            if (!paneller.TryGetValue(h, out p)) paneller[h] = p = new Panel();
            // Kapanip acilan panelde eski yer gosterilmesin.
            if (!Ayni(p.Pencere, r) || Environment.TickCount - p.Istek > 1500) { p.Hazir = false; p.Hata = 0; }
            p.Pencere = r; p.Istek = Environment.TickCount;
            if (!p.Hazir || Environment.TickCount - p.Bakis > 400) panelIsi.Set();
            if (p.Hazir) r = p.Kart;
            return p.Hazir;
        }
    }

    static void PanelOku()
    {
        for (;;)
        {
            panelIsi.WaitOne();
            List<IntPtr> l = new List<IntPtr>();
            lock (paneller)
            {
                foreach (IntPtr h in new List<IntPtr>(paneller.Keys))
                    if (Environment.TickCount - paneller[h].Istek > 5000) paneller.Remove(h);
                    else if (!paneller[h].Hazir || Environment.TickCount - paneller[h].Bakis > 400) l.Add(h);
            }
            foreach (IntPtr h in l)
            {
                RECT p, k;
                bool okundu = true;
                lock (paneller) p = paneller[h].Pencere;
                try { k = Kart(h, p); okundu = !Ayni(k, p); } catch { k = p; okundu = false; }
                lock (paneller)
                {
                    Panel a = paneller[h];
                    bool degisti = !a.Hazir || !Ayni(a.Kart, k);
                    a.Bakis = Environment.TickCount;
                    if (!Ayni(a.Pencere, p)) continue;
                    // Panel acilirken icerigi henuz okunamayabilir; olmuyorsa pencerenin tamami gosterilir.
                    a.Hata = okundu ? 0 : a.Hata + 1;
                    if (!okundu && (a.Hazir || a.Hata < 12)) { if (!a.Hazir) panelIsi.Set(); continue; }
                    a.Kart = k; a.Hazir = true;
                    if (degisti) Iste();
                }
            }
            Thread.Sleep(50);
        }
    }

    static RECT Kart(IntPtr h, RECT p)
    {
        System.Windows.Rect tam = new System.Windows.Rect(p.L, p.T, p.R - p.L, p.B - p.T), t = Parcalar(h, tam, 0);
        t.Intersect(tam);
        if (t.IsEmpty || t.Width < 2 || t.Height < 2) return p;
        RECT r;
        r.L = (int)Math.Round(t.Left); r.T = (int)Math.Round(t.Top); r.R = (int)Math.Round(t.Right); r.B = (int)Math.Round(t.Bottom);
        return r;
    }

    static System.Windows.Rect Parcalar(IntPtr h, System.Windows.Rect tam, int derinlik)
    {
        TreeWalker y = TreeWalker.RawViewWalker;
        System.Windows.Rect t = System.Windows.Rect.Empty, liste = System.Windows.Rect.Empty;
        int n = 0;
        for (AutomationElement e = y.GetFirstChild(AutomationElement.FromHandle(h)); e != null && n++ < 60; e = y.GetNextSibling(e))
        {
            System.Windows.Rect b = e.Current.BoundingRectangle;
            if (b.IsEmpty || b.Width < 2 || b.Height < 2 || b.Contains(tam)) continue;
            if (e.Current.AutomationId == "TopLevelRoot") liste = b;
            t.Union(b);
        }
        // Hizli ayarlarin icerigi alt pencerelerdedir.
        if (derinlik < 3)
            for (IntPtr c = FindWindowEx(h, IntPtr.Zero, null, null); t.IsEmpty && c != IntPtr.Zero; c = FindWindowEx(h, c, null, null)) t = Parcalar(c, tam, derinlik + 1);
        // Baslat: arama kutusu ile alt cubugun kenar boslugu panele aittir.
        return liste.IsEmpty ? t : new System.Windows.Rect(liste.X, t.Y - 16, liste.Width, t.Height + 28);
    }

    static string Listele()
    {
        StringBuilder c = new StringBuilder();
        int en = GetSystemMetrics(0), boy = GetSystemMetrics(1), adet = 0;
        // EnumWindows, Baslat menusunu ve o acikken gorev cubugunu vermez; bu yol onden arkaya hepsini verir.
        panelVar = false;
        HashSet<IntPtr> gorulen = new HashSet<IntPtr>();
        for (IntPtr h = FindWindowEx(IntPtr.Zero, IntPtr.Zero, null, null); h != IntPtr.Zero && gorulen.Add(h) && adet < 250; h = FindWindowEx(IntPtr.Zero, h, null, null))
        {
            string s = Satir(h, en, boy);
            if (s != null) { c.Append(s); adet++; }
        }
        return c.Append("S\n").ToString();
    }

    static void Yaz(string s)
    {
        Stream k = kanal;
        if (k == null) return;
        try { byte[] b = Encoding.UTF8.GetBytes(s); k.Write(b, 0, b.Length); }
        catch { try { k.Close(); } catch { } }
    }

    static void Bildir()
    {
        if (!etkin) return;
        guvenli = GuvenliEkran();
        string y = guvenli ? "K\n" : Listele();
        if (y == son) return;
        son = y;
        Yaz(y);
    }

    static void Basla()
    {
        son = "";
        if (!etkin)
        {
            etkin = true;
            // on plan, simge durumu, masaustu degisimi, tasima; olusma, gorunme, sira, yer ve ad degisimi, gizlenme
            foreach (uint[] a in new uint[][] { new uint[] { 3, 3 }, new uint[] { 0x16, 0x17 }, new uint[] { 0x20, 0x20 }, new uint[] { 0x8001, 0x8004 }, new uint[] { 0x800B, 0x800C }, new uint[] { 0x8017, 0x8018 } })
                kancalar.Add(SetWinEventHook(a[0], a[1], IntPtr.Zero, olayAl, 0, 0, 0));
        }
        Bildir();
    }

    static void Dur()
    {
        etkin = false;
        foreach (IntPtr k in kancalar) UnhookWinEvent(k);
        kancalar.Clear();
    }

    // Windows on plani yalniz on plandaki programa degistirtir; onun is parcacigina baglanilir.
    static void OneGetir(IntPtr h)
    {
        IntPtr o = GetForegroundWindow();
        if (!IsWindow(h) || o == h) return;
        uint t = o == IntPtr.Zero ? 0 : GetWindowThreadProcessId(o, IntPtr.Zero), b = GetCurrentThreadId();
        bool bagli = t != 0 && t != b && AttachThreadInput(b, t, true);
        BringWindowToTop(h);
        SetForegroundWindow(h);
        if (bagli) AttachThreadInput(b, t, false);
    }

    static void Baglan()
    {
        int bekle = 2;
        for (;;)
        {
            try
            {
                using (TcpClient c = new TcpClient())
                {
                    c.NoDelay = true;
                    c.Connect(Adres, 80);
                    c.ReceiveTimeout = 10000;    // Mac 2 saniyede bir ses verir
                    c.SendTimeout = 5000;
                    NetworkStream n = c.GetStream();
                    byte[] i = Encoding.ASCII.GetBytes("GET /.kanal HTTP/1.1\r\nHost: " + Adres + "\r\nX-Kanal: 1\r\n\r\n");
                    n.Write(i, 0, i.Length);
                    StreamReader r = new StreamReader(n, Encoding.UTF8);
                    string s = r.ReadLine();
                    if (s != "tamam") throw new IOException();
                    kanal = n; bekle = 2;
                    while ((s = r.ReadLine()) != null)
                    {
                        long no;
                        if (s == "basla") PostThreadMessage(ana, WM_BASLA, IntPtr.Zero, IntPtr.Zero);
                        else if (s == "dur") PostThreadMessage(ana, WM_DUR, IntPtr.Zero, IntPtr.Zero);
                        else if (s.StartsWith("on ") && long.TryParse(s.Substring(3), out no)) PostThreadMessage(ana, WM_ON, new IntPtr(no), IntPtr.Zero);
                    }
                }
            }
            catch { }
            kanal = null;
            PostThreadMessage(ana, WM_DUR, IntPtr.Zero, IntPtr.Zero);
            Thread.Sleep(bekle * 1000);
            bekle = Math.Min(bekle * 2, 30);
        }
    }

    [STAThread]
    static void Main()
    {
        bool ilk;
        using (new Mutex(true, @"Local\MacPencereleri", out ilk))
        {
            if (!ilk) return;
            try { if (!SetProcessDpiAwarenessContext(new IntPtr(-4))) SetProcessDPIAware(); } catch { SetProcessDPIAware(); }
            ana = GetCurrentThreadId();
            SetTimer(IntPtr.Zero, IntPtr.Zero, 250, IntPtr.Zero);
            foreach (ThreadStart i in new ThreadStart[] { Baglan, PanelOku })
            {
                Thread t = new Thread(i); t.IsBackground = true; t.Start();
            }
            MSG m; int sayac = 0;
            while (GetMessage(out m, IntPtr.Zero, 0, 0) > 0)
            {
                if (m.m == WM_ISLE) { Interlocked.Exchange(ref bekliyor, 0); Bildir(); }
                else if (m.m == WM_BASLA) Basla();
                else if (m.m == WM_DUR) Dur();
                else if (m.m == WM_ON) OneGetir(m.w);
                else if (m.m == WM_TIMER)
                {
                    if (++sayac % 8 == 0) Yaz("C\n");
                    // Olay cikarmayan degisiklikler de yakalansin.
                    if (sayac % 4 == 0 || panelVar || GuvenliEkran() != guvenli) Bildir();
                }
                else DispatchMessage(ref m);
            }
        }
    }
}

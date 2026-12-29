// Cozunurlugu makinenin Mac'teki pencere boyuna uydurur. Ayarlar'dan elle secilen cozunurluge, pencere yeniden
// boyutlanana kadar dokunmaz. ekran.cmd kurar; Windows'un kendi C# derleyicisiyle (C# 5) derlenir.
using System;
using System.Runtime.InteropServices;
using System.Threading;

static class EkranBoyutu
{
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct DISPLAY_DEVICE
    {
        public int cb;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string ad;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string aciklama;
        public int bayrak;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string kimlik;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string anahtar;
    }
    [StructLayout(LayoutKind.Sequential)] struct OPENADAPTER { public IntPtr hDc; public uint hAdapter; public long luid; public uint kaynak; }
    [StructLayout(LayoutKind.Sequential)] struct ESCAPE { public uint hAdapter, hDevice, tur, bayrak; public IntPtr veri; public uint boy, baglam; }

    [DllImport("user32", CharSet = CharSet.Unicode)] static extern bool EnumDisplayDevicesW(string d, int i, ref DISPLAY_DEVICE x, int f);
    [DllImport("gdi32", CharSet = CharSet.Unicode)] static extern IntPtr CreateDCW(string s, string ad, IntPtr c, IntPtr d);
    [DllImport("gdi32")] static extern bool DeleteDC(IntPtr h);
    [DllImport("gdi32")] static extern int D3DKMTOpenAdapterFromHdc(ref OPENADAPTER a);
    [DllImport("gdi32")] static extern int D3DKMTEscape(ref ESCAPE e);
    [DllImport("gdi32")] static extern int D3DKMTCloseAdapter(ref uint hAdapter);
    [DllImport("user32")] static extern int GetDisplayConfigBufferSizes(uint f, out uint yol, out uint kip);
    [DllImport("user32")] static extern int QueryDisplayConfig(uint f, ref uint yol, byte[] yollar, ref uint kip, byte[] kipler, IntPtr t);
    [DllImport("user32")] static extern int SetDisplayConfig(uint yol, byte[] yollar, uint kip, byte[] kipler, uint f);

    // Etkin virtio ekran karti; yoksa null.
    static string Kart()
    {
        for (int i = 0; ; i++)
        {
            var d = new DISPLAY_DEVICE();
            d.cb = Marshal.SizeOf(d);
            if (!EnumDisplayDevicesW(null, i, ref d, 0)) return null;
            if ((d.bayrak & 1) != 0 && d.kimlik.StartsWith(@"PCI\VEN_1AF4&DEV_1050", StringComparison.OrdinalIgnoreCase)) return d.ad;
        }
    }

    // Surucuye pencerenin istedigi boyu sorar (viogpudo'nun "ozel cozunurluk" cagrisi): alt 16 bit en, ust 16 bit boy.
    static bool Istenen(string kart, out uint v)
    {
        v = 0;
        IntPtr dc = CreateDCW(null, kart, IntPtr.Zero, IntPtr.Zero);
        if (dc == IntPtr.Zero) return false;
        var a = new OPENADAPTER { hDc = dc };
        int r = D3DKMTOpenAdapterFromHdc(ref a);
        DeleteDC(dc);
        if (r != 0) return false;
        IntPtr b = Marshal.AllocHGlobal(8);
        try
        {
            Marshal.WriteInt16(b, 0, 1);
            Marshal.WriteInt16(b, 2, 4);
            Marshal.WriteInt32(b, 4, 0);
            var e = new ESCAPE { hAdapter = a.hAdapter, veri = b, boy = 8 };
            r = D3DKMTEscape(ref e);
            v = (uint)Marshal.ReadInt32(b, 4);
            return r == 0;
        }
        finally
        {
            Marshal.FreeHGlobal(b);
            D3DKMTCloseAdapter(ref a.hAdapter);
        }
    }

    // Tek etkin ekranin ayarini okur; donen sayi, kipler icinde cozunurlugun yeridir. Okunamazsa -1.
    static int Oku(out byte[] yollar, out uint yol, out byte[] kipler, out uint kip)
    {
        yollar = kipler = null;
        if (GetDisplayConfigBufferSizes(2, out yol, out kip) != 0) return -1;
        yollar = new byte[yol * 72];
        kipler = new byte[kip * 64];
        if (QueryDisplayConfig(2, ref yol, yollar, ref kip, kipler, IntPtr.Zero) != 0 || yol != 1) return -1;
        for (int i = 0; i < kip; i++) if (BitConverter.ToInt32(kipler, i * 64) == 1) return i * 64 + 16;
        return -1;
    }

    // Simdiki cozunurluk, Istenen ile ayni bicimde; okunamazsa 0.
    static uint Simdiki()
    {
        byte[] y, k; uint yn, kn;
        int i = Oku(out y, out yn, out k, out kn);
        return i < 0 ? 0 : (uint)(BitConverter.ToInt32(k, i) & 0xffff | BitConverter.ToInt32(k, i + 4) << 16);
    }

    static bool Uygula(uint v)
    {
        byte[] y, k; uint yn, kn;
        int i = Oku(out y, out yn, out k, out kn);
        if (i < 0) return false;
        BitConverter.GetBytes((int)(v & 0xffff)).CopyTo(k, i);
        BitConverter.GetBytes((int)(v >> 16)).CopyTo(k, i + 4);
        // UYGULA | VERILEN AYAR | GEREKIRSE YAKININI SEC | KAYDET
        return SetDisplayConfig(yn, y, kn, k, 0x80 | 0x20 | 0x400 | 0x200) == 0;
    }

    static void Main()
    {
        bool ilk;
        using (new Mutex(true, @"Local\EkranBoyutu", out ilk))
        {
            if (!ilk) return;
            uint biten = 0, aday = 0, son = 0;
            int bekle = 0, sessiz = 0;
            while (true)
            {
                Thread.Sleep(250);
                if (bekle > 0) { bekle--; continue; }
                try
                {
                    uint v;
                    string kart = Kart();
                    uint simdi = kart == null || !Istenen(kart, out v) ? (v = 0) : Simdiki();
                    if (simdi == 0) { bekle = 8; continue; }
                    if (son == 0) son = simdi;
                    // Ayarlar'dan elle secildi: secimin yol actigi pencere degisikligi dort saniye yok sayilir.
                    if (simdi != son) { son = simdi; sessiz = 16; }
                    if (sessiz > 0) { sessiz--; biten = aday = v; continue; }
                    if (v == biten) continue;
                    // Pencere surukleniyor; boy durulana kadar beklenir.
                    if (v != aday) { aday = v; continue; }
                    if ((v & 0xffff) < 640 || v >> 16 < 400) continue;
                    // Kilit ekraninda reddedilir, sonra yeniden denenir.
                    if (simdi == v || Uygula(v)) { biten = v; son = Simdiki(); } else bekle = 8;
                }
                catch { bekle = 8; }
            }
        }
    }
}

using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace MmeMogette
{
    /// Fenêtre transparente au pixel près (fenêtre « en couches » de Windows) :
    /// on dessine dans une image, Windows l'affiche telle quelle, et les clics passent
    /// à travers les pixels transparents. Sert pour le chat et pour les bulles.
    class FenetreCalque : Form
    {
        const int WS_EX_LAYERED = 0x80000, WS_EX_TOOLWINDOW = 0x80, WS_EX_NOACTIVATE = 0x8000000, WS_EX_TOPMOST = 0x8;

        IntPtr dib = IntPtr.Zero, ecranDC = IntPtr.Zero, memDC = IntPtr.Zero, ancien = IntPtr.Zero, bits = IntPtr.Zero;
        int largeurDib, hauteurDib;
        Bitmap toile;

        /// Image sur laquelle dessiner (pixels prémultipliés), de la taille donnée à Preparer.
        protected Graphics Pinceau { get; private set; }
        public int LargeurToile => largeurDib;
        public int HauteurToile => hauteurDib;

        protected virtual bool Activable => false;

        public FenetreCalque()
        {
            FormBorderStyle = FormBorderStyle.None;
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.Manual;
            TopMost = true;
        }

        protected override CreateParams CreateParams
        {
            get
            {
                var cp = base.CreateParams;
                cp.ExStyle |= WS_EX_LAYERED | WS_EX_TOOLWINDOW | WS_EX_TOPMOST;
                if (!Activable) cp.ExStyle |= WS_EX_NOACTIVATE;
                return cp;
            }
        }

        protected override bool ShowWithoutActivation => !Activable;

        /// Prépare (ou réutilise) une toile de w × h pixels et renvoie le pinceau, effacé.
        protected Graphics Preparer(int w, int h)
        {
            w = Math.Max(1, w); h = Math.Max(1, h);
            if (w != largeurDib || h != hauteurDib || dib == IntPtr.Zero)
            {
                Liberer();
                ecranDC = Natif.GetDC(IntPtr.Zero);
                memDC = Natif.CreateCompatibleDC(ecranDC);
                var info = new Natif.BITMAPINFO();
                info.biSize = Marshal.SizeOf(typeof(Natif.BITMAPINFO));
                info.biWidth = w; info.biHeight = -h; info.biPlanes = 1; info.biBitCount = 32;
                dib = Natif.CreateDIBSection(memDC, ref info, 0, out bits, IntPtr.Zero, 0);
                ancien = Natif.SelectObject(memDC, dib);
                largeurDib = w; hauteurDib = h;
                toile = new Bitmap(w, h, w * 4, PixelFormat.Format32bppPArgb, bits);
                Pinceau = Graphics.FromImage(toile);
                Pinceau.InterpolationMode = InterpolationMode.NearestNeighbor;
                Pinceau.PixelOffsetMode = PixelOffsetMode.Half;
                Pinceau.SmoothingMode = SmoothingMode.None;
                Pinceau.CompositingQuality = CompositingQuality.HighSpeed;
            }
            Pinceau.Clear(Color.Transparent);
            return Pinceau;
        }

        /// Envoie la toile à l'écran, coin haut gauche en (x, y).
        protected void Publier(int x, int y)
        {
            if (dib == IntPtr.Zero) return;
            Pinceau.Flush(FlushIntention.Sync);
            var dst = new Natif.POINT { x = x, y = y };
            var taille = new Natif.SIZE { cx = largeurDib, cy = hauteurDib };
            var src = new Natif.POINT { x = 0, y = 0 };
            var blend = new Natif.BLENDFUNCTION { BlendOp = 0, BlendFlags = 0, SourceConstantAlpha = 255, AlphaFormat = 1 };
            Natif.UpdateLayeredWindow(Handle, ecranDC, ref dst, ref taille, memDC, ref src, 0, ref blend, 2);
            if (Left != x || Top != y || Width != largeurDib || Height != hauteurDib)
                Natif.SetWindowPos(Handle, IntPtr.Zero, x, y, largeurDib, hauteurDib, 0x10 | 0x04 | 0x200);
        }

        /// Repasse au premier plan (une autre fenêtre « toujours visible » peut nous recouvrir).
        public void RemonterDevant()
        {
            if (IsHandleCreated) Natif.SetWindowPos(Handle, new IntPtr(-1), 0, 0, 0, 0, 0x1 | 0x2 | 0x10);
        }

        void Liberer()
        {
            Pinceau?.Dispose(); Pinceau = null;
            toile?.Dispose(); toile = null;
            if (memDC != IntPtr.Zero) { Natif.SelectObject(memDC, ancien); Natif.DeleteDC(memDC); memDC = IntPtr.Zero; }
            if (dib != IntPtr.Zero) { Natif.DeleteObject(dib); dib = IntPtr.Zero; }
            if (ecranDC != IntPtr.Zero) { Natif.ReleaseDC(IntPtr.Zero, ecranDC); ecranDC = IntPtr.Zero; }
        }

        protected override void Dispose(bool disposing)
        {
            Liberer();
            base.Dispose(disposing);
        }
    }

    static class Natif
    {
        [StructLayout(LayoutKind.Sequential)] public struct POINT { public int x, y; }
        [StructLayout(LayoutKind.Sequential)] public struct SIZE { public int cx, cy; }
        [StructLayout(LayoutKind.Sequential, Pack = 1)]
        public struct BLENDFUNCTION { public byte BlendOp, BlendFlags, SourceConstantAlpha, AlphaFormat; }
        [StructLayout(LayoutKind.Sequential)]
        public struct BITMAPINFO
        {
            public int biSize, biWidth, biHeight;
            public short biPlanes, biBitCount;
            public int biCompression, biSizeImage, biXPelsPerMeter, biYPelsPerMeter, biClrUsed, biClrImportant;
            public int bmiColors;
        }

        [DllImport("user32.dll")] public static extern IntPtr GetDC(IntPtr hWnd);
        [DllImport("user32.dll")] public static extern int ReleaseDC(IntPtr hWnd, IntPtr hDC);
        [DllImport("gdi32.dll")] public static extern IntPtr CreateCompatibleDC(IntPtr hDC);
        [DllImport("gdi32.dll")] public static extern bool DeleteDC(IntPtr hdc);
        [DllImport("gdi32.dll")] public static extern IntPtr SelectObject(IntPtr hDC, IntPtr hObject);
        [DllImport("gdi32.dll")] public static extern bool DeleteObject(IntPtr hObject);
        [DllImport("gdi32.dll")]
        public static extern IntPtr CreateDIBSection(IntPtr hdc, ref BITMAPINFO pbmi, uint iUsage, out IntPtr ppvBits, IntPtr hSection, uint dwOffset);
        [DllImport("user32.dll", SetLastError = true)]
        public static extern bool UpdateLayeredWindow(IntPtr hwnd, IntPtr hdcDst, ref POINT pptDst, ref SIZE psize,
            IntPtr hdcSrc, ref POINT pprSrc, int crKey, ref BLENDFUNCTION pblend, int dwFlags);
        [DllImport("user32.dll")]
        public static extern bool SetWindowPos(IntPtr hWnd, IntPtr after, int x, int y, int cx, int cy, uint flags);
        [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
        [DllImport("user32.dll")] public static extern bool DestroyIcon(IntPtr hIcon);
    }
}

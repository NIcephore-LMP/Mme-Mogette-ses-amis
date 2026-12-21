using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Threading;
using System.Windows.Forms;

namespace MmeMogette
{
    static class Program
    {
        public static Icon IconeApp;
        static Bitmap patte;

        [STAThread]
        static void Main()
        {
            // Une seule Mme Mogette à la fois.
            using (var unique = new Mutex(true, "MmeMogetteEtSesAmis", out bool premiere))
            {
                if (!premiere) return;
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                try { IconeApp = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }
                patte = Ressources.Image("MenuPaw.png");
                Application.Run(new App());
            }
        }

        /// L'icône près de l'horloge : la patte, avec le nombre de messages non lus.
        public static Icon IconePatte(int nonLus)
        {
            int taille = SystemInformation.SmallIconSize.Width;
            using (var b = new Bitmap(taille, taille))
            {
                using (var g = Graphics.FromImage(b))
                {
                    g.InterpolationMode = InterpolationMode.NearestNeighbor;
                    g.PixelOffsetMode = PixelOffsetMode.Half;
                    if (patte != null) g.DrawImage(patte, new Rectangle(0, 0, taille, taille));
                    if (nonLus > 0)
                    {
                        g.SmoothingMode = SmoothingMode.AntiAlias;
                        int d = taille * 5 / 8;
                        var r = new Rectangle(taille - d, 0, d, d);
                        using (var fond = new SolidBrush(Color.FromArgb(0xD9, 0x3A, 0x2E))) g.FillEllipse(fond, r);
                        using (var police = new Font("Segoe UI", d * 0.62f, FontStyle.Bold, GraphicsUnit.Pixel))
                        using (var f = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center })
                            g.DrawString(nonLus > 9 ? "9+" : nonLus.ToString(), police, Brushes.White, r, f);
                    }
                }
                return Icon.FromHandle(b.GetHicon());
            }
        }
    }
}

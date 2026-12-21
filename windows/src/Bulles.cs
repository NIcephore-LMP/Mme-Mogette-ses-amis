using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.Windows.Forms;

namespace MmeMogette
{
    /// Bulles et texte en pixel art, dessinés comme sur Mac : 1 pixel = 1 pixel d'art, sans lissage,
    /// avec la même police pixel (lettres exportées depuis l'app Mac).
    static class PixelBulle
    {
        public static readonly Color Encre = Color.FromArgb(0x2C, 0x29, 0x25);
        public static readonly Color Fond = Color.FromArgb(0xF8, 0xF1, 0xE6);
        public static readonly Color Ombre = Color.FromArgb(56, 0, 0, 0);
        public static readonly Color Pseudo = Color.FromArgb(0x85, 0x5A, 0x39);
        public static readonly Color Discret = Color.FromArgb(0x72, 0x65, 0x56);

        public struct Ligne { public string Texte; public Color Couleur; public Ligne(string t, Color c) { Texte = t; Couleur = c; } }

        const int HauteurCellule = 16;

        class Glyphe { public bool[,] Pixels; public int Largeur; }
        static readonly Dictionary<int, Glyphe> glyphes = new Dictionary<int, Glyphe>();
        static readonly Dictionary<string, object> largeurs = (Dictionary<string, object>)Ressources.Meta["police"];

        static Glyphe Lettre(int code)
        {
            if (glyphes.TryGetValue(code, out var g)) return g;
            if (code == 32) g = new Glyphe { Largeur = 3 };
            else if (largeurs.ContainsKey(code.ToString()))
            {
                int l = Convert.ToInt32(largeurs[code.ToString()]);
                g = new Glyphe { Largeur = l };
                using (var img = Ressources.Image($"police/{code}.png"))
                    if (img != null)
                    {
                        g.Pixels = new bool[img.Width, img.Height];
                        for (int y = 0; y < img.Height; y++)
                            for (int x = 0; x < img.Width; x++) g.Pixels[x, y] = img.GetPixel(x, y).A > 127;
                    }
            }
            else g = Dessiner(code);
            glyphes[code] = g;
            return g;
        }

        /// Lettre absente de la police (emoji, autre alphabet) : dessinée par Windows, sans lissage.
        static Glyphe Dessiner(int code)
        {
            string s = char.ConvertFromUtf32(code);
            using (var b = new Bitmap(32, HauteurCellule))
            using (var gr = Graphics.FromImage(b))
            {
                gr.TextRenderingHint = TextRenderingHint.SingleBitPerPixelGridFit;
                gr.Clear(Color.Transparent);
                using (var f = new Font("Segoe UI Symbol", 11f, FontStyle.Regular, GraphicsUnit.Pixel))
                    gr.DrawString(s, f, Brushes.Black, 2, 0);
                int x0 = 32, x1 = -1;
                for (int y = 0; y < HauteurCellule; y++)
                    for (int x = 0; x < 32; x++)
                        if (b.GetPixel(x, y).A > 127) { x0 = Math.Min(x0, x); x1 = Math.Max(x1, x); }
                if (x1 < x0) return new Glyphe { Largeur = 3 };
                var g = new Glyphe { Largeur = x1 - x0 + 1, Pixels = new bool[x1 - x0 + 1, HauteurCellule] };
                for (int y = 0; y < HauteurCellule; y++)
                    for (int x = x0; x <= x1; x++) g.Pixels[x - x0, y] = b.GetPixel(x, y).A > 127;
                return g;
            }
        }

        static IEnumerable<int> Codes(string s)
        {
            for (int i = 0; i < s.Length; i++)
            {
                if (char.IsHighSurrogate(s[i]) && i + 1 < s.Length) { yield return char.ConvertToUtf32(s[i], s[i + 1]); i++; }
                else if (char.IsSurrogate(s[i]) || s[i] == '\uFE0F' || s[i] == '\u200D') continue;
                else yield return s[i];
            }
        }

        public static int Mesurer(string s)
        {
            int total = 0, n = 0;
            foreach (int c in Codes(s)) { total += Lettre(c).Largeur + 1; n++; }
            return n == 0 ? 0 : total - 1;
        }

        /// Coupe un texte en lignes d'au plus `largeur` pixels.
        public static List<string> Couper(string texte, int largeur)
        {
            var lignes = new List<string>();
            foreach (var paragraphe in texte.Replace("\r", "").Split('\n'))
            {
                string courante = "";
                foreach (var mot in paragraphe.Split(' '))
                {
                    string essai = courante.Length == 0 ? mot : courante + " " + mot;
                    if (Mesurer(essai) <= largeur) { courante = essai; continue; }
                    if (courante.Length > 0) lignes.Add(courante);
                    string reste = mot;
                    while (Mesurer(reste) > largeur && reste.Length > 1)
                    {
                        int n = reste.Length;
                        while (n > 1 && Mesurer(reste.Substring(0, n)) > largeur) n--;
                        lignes.Add(reste.Substring(0, n));
                        reste = reste.Substring(n);
                    }
                    courante = reste;
                }
                lignes.Add(courante);
            }
            return lignes;
        }

        /// Dessine une bulle (bord d'un pixel, coins en escalier, ombre, petite queue vers le bas).
        public static Bitmap Bulle(List<Ligne> lignes, int largeurMin = 40)
        {
            const int interligne = 12, marge = 6, queueH = 5;
            int plusLarge = 0;
            foreach (var l in lignes) plusLarge = Math.Max(plusLarge, Mesurer(l.Texte));
            int w = Math.Max(largeurMin, plusLarge + marge * 2);
            int corpsH = lignes.Count * interligne + marge * 2 - 2;
            int W = w + 2, H = corpsH + queueH + 2;
            var b = new Bitmap(W, H, PixelFormat.Format32bppArgb);
            using (var g = Graphics.FromImage(b))
            {
                g.Clear(Color.Transparent);
                g.CompositingMode = CompositingMode.SourceCopy;
                void Remplir(int x, int y, int rw, int rh, Color c) { if (rw > 0 && rh > 0) using (var br = new SolidBrush(c)) g.FillRectangle(br, x, y, rw, rh); }
                void Forme(int x, int y, int rw, int rh, Color c)
                {
                    Remplir(x + 2, y, rw - 4, rh, c);
                    Remplir(x, y + 2, rw, rh - 4, c);
                    Remplir(x + 1, y + 1, rw - 2, rh - 2, c);
                }
                int qx = Math.Max(6, Math.Min(w - 9, w / 2 - 3));
                void Pointe(int dx, int dy, Color c)
                {
                    for (int i = 0; i < queueH; i++)
                    {
                        int largeur = Math.Max(1, 6 - i);
                        Remplir(qx + dx + i / 2, corpsH + i + dy, largeur - i / 2, 1, c);
                    }
                }
                // Ombre (décalée de 2 pixels), contour, intérieur.
                Forme(2, 2, w, corpsH, Ombre);
                Pointe(2, 2, Ombre);
                g.CompositingMode = CompositingMode.SourceCopy;
                Forme(0, 0, w, corpsH, Encre);
                Pointe(0, 0, Encre);
                Forme(1, 1, w - 2, corpsH - 2, Fond);
                Remplir(qx + 1, corpsH - 1, 4, 2, Fond);
                for (int i = 0; i < queueH - 2; i++)
                    Remplir(qx + 1 + i / 2 + 1, corpsH + 1 + i, Math.Max(1, 3 - i), 1, Fond);
            }
            // Texte, pixel par pixel.
            for (int i = 0; i < lignes.Count; i++)
            {
                int cx = marge, haut = marge - 3 + i * interligne;
                foreach (int code in Codes(lignes[i].Texte))
                {
                    var gl = Lettre(code);
                    if (gl.Pixels != null)
                        for (int y = 0; y < gl.Pixels.GetLength(1); y++)
                            for (int x = 0; x < gl.Pixels.GetLength(0); x++)
                                if (gl.Pixels[x, y] && cx + x < W && haut + y >= 0 && haut + y < H)
                                    b.SetPixel(cx + x, haut + y, lignes[i].Couleur);
                    cx += gl.Largeur + 1;
                }
            }
            return b;
        }
    }

    /// Petite fenêtre qui affiche une bulle au-dessus du chat ; un clic la ferme.
    class FenetreBulle : FenetreCalque
    {
        public event Action Clic;
        Bitmap image;
        int facteur = 2;

        public void Afficher(Bitmap bulle, int facteur)
        {
            this.facteur = facteur;
            image?.Dispose();
            image = Sprites.Agrandir(bulle, bulle.Width * facteur, bulle.Height * facteur);
            bulle.Dispose();
        }

        /// Place la pointe de la bulle juste au-dessus du point donné (coordonnées écran), sans sortir de l'écran.
        public void Placer(Point pointe)
        {
            if (image == null) return;
            var ecran = Screen.FromPoint(pointe).Bounds;
            int x = pointe.X - image.Width / 2;
            x = Math.Min(Math.Max(x, ecran.Left + 4), ecran.Right - image.Width - 4);
            int y = Math.Max(ecran.Top, pointe.Y - image.Height);
            var g = Preparer(image.Width, image.Height);
            g.DrawImage(image, new Rectangle(0, 0, image.Width, image.Height));
            Publier(x, y);
            if (!Visible) Show();
        }

        protected override void OnMouseDown(MouseEventArgs e) { base.OnMouseDown(e); Clic?.Invoke(); }
    }

    /// Bulle de saisie : on tape directement dans la bulle. Entrée envoie, Échap ferme.
    class BulleSaisie : FenetreBulle
    {
        protected override bool Activable => true;
        public string Texte { get; private set; } = "";
        public event Action<string> Envoi;
        public event Action Fermer;
        public event Action Change;

        public BulleSaisie() { KeyPreview = true; }

        public void Ouvrir()
        {
            Texte = "";
            Change?.Invoke();
            Show();
            Activate();
            Natif.SetForegroundWindow(Handle);
            Focus();
        }

        protected override void OnKeyDown(KeyEventArgs e)
        {
            if (e.KeyCode == Keys.Enter)
            {
                var t = Texte.Trim();
                if (t.Length > 0) Envoi?.Invoke(t); else Fermer?.Invoke();
                e.SuppressKeyPress = true;
            }
            else if (e.KeyCode == Keys.Escape) { Fermer?.Invoke(); e.SuppressKeyPress = true; }
            else if (e.KeyCode == Keys.Back)
            {
                if (Texte.Length > 0)
                {
                    int n = Texte.Length - 1;
                    if (n > 0 && char.IsLowSurrogate(Texte[n])) n--;
                    Texte = Texte.Substring(0, n);
                    Change?.Invoke();
                }
                e.SuppressKeyPress = true;
            }
            else if (e.Control && e.KeyCode == Keys.V)
            {
                if (Clipboard.ContainsText()) Ajouter(Clipboard.GetText().Replace("\r", "").Replace("\n", " "));
                e.SuppressKeyPress = true;
            }
            base.OnKeyDown(e);
        }

        protected override void OnKeyPress(KeyPressEventArgs e)
        {
            if (!char.IsControl(e.KeyChar)) Ajouter(e.KeyChar.ToString());
            e.Handled = true;
            base.OnKeyPress(e);
        }

        void Ajouter(string s)
        {
            Texte += s;
            if (Texte.Length > 280) Texte = Texte.Substring(0, 280);
            Change?.Invoke();
        }

        protected override void OnDeactivate(EventArgs e)
        {
            base.OnDeactivate(e);
            if (Texte.Length == 0) Fermer?.Invoke();
        }
    }
}

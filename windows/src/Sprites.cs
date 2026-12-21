using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Reflection;
using System.Web.Script.Serialization;

namespace MmeMogette
{
    enum Anim { sit, blink, walk, run, stretch, sleep, rear, back, lick, crouch, paw }

    /// Images intégrées à l'exe (exportées depuis l'app Mac : pixel art, palette V2).
    static class Ressources
    {
        static readonly Dictionary<string, string> noms = new Dictionary<string, string>();

        static Ressources()
        {
            foreach (var n in Assembly.GetExecutingAssembly().GetManifestResourceNames())
                noms[n.Replace('\\', '/')] = n;
        }

        public static Stream Flux(string nom) =>
            noms.TryGetValue(nom, out var vrai) ? Assembly.GetExecutingAssembly().GetManifestResourceStream(vrai) : null;

        public static Bitmap Image(string nom)
        {
            using (var f = Flux(nom))
            {
                if (f == null) return null;
                using (var tmp = new Bitmap(f)) return new Bitmap(tmp); // copie : le flux peut être fermé
            }
        }

        public static string Texte(string nom)
        {
            using (var f = Flux(nom)) using (var r = new StreamReader(f)) return r.ReadToEnd();
        }

        static Dictionary<string, object> meta;
        public static Dictionary<string, object> Meta =>
            meta ?? (meta = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(Texte("meta.json")));
    }

    class Compagnon
    {
        public string Id, Nom;
        public static readonly List<Compagnon> Tous = new List<Compagnon>();

        static Compagnon()
        {
            foreach (Dictionary<string, object> c in (System.Collections.ArrayList)Ressources.Meta["compagnons"])
                Tous.Add(new Compagnon { Id = (string)c["id"], Nom = (string)c["nom"] });
        }

        public static Compagnon Trouver(string id) => Tous.Find(c => c.Id == id) ?? Tous[0];
    }

    /// Les images d'un compagnon, agrandies une fois pour toutes à la taille d'affichage
    /// (au plus proche voisin, pour garder les pixels nets), dans les deux sens.
    class Sprites
    {
        public readonly string Id;
        public readonly int UnitPixels, ArtHeight;
        public readonly bool IsCustom;
        readonly Dictionary<Anim, Bitmap[]> sources = new Dictionary<Anim, Bitmap[]>();
        readonly Dictionary<Anim, Bitmap[]> droite = new Dictionary<Anim, Bitmap[]>();
        readonly Dictionary<Anim, Bitmap[]> gauche = new Dictionary<Anim, Bitmap[]>();
        public static Bitmap PeloteSource = Ressources.Image("yarn.png");
        public static Bitmap CoeurSource = Ressources.Image("heart.png");
        public static Bitmap ZzzSource = Ressources.Image("zee.png");
        public Bitmap Pelote, Coeur, Zzz;
        public double Echelle { get; private set; } = -1; // pixels écran par unité d'art

        public const int W = 56, H = 46;

        public Sprites(string id)
        {
            Id = id;
            Dictionary<string, object> c = null;
            foreach (Dictionary<string, object> x in (System.Collections.ArrayList)Ressources.Meta["compagnons"])
                if ((string)x["id"] == id) c = x;
            UnitPixels = Convert.ToInt32(c["unitPixels"]);
            ArtHeight = Convert.ToInt32(c["artHeight"]);
            IsCustom = Convert.ToBoolean(c["isCustom"]);
            var frames = (Dictionary<string, object>)c["frames"];
            foreach (Anim a in Enum.GetValues(typeof(Anim)))
            {
                int n = Convert.ToInt32(frames[a.ToString()]);
                var liste = new Bitmap[n];
                for (int i = 0; i < n; i++) liste[i] = Ressources.Image($"{id}/{a}_{i}.png");
                sources[a] = liste;
            }
        }

        public int Nombre(Anim a) => sources[a].Length;

        public Bitmap Image(Anim a, int index, bool versLaDroite)
        {
            var liste = (versLaDroite ? droite : gauche)[a];
            int n = liste.Length;
            return liste[((index % n) + n) % n];
        }

        /// Largeur (en pixels écran) d'une image source une fois affichée.
        public int Afficher(int pixelsSource) => (int)Math.Round(pixelsSource / (double)UnitPixels * Echelle);

        /// Recalcule toutes les images pour une échelle donnée (pixels écran par unité d'art).
        public void Redimensionner(double echelle)
        {
            if (Math.Abs(echelle - Echelle) < 0.001) return;
            Echelle = echelle;
            foreach (var kv in sources)
            {
                var d = new Bitmap[kv.Value.Length];
                var g = new Bitmap[kv.Value.Length];
                for (int i = 0; i < d.Length; i++)
                {
                    var src = kv.Value[i];
                    d[i] = Agrandir(src, Afficher(src.Width), Afficher(src.Height));
                    g[i] = (Bitmap)d[i].Clone();
                    g[i].RotateFlip(RotateFlipType.RotateNoneFlipX);
                }
                droite[kv.Key] = d; gauche[kv.Key] = g;
            }
            // Pelote : 11 unités ; cœur et Z : 1 pixel = 1 unité, un peu plus gros.
            Pelote = Agrandir(PeloteSource, (int)Math.Round(11 * echelle), (int)Math.Round(11 * echelle));
            Coeur = Agrandir(CoeurSource, (int)Math.Round(CoeurSource.Width * echelle * 1.4), (int)Math.Round(CoeurSource.Height * echelle * 1.4));
            Zzz = Agrandir(ZzzSource, (int)Math.Round(ZzzSource.Width * echelle * 1.4), (int)Math.Round(ZzzSource.Height * echelle * 1.4));
        }

        public static Bitmap Agrandir(Bitmap src, int w, int h)
        {
            var b = new Bitmap(Math.Max(1, w), Math.Max(1, h), PixelFormat.Format32bppPArgb);
            using (var g = Graphics.FromImage(b))
            {
                g.InterpolationMode = InterpolationMode.NearestNeighbor;
                g.PixelOffsetMode = PixelOffsetMode.Half;
                g.CompositingMode = CompositingMode.SourceCopy;
                g.DrawImage(src, new Rectangle(0, 0, b.Width, b.Height), 0, 0, src.Width, src.Height, GraphicsUnit.Pixel);
            }
            return b;
        }
    }
}

using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;

namespace MmeMogette
{
    enum Etat { Assis, Marche, Etirement, Sommeil, Chasse, Caresse, Debout, SurLeDos, Toilette, PatteTendue }

    /// Le cerveau du chat : la même machine à états que sur Mac.
    /// Coordonnées « vers le haut » : y = 0 au ras de la barre des tâches. Distances en pixels écran.
    class Chat
    {
        static readonly Random hasard = new Random();
        static double Hasard(double a, double b) => a + hasard.NextDouble() * (b - a);

        public Sprites Sprites { get; private set; }
        public double Echelle { get; private set; } = 4;       // pixels écran par unité d'art
        double min = 0, max = 800;                              // plage de promenade (centre du chat)

        public double X { get; private set; } = 300;
        double bond, vitesseBond;
        bool versLaDroite = true;

        public Etat Etat { get; private set; } = Etat.Assis;
        double ecoule, duree = 3, horloge, clin = 3, clignement, zDans, eveille, distanceMarche, accroupi;
        Etat apresEtirement = Etat.Assis;
        double cibleX;
        public Etat? PoseBloquee { get; private set; }

        Pelote pelote;
        readonly List<Particule> particules = new List<Particule>();

        const double vitesseMarche = 21, foulee = 14, vitesseCourse = 130;

        class Particule { public Bitmap Image; public double X, Y, Vx, Vy, Vie, VieMax; }

        public Chat(Sprites s) { Sprites = s; Entrer(Etat.Assis); }

        public void Utiliser(Sprites s) => Sprites = s;

        /// Rectangle du chat (coordonnées « vers le haut ») pour les bulles.
        public RectangleF Cadre
        {
            get
            {
                var img = Sprites.Image(ImageCourante(), indexCourant, versLaDroite);
                return new RectangleF((float)(X - img.Width / 2.0), (float)bond, img.Width, img.Height);
            }
        }

        public void Configurer(double echelle, double gauche, double droite)
        {
            Echelle = echelle;
            Sprites.Redimensionner(echelle);
            double demi = Sprites.Image(Anim.sit, 0, true).Width / 2.0;
            min = gauche + demi; max = Math.Max(min, droite - demi);
            X = Borner(X); cibleX = Borner(cibleX);
            if (pelote != null) pelote.Echelle = echelle;
        }

        double Borner(double v) => Math.Min(Math.Max(v, min), max);

        // Commandes (menu, clic)
        public void Bloquer(Etat? pose) { PoseBloquee = pose; Entrer(pose ?? Etat.Assis); }
        public void Jouer() => Entrer(Etat.Chasse);
        public void Sieste() => Entrer(Etat.Sommeil);
        public void Etirer() { apresEtirement = Etat.Assis; Entrer(Etat.Etirement); }
        public void Promener() => Entrer(Etat.Marche);
        public void SeLever() => Entrer(Etat.Debout);
        public void SeRouler() => Entrer(Etat.SurLeDos);
        public void DonnerPatte() => Entrer(Etat.PatteTendue);
        public void FaireToilette() => Entrer(Etat.Toilette);

        public void Caresser()
        {
            Envoler(Sprites.Coeur);
            if (PoseBloquee != null) return;
            switch (Etat)
            {
                case Etat.Sommeil: apresEtirement = Etat.Assis; Entrer(Etat.Etirement); break;
                case Etat.SurLeDos: duree = Math.Max(duree, ecoule + 4); break;
                case Etat.Chasse: break;
                default: if (hasard.NextDouble() < 0.3) Entrer(Etat.SurLeDos); else Entrer(Etat.Caresse); break;
            }
        }

        void Entrer(Etat e)
        {
            if (Etat == Etat.Chasse && e != Etat.Chasse) pelote?.Partir();
            Etat = e; ecoule = 0; horloge = 0;
            switch (e)
            {
                case Etat.Assis: duree = Hasard(3, 8); break;
                case Etat.Marche:
                    distanceMarche = 0;
                    double etendue = max - min;
                    double t = Hasard(min, max);
                    if (Math.Abs(t - X) < Math.Min(110 * Echelle, etendue / 3))
                        t = X < min + etendue / 2 ? max - Hasard(0, etendue / 4) : min + Hasard(0, etendue / 4);
                    cibleX = t; versLaDroite = cibleX > X; duree = double.PositiveInfinity; break;
                case Etat.Etirement: duree = Sprites.IsCustom ? 3.4 : 2.2; break;
                case Etat.PatteTendue: duree = 1.8; break;
                case Etat.Toilette: duree = Hasard(3, 6); break;
                case Etat.Sommeil: duree = Hasard(25, 70); zDans = 1; break;
                case Etat.Chasse:
                    duree = Hasard(12, 18);
                    if (pelote == null || pelote.SenVa)
                    {
                        double dir = versLaDroite ? 1 : -1;
                        double depart = X + dir * 160 * Echelle;
                        if (depart < min || depart > max) depart = X - dir * 160 * Echelle;
                        pelote = new Pelote(Echelle, Borner(depart));
                    }
                    break;
                case Etat.Caresse: duree = 1.8; break;
                case Etat.Debout: duree = Hasard(2.2, 3.5); break;
                case Etat.SurLeDos: duree = Hasard(6, 14); break;
            }
            if (PoseBloquee == e) duree = double.PositiveInfinity;
        }

        void Suivant()
        {
            double r = hasard.NextDouble();
            if (eveille > 150 && r < 0.4) { Entrer(Etat.Sommeil); return; }
            if (r < 0.50) Entrer(Etat.Marche);
            else if (r < 0.62) { apresEtirement = Etat.Marche; Entrer(Etat.Etirement); }
            else if (r < 0.67) Entrer(Etat.Chasse);
            else if (r < 0.73) Entrer(Etat.Sommeil);
            else if (r < 0.79) Entrer(Etat.Debout);
            else if (r < 0.85) Entrer(Etat.SurLeDos);
            else if (r < 0.92) Entrer(Etat.Toilette);
            else if (r < 0.96) Entrer(Etat.PatteTendue);
            else Entrer(Etat.Assis);
        }

        public void Avancer(double dt)
        {
            ecoule += dt; horloge += dt;
            eveille = Etat == Etat.Sommeil ? 0 : eveille + dt;
            switch (Etat)
            {
                case Etat.Assis: if (ecoule > duree) Suivant(); break;
                case Etat.Marche:
                    {
                        double reste = Math.Abs(cibleX - X) / Echelle;
                        double debut = Math.Min(1, 0.3 + ecoule / 0.22);
                        double fin = Math.Min(1, Math.Max(0.3, Math.Sqrt(reste / 3)));
                        double pas = vitesseMarche * Math.Min(debut, fin) * Echelle * dt;
                        distanceMarche += Math.Min(reste, pas / Echelle);
                        if (Math.Abs(cibleX - X) <= pas) { X = cibleX; Entrer(Etat.Assis); }
                        else X += cibleX > X ? pas : -pas;
                        break;
                    }
                case Etat.Etirement: if (ecoule > duree) Entrer(apresEtirement); break;
                case Etat.Sommeil:
                    zDans -= dt;
                    if (zDans <= 0) { Envoler(Sprites.Zzz); zDans = 1.8; }
                    if (ecoule > duree) { apresEtirement = Etat.Assis; Entrer(Etat.Etirement); }
                    break;
                case Etat.Chasse: Chasser(dt); break;
                case Etat.Caresse: case Etat.Debout: case Etat.Toilette: case Etat.PatteTendue: if (ecoule > duree) Entrer(Etat.Assis); break;
                case Etat.SurLeDos: if (ecoule > duree) { apresEtirement = Etat.Assis; Entrer(Etat.Etirement); } break;
            }

            if (bond > 0 || vitesseBond > 0)
            {
                vitesseBond -= 600 * Echelle * dt;
                bond += vitesseBond * dt;
                if (bond <= 0) { bond = 0; vitesseBond = 0; }
            }

            clin -= dt;
            if (clin <= 0) { clignement = 0.15; clin = Hasard(2.5, 6); }
            clignement = Math.Max(0, clignement - dt);

            pelote?.Avancer(dt, min, max);
            if (pelote != null && pelote.Partie) pelote = null;

            foreach (var p in particules)
            {
                p.Vie += dt;
                p.X += p.Vx * dt + Math.Sin(p.Vie * 6) * Echelle * 0.2;
                p.Y += p.Vy * dt;
            }
            particules.RemoveAll(p => p.Vie >= p.VieMax);
        }

        void Chasser(double dt)
        {
            if (pelote == null || ecoule > duree) { Entrer(Etat.Assis); return; }
            double dx = pelote.X - X;
            double portee = 26 * Echelle;
            if (Math.Abs(dx) > portee)
            {
                versLaDroite = dx > 0;
                double pas = vitesseCourse * Echelle * dt;
                X += dx > 0 ? Math.Min(pas, dx - portee) : Math.Max(-pas, dx + portee);
            }
            else if (bond == 0 && accroupi <= 0)
            {
                versLaDroite = dx > 0;
                accroupi = 0.55;
            }
            else if (accroupi > 0)
            {
                accroupi -= dt;
                if (accroupi > 0) return;
                vitesseBond = 85 * Echelle;
                bond = 0.01;
                pelote.Fuir(X);
            }
            X = Borner(X);
        }

        void Envoler(Bitmap image)
        {
            if (image == null) return;
            double tete = X + (versLaDroite ? 1 : -1) * Sprites.W * Echelle * 0.3;
            particules.Add(new Particule
            {
                Image = image, X = tete, Y = Sprites.ArtHeight * Echelle + bond,
                Vx = (versLaDroite ? 1 : -1) * 4 * Echelle, Vy = 12 * Echelle, VieMax = 1.6
            });
        }

        int indexCourant;

        Anim ImageCourante()
        {
            indexCourant = 0;
            switch (Etat)
            {
                case Etat.Assis:
                    if (clignement > 0) return Anim.blink;
                    indexCourant = (int)(horloge / 0.22); return Anim.sit;
                case Etat.Caresse: return Anim.blink;
                case Etat.Marche:
                    indexCourant = (int)(distanceMarche / foulee * Sprites.Nombre(Anim.walk)); return Anim.walk;
                case Etat.PatteTendue:
                    double levee = Math.Min(ecoule / 0.60, (duree - ecoule) / 0.60);
                    int etape = (int)(Math.Max(0, Math.Min(1, levee)) * Sprites.Nombre(Anim.paw));
                    if (etape == 0) return Anim.sit;
                    indexCourant = etape - 1;
                    return Anim.paw;
                case Etat.Toilette: indexCourant = (int)(horloge / 0.16); return Anim.lick;
                case Etat.Etirement:
                    {
                        int n = Sprites.Nombre(Anim.stretch);
                        indexCourant = PoseBloquee == Etat.Etirement ? n / 2 : Math.Min(n - 1, (int)(ecoule / duree * n));
                        return Anim.stretch;
                    }
                case Etat.Sommeil: indexCourant = (int)(horloge / 0.45); return Anim.sleep;
                case Etat.Debout: indexCourant = (int)(horloge / (Sprites.IsCustom ? 0.16 : 0.35)); return Anim.rear;
                case Etat.SurLeDos: indexCourant = (int)(horloge / 0.3); return Anim.back;
                default: // chasse
                    if (bond > 0) { indexCourant = Sprites.IsCustom ? 0 : 2; return Anim.run; }
                    if (accroupi > 0) { indexCourant = (int)(horloge / 0.09); return Anim.crouch; }
                    if (pelote != null && Math.Abs(pelote.X - X) <= 26 * Echelle + 1) { indexCourant = (int)(horloge / 0.22); return Anim.sit; }
                    indexCourant = (int)(horloge / (Sprites.IsCustom ? 0.09 : 0.07)); return Anim.run;
            }
        }

        /// Partie horizontale de l'écran occupée par la scène (chat, pelote et ficelle, cœurs) : on ne redessine que celle-là.
        public (int gauche, int droite) Etendue()
        {
            double l = X - Sprites.W * Echelle * 0.75, r = X + Sprites.W * Echelle * 0.75;
            if (pelote != null && !pelote.Partie)
            {
                l = Math.Min(l, pelote.X - 85 * Echelle); r = Math.Max(r, pelote.X + 85 * Echelle);
            }
            foreach (var p in particules) { l = Math.Min(l, p.X - 10 * Echelle); r = Math.Max(r, p.X + 10 * Echelle); }
            return ((int)Math.Floor(l), (int)Math.Ceiling(r));
        }

        /// Dessine la scène dans une toile de hauteur h (le sol est en bas, relevé de `sol` pixels).
        public void Dessiner(Graphics g, int h, int sol, int decalage = 0)
        {
            g.ResetTransform();
            g.TranslateTransform(-decalage, 0);
            int Y(double yHaut) => (int)Math.Round(h - sol - yHaut);
            var anim = ImageCourante();
            var img = Sprites.Image(anim, indexCourant, versLaDroite);
            g.DrawImage(img, new Rectangle((int)Math.Round(X - img.Width / 2.0), Y(Math.Round(bond)) - img.Height, img.Width, img.Height));
            pelote?.Dessiner(g, Y, Sprites.Pelote);
            foreach (var p in particules)
            {
                float a = (float)Math.Max(0, 1 - p.Vie / p.VieMax);
                using (var attr = new ImageAttributes())
                {
                    attr.SetColorMatrix(new ColorMatrix { Matrix33 = a });
                    var r = new Rectangle((int)Math.Round(p.X - p.Image.Width / 2.0), Y(p.Y) - p.Image.Height / 2, p.Image.Width, p.Image.Height);
                    g.DrawImage(p.Image, r, 0, 0, p.Image.Width, p.Image.Height, GraphicsUnit.Pixel, attr);
                }
            }
        }
    }

    /// Une pelote bleue qui roule en traînant sa ficelle.
    class Pelote
    {
        static readonly Random hasard = new Random();
        static double Hasard(double a, double b) => a + hasard.NextDouble() * (b - a);

        public double Echelle;
        public double X { get; private set; }
        double vx, horloge, changeDans, fondu = 1;
        public bool SenVa { get; private set; }
        public bool Partie { get; private set; }

        public Pelote(double echelle, double x) { Echelle = echelle; X = x; }

        public void Fuir(double xChat)
        {
            double dir = X >= xChat ? 1 : -1;
            vx = dir * Hasard(160, 240) * Echelle;
            changeDans = Hasard(0.5, 1.0);
        }

        public void Partir() => SenVa = true;

        public void Avancer(double dt, double min, double max)
        {
            if (Partie) return;
            horloge += dt; changeDans -= dt;
            if (!SenVa && changeDans <= 0)
            {
                double r = hasard.NextDouble();
                double v = Hasard(50, 170) * Echelle;
                vx = r < 0.2 ? 0 : (r < 0.6 ? v : -v);
                changeDans = Hasard(0.5, 1.6);
            }
            X += vx * dt;
            if (!SenVa)
            {
                if (X < min) { X = min; vx = Math.Abs(vx); }
                if (X > max) { X = max; vx = -Math.Abs(vx); }
            }
            else
            {
                fondu -= dt * 1.5;
                if (fondu <= 0) Partie = true;
            }
        }

        public void Dessiner(Graphics g, Func<double, int> Y, Bitmap image)
        {
            if (Partie || image == null) return;
            double w = image.Width;
            double rebond = Math.Abs(vx) > 1 ? Math.Abs(Math.Sin(horloge * 9)) * Echelle * 1.5 : 0;
            int alpha = (int)(Math.Max(0, Math.Min(1, fondu)) * 255);

            // La ficelle traîne derrière la pelote, en ondulant.
            double arriere = vx >= 0 ? -1 : 1;
            double depart = X + arriere * w * 0.4;
            var points = new List<Point> { new Point((int)depart, Y(rebond + w * 0.3)) };
            for (int i = 1; i <= 14; i++)
            {
                double t = i / 14.0;
                double px = depart + arriere * t * 70 * Echelle;
                double py = Echelle * 0.5 + Math.Abs(Math.Sin(t * 7 + horloge * 6)) * Echelle * 1.5 * (1 - t * 0.5);
                points.Add(new Point((int)px, Y(py)));
            }
            using (var stylo = new Pen(Color.FromArgb(alpha, 0x3A, 0x6C, 0xC2), (float)Math.Max(1, Echelle * 0.5)))
                g.DrawLines(stylo, points.ToArray());

            var r = new Rectangle((int)Math.Round(X - w / 2), Y(Math.Round(rebond)) - image.Height, image.Width, image.Height);
            if (alpha >= 255) g.DrawImage(image, r);
            else using (var attr = new ImageAttributes())
                {
                    attr.SetColorMatrix(new ColorMatrix { Matrix33 = alpha / 255f });
                    g.DrawImage(image, r, 0, 0, image.Width, image.Height, GraphicsUnit.Pixel, attr);
                }
        }
    }
}

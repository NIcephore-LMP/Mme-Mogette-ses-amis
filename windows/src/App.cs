using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Globalization;
using System.Reflection;
using System.Windows.Forms;
using Microsoft.Win32;

namespace MmeMogette
{
    /// La fenêtre transparente où vit le chat, posée sur la barre des tâches.
    class FenetreChat : FenetreCalque
    {
        public event Action Clic, DoubleClic;
        protected override void OnMouseDown(MouseEventArgs e)
        {
            base.OnMouseDown(e);
            if (e.Button != MouseButtons.Left) return;
            if (e.Clicks >= 2) DoubleClic?.Invoke(); else Clic?.Invoke();
        }

        /// Ne dessine que la bande où se trouve la scène (moins de travail que toute la largeur de l'écran).
        public void Rendre(Chat chat, Rectangle zone)
        {
            var (l, r) = chat.Etendue();
            l = Math.Max(0, l); r = Math.Min(zone.Width, r);
            // Largeur arrondie par paliers : la toile n'est pas recréée à chaque image.
            int largeur = Math.Min(zone.Width, ((r - l) / 64 + 2) * 64);
            if (l + largeur > zone.Width) l = Math.Max(0, zone.Width - largeur);
            var g = Preparer(largeur, zone.Height);
            chat.Dessiner(g, zone.Height, 0, l);
            Publier(zone.X + l, zone.Y);
        }
    }

    /// L'application : le chat, l'icône près de l'horloge (la patte) et son menu, la messagerie en bulles.
    class App : ApplicationContext
    {
        readonly FenetreChat fenetre = new FenetreChat();
        readonly NotifyIcon icone = new NotifyIcon();
        readonly ContextMenuStrip menu = new ContextMenuStrip();
        readonly Timer horloge = new Timer { Interval = 33 };
        readonly Stopwatch chrono = Stopwatch.StartNew();
        double dernierTick;
        readonly Dictionary<string, Sprites> bibliotheques = new Dictionary<string, Sprites>();
        Compagnon compagnon = Compagnon.Trouver(Reglages.Texte("companion", "mogette"));
        readonly Chat chat;
        Rectangle zone;          // fenêtre du chat, en pixels écran
        string geometrie = "";
        double verifGeometrie;
        bool chatVisible = true;

        readonly Messagerie messagerie = new Messagerie();
        readonly FenetreBulle bulleMessage = new FenetreBulle();
        readonly BulleSaisie bulleSaisie = new BulleSaisie();
        Message bulleAffichee;
        DateTime? bullePersoJusqua;
        string reponseA;
        FenetreHistorique historique;
        const int largeurTexte = 150;

        static readonly (string nom, string cle, Etat? etat)[] poses =
        {
            ("Libre (ne pas bloquer)", "", null),
            ("Assis", "sitting", Etat.Assis),
            ("Endormi", "sleeping", Etat.Sommeil),
            ("Debout", "rearing", Etat.Debout),
            ("Sur le dos", "lounging", Etat.SurLeDos),
            ("Patte tendue", "offeringPaw", Etat.PatteTendue),
            ("En train de faire sa toilette", "grooming", Etat.Toilette),
            ("Étiré", "stretching", Etat.Etirement),
        };

        double TailleChoisie
        {
            get { var v = Reglages.Nombre("sizeFactor", 1); return v > 0 ? v : 1; }
            set => Reglages.Mettre("sizeFactor", value);
        }

        Sprites SpritesCourants
        {
            get
            {
                if (!bibliotheques.TryGetValue(compagnon.Id, out var s)) bibliotheques[compagnon.Id] = s = new Sprites(compagnon.Id);
                return s;
            }
        }

        public App()
        {
            chat = new Chat(SpritesCourants);
            var cle = Reglages.Texte("lockedPose");
            foreach (var p in poses) if (p.cle.Length > 0 && p.cle == cle) chat.Bloquer(p.etat);

            fenetre.Clic += () => chat.Caresser();
            fenetre.DoubleClic += OuvrirSaisie;
            fenetre.Show();
            bulleMessage.Clic += FermerBulle;
            bulleSaisie.Change += DessinerSaisie;
            bulleSaisie.Fermer += () => { bulleSaisie.Hide(); MontrerProchaineBulle(); };
            bulleSaisie.Envoi += EnvoyerDepuisBulle;
            messagerie.Change += MessagerieChange;

            icone.Icon = Program.IconePatte(0);
            icone.Text = "Mme Mogette et ses amis";
            icone.ContextMenuStrip = menu;
            icone.Visible = true;
            menu.Opening += (s, e) => { ConstruireMenu(); e.Cancel = false; };
            // Un clic gauche sur la patte ouvre aussi le menu.
            icone.MouseUp += (s, e) =>
            {
                if (e.Button == MouseButtons.Left)
                    typeof(NotifyIcon).GetMethod("ShowContextMenu", BindingFlags.Instance | BindingFlags.NonPublic)?.Invoke(icone, null);
            };

            SystemEvents.DisplaySettingsChanged += (s, e) => Disposer(true);
            Disposer(true);
            horloge.Tick += (s, e) => Tick();
            horloge.Start();
            MessagerieChange();
        }

        // Boucle principale

        void Tick()
        {
            double t = chrono.Elapsed.TotalSeconds;
            double dt = Math.Min(t - dernierTick, 0.1);
            dernierTick = t;
            verifGeometrie += dt;
            if (verifGeometrie > 2) { verifGeometrie = 0; Disposer(false); fenetre.RemonterDevant(); }
            chat.Avancer(dt);
            if (chatVisible) fenetre.Rendre(chat, zone);
            PlacerBulles();
        }

        /// Calcule la taille du chat et la place de sa fenêtre selon l'écran et la barre des tâches.
        void Disposer(bool forcer)
        {
            var ecran = Screen.PrimaryScreen;
            var b = ecran.Bounds; var travail = ecran.WorkingArea;
            double dpi = fenetre.IsHandleCreated ? fenetre.DeviceDpi / 96.0 : 1;
            string g = $"{b}|{travail}|{dpi}|{TailleChoisie}|{compagnon.Id}";
            if (!forcer && g == geometrie) return;
            geometrie = g;

            // Barre des tâches en bas : le chat marche dessus. Sinon (côté, en haut, masquée) : au bas de l'écran.
            int sol = travail.Bottom < b.Bottom ? travail.Bottom : b.Bottom;
            // Taille : un « bloc » de pixel art fait un nombre entier (ou demi) de pixels écran, pour rester net.
            double bloc = Math.Max(1, Math.Round(dpi * TailleChoisie * 2) / 2);
            double echelle = bloc * 1.5; // un bloc = 4 pixels source = 2/3 d'unité d'art
            chat.Utiliser(SpritesCourants);
            double hauteur = Sprites.H * echelle * 1.8;
            int enfonce = (int)Math.Round(echelle * 1.5); // les pattes posées sur le rebord de la barre
            zone = new Rectangle(b.Left, sol + enfonce - (int)hauteur, b.Width, (int)hauteur);
            chat.Configurer(echelle, 0, b.Width);
        }

        // Menu de la patte

        void ConstruireMenu()
        {
            menu.Items.Clear();
            ToolStripMenuItem Item(string titre, Action action, bool coche = false)
            {
                var i = new ToolStripMenuItem(titre) { Checked = coche };
                i.Click += (s, e) => action();
                return i;
            }
            var compagnons = new ToolStripMenuItem("Compagnon");
            foreach (var c in Compagnon.Tous)
            {
                var cc = c;
                compagnons.DropDownItems.Add(Item(c.Nom, () => ChoisirCompagnon(cc), c == compagnon));
            }
            menu.Items.Add(compagnons);
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add(Item("Jouer à la ficelle", () => Libre(chat.Jouer)));
            menu.Items.Add(Item("Faire une sieste", () => Libre(chat.Sieste)));
            menu.Items.Add(Item("S'étirer", () => Libre(chat.Etirer)));
            menu.Items.Add(Item("Se promener", () => Libre(chat.Promener)));
            menu.Items.Add(Item("Se mettre debout", () => Libre(chat.SeLever)));
            menu.Items.Add(Item("Se rouler sur le dos", () => Libre(chat.SeRouler)));
            menu.Items.Add(Item("Donner la patte", () => Libre(chat.DonnerPatte)));
            menu.Items.Add(Item("Faire sa toilette", () => Libre(chat.FaireToilette)));
            var bloquer = new ToolStripMenuItem("Bloquer dans une position") { Checked = chat.PoseBloquee != null };
            foreach (var p in poses)
            {
                var pp = p;
                bloquer.DropDownItems.Add(Item(p.nom, () => { chat.Bloquer(pp.etat); Reglages.Mettre("lockedPose", pp.cle); }, chat.PoseBloquee == p.etat));
            }
            menu.Items.Add(bloquer);
            menu.Items.Add(new ToolStripSeparator());

            int n = messagerie.NonLus;
            var mess = new ToolStripMenuItem(n > 0 ? $"Messagerie ({n})" : "Messagerie");
            mess.DropDownItems.Add(Item("Activer la messagerie", ActiverMessagerie, messagerie.Actif));
            if (messagerie.Actif)
            {
                mess.DropDownItems.Add(Item("Écrire un message… (double-clic sur le chat)", OuvrirSaisie));
                mess.DropDownItems.Add(Item(n > 0 ? $"Historique ({n} non lu{(n > 1 ? "s" : "")})…" : "Historique des 7 derniers jours…", OuvrirHistorique));
                mess.DropDownItems.Add(new ToolStripSeparator());
                mess.DropDownItems.Add(Item($"Pseudo : {messagerie.Pseudo}…", () =>
                {
                    var p = Demande.Poser("Ton pseudo", "Le nom que verront les autres utilisateurs.", messagerie.Pseudo);
                    if (p != null) { messagerie.Pseudo = p.Length > 24 ? p.Substring(0, 24) : p; historique?.Rafraichir(); }
                }));
                mess.DropDownItems.Add(Item("Code d'accès…", () =>
                {
                    var c = Demande.Poser("Code d'accès", "Le code de la messagerie.", messagerie.Code);
                    if (c != null) messagerie.Code = c;
                }));
            }
            menu.Items.Add(mess);
            menu.Items.Add(new ToolStripSeparator());

            var taille = new ToolStripMenuItem("Taille");
            foreach (var (nom, f) in new[] { ("Petit", 0.75), ("Normal", 1.0), ("Grand", 1.4) })
            {
                var ff = f;
                taille.DropDownItems.Add(Item(nom, () => { TailleChoisie = ff; Disposer(true); }, Math.Abs(TailleChoisie - f) < 0.01));
            }
            menu.Items.Add(taille);
            menu.Items.Add(Item("Ouvrir au démarrage de Windows", BasculerDemarrage, DemarreAvecWindows));
            menu.Items.Add(Item(chatVisible ? "Cacher le chat" : "Montrer le chat", BasculerChat));
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add(Item("Quitter Mme Mogette et ses amis", Quitter));
        }

        void ChoisirCompagnon(Compagnon c)
        {
            if (c == compagnon) return;
            compagnon = c;
            Reglages.Mettre("companion", c.Id);
            Disposer(true);
        }

        /// Une action du menu libère le chat s'il était bloqué.
        void Libre(Action action)
        {
            if (chat.PoseBloquee != null) { chat.Bloquer(null); Reglages.Mettre("lockedPose", ""); }
            action();
        }

        const string cleDemarrage = @"Software\Microsoft\Windows\CurrentVersion\Run";
        bool DemarreAvecWindows
        {
            get { using (var k = Registry.CurrentUser.OpenSubKey(cleDemarrage)) return k?.GetValue("Mme Mogette et ses amis") != null; }
        }

        void BasculerDemarrage()
        {
            using (var k = Registry.CurrentUser.OpenSubKey(cleDemarrage, true) ?? Registry.CurrentUser.CreateSubKey(cleDemarrage))
            {
                if (DemarreAvecWindows) k.DeleteValue("Mme Mogette et ses amis", false);
                else k.SetValue("Mme Mogette et ses amis", $"\"{Application.ExecutablePath}\"");
            }
        }

        void BasculerChat()
        {
            chatVisible = !chatVisible;
            if (chatVisible) fenetre.Show(); else { fenetre.Hide(); bulleSaisie.Hide(); }
            MontrerProchaineBulle();
        }

        void Quitter()
        {
            icone.Visible = false;
            horloge.Stop();
            ExitThread();
        }

        // Messagerie

        void MessagerieChange()
        {
            historique?.Rafraichir();
            MontrerProchaineBulle();
            int n = messagerie.NonLus;
            var ancienne = icone.Icon;
            icone.Icon = Program.IconePatte(n);
            if (ancienne != null && ancienne != Program.IconeApp) { Natif.DestroyIcon(ancienne.Handle); ancienne.Dispose(); }
            icone.Text = n > 0 ? $"Mme Mogette et ses amis : {n} message{(n > 1 ? "s" : "")}" : "Mme Mogette et ses amis";
        }

        void ActiverMessagerie()
        {
            if (messagerie.Actif) { messagerie.Actif = false; return; }
            if (messagerie.Pseudo.Length == 0)
            {
                var p = Demande.Poser("Ton pseudo", "Le nom que verront les autres utilisateurs de Mme Mogette.", Environment.UserName);
                if (p == null) return;
                messagerie.Pseudo = p.Length > 24 ? p.Substring(0, 24) : p;
            }
            if (messagerie.Code.Length == 0)
            {
                var c = Demande.Poser("Code d'accès", "Le code de la messagerie, que t'a donné la personne qui t'a envoyé l'app.", "");
                if (c == null) return;
                messagerie.Code = c;
            }
            messagerie.Actif = true;
            OuvrirSaisie();
        }

        void OuvrirHistorique()
        {
            if (historique == null) historique = new FenetreHistorique(messagerie, () => compagnon.Id);
            historique.Montrer();
        }

        /// « · hier 18:42 » ou « · lun. 14 déc. » pour un message qui n'est pas d'aujourd'hui.
        public static string Quand(double ts)
        {
            var d = DateTimeOffset.FromUnixTimeMilliseconds((long)ts).LocalDateTime;
            var fr = new CultureInfo("fr-FR");
            if (d.Date == DateTime.Today) return "";
            if (d.Date == DateTime.Today.AddDays(-1)) return " · hier " + d.ToString("HH:mm", fr);
            return " · " + d.ToString("ddd d MMM", fr);
        }

        static PixelBulle.Ligne L(string t, Color c) => new PixelBulle.Ligne(t, c);

        int FacteurBulle => Math.Max(2, (int)Math.Round(2 * (fenetre.IsHandleCreated ? fenetre.DeviceDpi / 96.0 : 1)));

        void MontrerProchaineBulle()
        {
            if (!messagerie.Actif || !chatVisible) { bulleMessage.Hide(); bulleAffichee = null; return; }
            if (bulleSaisie.Visible) return; // on écrit : les messages attendent
            var aLire = messagerie.ALire;
            if (bulleAffichee != null && aLire.Exists(m => m.id == bulleAffichee.id)) return;
            if (aLire.Count == 0)
            {
                bulleAffichee = null;
                if (bullePersoJusqua == null) bulleMessage.Hide();
                return;
            }
            var msg = aLire[0];
            bulleAffichee = msg;
            bullePersoJusqua = null;
            var lignes = new List<PixelBulle.Ligne> { L(msg.pseudo + Quand(msg.ts), PixelBulle.Pseudo) };
            foreach (var l in PixelBulle.Couper(msg.texte, largeurTexte)) lignes.Add(L(l, PixelBulle.Encre));
            int reste = aLire.Count - 1;
            lignes.Add(L(reste > 0 ? $"clic : suivant ({reste})" : "clic : fermer", PixelBulle.Discret));
            bulleMessage.Afficher(PixelBulle.Bulle(lignes), FacteurBulle);
            PlacerBulles(true);
            System.Media.SystemSounds.Asterisk.Play();
        }

        void FermerBulle()
        {
            if (bulleAffichee != null)
            {
                reponseA = bulleAffichee.pseudo;
                messagerie.MarquerLu(bulleAffichee); // affiche le suivant via Change
            }
            else { bullePersoJusqua = null; bulleMessage.Hide(); }
        }

        void OuvrirSaisie()
        {
            if (!chatVisible) return;
            if (!messagerie.Actif) { ActiverMessagerie(); return; }
            var lu = bulleAffichee;
            bulleAffichee = null;
            if (lu != null) reponseA = lu.pseudo;
            bulleMessage.Hide();
            bullePersoJusqua = null;
            messagerie.Activite();
            bulleSaisie.Ouvrir();
            if (lu != null) messagerie.MarquerLu(lu);
            DessinerSaisie();
        }

        void DessinerSaisie()
        {
            var t = bulleSaisie.Texte;
            var lignes = new List<PixelBulle.Ligne>();
            if (reponseA != null) lignes.Add(L("→ " + reponseA, PixelBulle.Discret));
            if (t.Length == 0) lignes.Add(L("Écris ton message_", PixelBulle.Discret));
            else foreach (var l in PixelBulle.Couper(t + "_", largeurTexte)) lignes.Add(L(l, PixelBulle.Encre));
            lignes.Add(L("Entrée : envoyer  Échap : fermer", PixelBulle.Discret));
            bulleSaisie.Afficher(PixelBulle.Bulle(lignes, 120), FacteurBulle);
            PlacerBulles(true);
        }

        async void EnvoyerDepuisBulle(string t)
        {
            bulleSaisie.Hide();
            reponseA = null;
            var probleme = await messagerie.Publier(t, compagnon.Id);
            var lignes = new List<PixelBulle.Ligne>();
            if (probleme != null)
            {
                lignes.Add(L("Pas envoyé :", PixelBulle.Pseudo));
                foreach (var l in PixelBulle.Couper(probleme, largeurTexte)) lignes.Add(L(l, PixelBulle.Encre));
            }
            else foreach (var l in PixelBulle.Couper(t, largeurTexte)) lignes.Add(L(l, PixelBulle.Encre));
            if (bulleAffichee != null || bulleSaisie.Visible) return;
            // Notre chat « dit » le message pendant quelques secondes (ou le problème rencontré).
            bullePersoJusqua = DateTime.Now.AddSeconds(5);
            bulleMessage.Afficher(PixelBulle.Bulle(lignes), FacteurBulle);
            PlacerBulles(true);
        }

        /// Garde les bulles au-dessus de la tête du chat, qui se déplace.
        void PlacerBulles(bool montrer = false)
        {
            if (bullePersoJusqua != null && DateTime.Now > bullePersoJusqua && bulleAffichee == null)
            {
                bullePersoJusqua = null; bulleMessage.Hide();
                MontrerProchaineBulle();
            }
            var c = chat.Cadre;
            double dpi = fenetre.IsHandleCreated ? fenetre.DeviceDpi / 96.0 : 1;
            var pointe = new Point(zone.Left + (int)(c.X + c.Width / 2),
                                   zone.Bottom - (int)(c.Bottom + chat.Echelle) + (int)(6 * dpi));
            if (montrer && (bulleAffichee != null || bullePersoJusqua != null) && !bulleSaisie.Visible) bulleMessage.Placer(pointe);
            else if (bulleMessage.Visible) bulleMessage.Placer(pointe);
            if (bulleSaisie.Visible) bulleSaisie.Placer(pointe);
        }
    }
}

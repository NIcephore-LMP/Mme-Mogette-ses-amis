using System;
using System.Collections.Generic;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Text;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows.Forms;

namespace MmeMogette
{
    class Message
    {
        public string id { get; set; }
        public string pseudo { get; set; }
        public string texte { get; set; }
        public string compagnon { get; set; }
        public double ts { get; set; }
    }

    /// Messagerie entre utilisateurs, le même serveur que l'app Mac (messages gardés 7 jours).
    /// Coupée par défaut : tant qu'elle n'est pas activée, l'app ne se connecte à rien.
    class Messagerie
    {
        public const string ServeurParDefaut = "https://mme-mogette.netlify.app";
        static readonly HttpClient http = new HttpClient { Timeout = TimeSpan.FromSeconds(12) };

        public bool Actif
        {
            get => Reglages.Oui("messagerieActive");
            set { Reglages.Mettre("messagerieActive", value); if (value) Demarrer(); else Arreter(); }
        }
        public string Pseudo
        {
            get => Reglages.Texte("messageriePseudo");
            set => Reglages.Mettre("messageriePseudo", value.Trim());
        }
        public string Code
        {
            get => Reglages.Texte("messagerieCode");
            set { Reglages.Mettre("messagerieCode", value.Trim()); Reinitialiser(); }
        }
        string Serveur => Reglages.Texte("messagerieServeur", ServeurParDefaut);

        public List<Message> Messages { get; private set; } = new List<Message>();
        public List<Message> ALire => Messages.Where(m => m.pseudo != Pseudo && m.ts > VuJusqua).ToList();
        public int NonLus => ALire.Count;
        double VuJusqua
        {
            get => Reglages.Nombre("messagerieVu");
            set => Reglages.Mettre("messagerieVu", value);
        }
        public void MarquerLu(Message m) { VuJusqua = Math.Max(VuJusqua, m.ts); Change?.Invoke(); }

        DateTime derniereActivite = DateTime.MinValue;
        public void Activite()
        {
            bool lent = (DateTime.Now - derniereActivite).TotalSeconds > 120;
            derniereActivite = DateTime.Now;
            if (lent && Actif) { Relever(); Programmer(); }
        }

        public string Etat { get; private set; } = "";
        bool fenetreOuverte;
        public bool FenetreOuverte
        {
            get => fenetreOuverte;
            set { fenetreOuverte = value; if (value) Activite(); if (Actif) Programmer(); }
        }
        public event Action Change;

        readonly Timer minuterie = new Timer();
        string jour = "";
        double dernier;
        bool enCours;

        public Messagerie()
        {
            ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
            minuterie.Tick += (s, e) =>
            {
                Relever();
                if (minuterie.Interval != Intervalle) Programmer(); // conversation finie : on ralentit
            };
            if (Actif) Demarrer();
        }

        int Intervalle => FenetreOuverte || (DateTime.Now - derniereActivite).TotalSeconds < 120 ? 3000 : 30000;

        void Demarrer() { Relever(); Programmer(); }

        void Programmer() { minuterie.Stop(); minuterie.Interval = Intervalle; minuterie.Start(); }

        void Arreter()
        {
            minuterie.Stop();
            Messages = new List<Message>(); dernier = 0; jour = "";
            Change?.Invoke();
        }

        void Reinitialiser()
        {
            Messages = new List<Message>(); dernier = 0; jour = ""; Etat = "";
            if (Actif) Relever();
            Change?.Invoke();
        }

        class Reponse { public string jour { get; set; } public List<Message> messages { get; set; } }
        class Erreur { public string erreur { get; set; } }

        public async void Relever()
        {
            if (!Actif || enCours || Code.Length == 0) return;
            enCours = true;
            try
            {
                var req = new HttpRequestMessage(HttpMethod.Get, $"{Serveur}/api/messages?depuis={(long)dernier}");
                req.Headers.Add("X-Code", Code);
                var (ok, corps) = await Envoyer(req);
                if (!ok) { Etat = corps; return; }
                Reponse r;
                try { r = new JavaScriptSerializer().Deserialize<Reponse>(corps); }
                catch { Etat = "Réponse illisible du serveur."; return; }
                Etat = "";
                if (r.jour != jour) { jour = r.jour; Messages = new List<Message>(); dernier = 0; }
                var nouveaux = (r.messages ?? new List<Message>()).Where(m => !Messages.Any(x => x.id == m.id)).ToList();
                if (nouveaux.Count == 0) return;
                Messages = Messages.Concat(nouveaux).OrderBy(m => m.ts).ToList();
                if (Messages.Count > 300) Messages = Messages.Skip(Messages.Count - 300).ToList();
                dernier = Messages.Last().ts;
                if (nouveaux.Any(m => m.pseudo != Pseudo)) Activite();
            }
            finally
            {
                enCours = false;
                Change?.Invoke();
            }
        }

        /// Envoie un message ; renvoie null si tout s'est bien passé, sinon le problème.
        public async Task<string> Publier(string texte, string compagnon)
        {
            texte = texte.Trim();
            if (texte.Length == 0) return null;
            var req = new HttpRequestMessage(HttpMethod.Post, $"{Serveur}/api/messages");
            req.Headers.Add("X-Code", Code);
            var json = new JavaScriptSerializer().Serialize(new Dictionary<string, string> { ["pseudo"] = Pseudo, ["texte"] = texte, ["compagnon"] = compagnon });
            req.Content = new StringContent(json, Encoding.UTF8, "application/json");
            var (ok, corps) = await Envoyer(req);
            if (!ok) return corps;
            Relever();
            return null;
        }

        static async Task<(bool, string)> Envoyer(HttpRequestMessage req)
        {
            try
            {
                using (var rep = await http.SendAsync(req))
                {
                    string corps = await rep.Content.ReadAsStringAsync();
                    if (rep.IsSuccessStatusCode) return (true, corps);
                    string msg = $"Le serveur a répondu {(int)rep.StatusCode}.";
                    try { var e = new JavaScriptSerializer().Deserialize<Erreur>(corps); if (!string.IsNullOrEmpty(e?.erreur)) msg = e.erreur; } catch { }
                    return (false, msg);
                }
            }
            catch { return (false, "Pas de connexion au serveur de messagerie."); }
        }
    }
}

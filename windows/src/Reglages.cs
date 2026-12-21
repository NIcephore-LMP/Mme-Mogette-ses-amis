using System;
using System.Collections.Generic;
using System.IO;
using System.Web.Script.Serialization;

namespace MmeMogette
{
    /// Réglages enregistrés dans %APPDATA%\Mme Mogette\reglages.json (l'équivalent des préférences Mac).
    static class Reglages
    {
        static readonly string dossier = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Mme Mogette");
        static readonly string fichier = Path.Combine(dossier, "reglages.json");
        static Dictionary<string, object> valeurs;

        static Dictionary<string, object> Valeurs
        {
            get
            {
                if (valeurs != null) return valeurs;
                try { valeurs = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(File.ReadAllText(fichier)); }
                catch { }
                return valeurs ?? (valeurs = new Dictionary<string, object>());
            }
        }

        static void Ecrire()
        {
            try
            {
                Directory.CreateDirectory(dossier);
                File.WriteAllText(fichier, new JavaScriptSerializer().Serialize(Valeurs));
            }
            catch { }
        }

        public static string Texte(string cle, string defaut = "") =>
            Valeurs.TryGetValue(cle, out var v) && v != null ? Convert.ToString(v) : defaut;
        public static bool Oui(string cle) => Valeurs.TryGetValue(cle, out var v) && v is bool b && b;
        public static double Nombre(string cle, double defaut = 0)
        {
            if (Valeurs.TryGetValue(cle, out var v) && v != null)
                try { return Convert.ToDouble(v, System.Globalization.CultureInfo.InvariantCulture); } catch { }
            return defaut;
        }

        public static void Mettre(string cle, object valeur) { Valeurs[cle] = valeur; Ecrire(); }
    }
}

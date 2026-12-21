using System;
using System.Drawing;
using System.Windows.Forms;

namespace MmeMogette
{
    /// Petite fenêtre qui demande une valeur (pseudo, code). Renvoie null si on annule.
    static class Demande
    {
        public static string Poser(string titre, string info, string valeur)
        {
            using (var f = new Form())
            {
                f.Text = titre;
                f.FormBorderStyle = FormBorderStyle.FixedDialog;
                f.MinimizeBox = f.MaximizeBox = false;
                f.StartPosition = FormStartPosition.CenterScreen;
                f.TopMost = true;
                f.AutoScaleMode = AutoScaleMode.Dpi;
                f.Font = new Font("Segoe UI", 9f);
                f.ClientSize = new Size(340, 130);
                var l = new Label { Text = info, Left = 12, Top = 12, Width = 316, Height = 36 };
                var t = new TextBox { Text = valeur, Left = 12, Top = 52, Width = 316 };
                var ok = new Button { Text = "OK", DialogResult = DialogResult.OK, Left = 172, Top = 90, Width = 75 };
                var non = new Button { Text = "Annuler", DialogResult = DialogResult.Cancel, Left = 253, Top = 90, Width = 75 };
                f.Controls.AddRange(new Control[] { l, t, ok, non });
                f.AcceptButton = ok; f.CancelButton = non;
                f.Shown += (s, e) => { f.Activate(); t.Focus(); t.SelectAll(); };
                if (f.ShowDialog() != DialogResult.OK) return null;
                var v = t.Text.Trim();
                return v.Length == 0 ? null : v;
            }
        }
    }

    /// Historique des 7 derniers jours, avec un champ pour écrire.
    class FenetreHistorique : Form
    {
        readonly Messagerie messagerie;
        readonly Func<string> compagnon;
        readonly RichTextBox texte = new RichTextBox();
        readonly TextBox saisie = new TextBox();
        readonly Button bouton = new Button { Text = "Envoyer" };
        readonly Label statut = new Label();

        public FenetreHistorique(Messagerie m, Func<string> compagnon)
        {
            messagerie = m; this.compagnon = compagnon;
            Text = "Messagerie";
            Icon = Program.IconeApp;
            StartPosition = FormStartPosition.CenterScreen;
            AutoScaleMode = AutoScaleMode.Dpi;
            Font = new Font("Segoe UI", 9.5f);
            ClientSize = new Size(380, 460);
            MinimumSize = new Size(300, 280);
            TopMost = true;

            texte.ReadOnly = true; texte.BorderStyle = BorderStyle.None; texte.BackColor = Color.FromArgb(0xF8, 0xF1, 0xE6);
            texte.Dock = DockStyle.Fill;
            var bas = new Panel { Dock = DockStyle.Bottom, Height = 64, Padding = new Padding(8) };
            saisie.Dock = DockStyle.Fill;
            bouton.Dock = DockStyle.Right; bouton.Width = 90;
            statut.Dock = DockStyle.Bottom; statut.Height = 20; statut.ForeColor = Color.FromArgb(0x72, 0x65, 0x56);
            var ligne = new Panel { Dock = DockStyle.Top, Height = 28 };
            ligne.Controls.Add(saisie); ligne.Controls.Add(bouton);
            bas.Controls.Add(statut); bas.Controls.Add(ligne);
            Controls.Add(texte); Controls.Add(bas);
            AcceptButton = bouton;
            bouton.Click += async (s, e) =>
            {
                var t = saisie.Text.Trim();
                if (t.Length == 0) return;
                bouton.Enabled = false;
                var probleme = await messagerie.Publier(t, compagnon());
                bouton.Enabled = true;
                if (probleme == null) saisie.Text = ""; else statut.Text = probleme;
            };
            FormClosing += (s, e) =>
            {
                if (e.CloseReason == CloseReason.UserClosing) { e.Cancel = true; Hide(); messagerie.FenetreOuverte = false; }
            };
        }

        public void Montrer()
        {
            messagerie.FenetreOuverte = true;
            Rafraichir();
            Show(); Activate(); saisie.Focus();
            messagerie.Relever();
        }

        public void Rafraichir()
        {
            if (!Visible && !messagerie.FenetreOuverte) return;
            texte.Clear();
            if (messagerie.Messages.Count == 0)
            {
                texte.SelectionColor = Color.Gray;
                texte.AppendText("Aucun message ces 7 derniers jours. Dis bonjour !\nLes messages sont effacés au bout de 7 jours.");
            }
            foreach (var m in messagerie.Messages)
            {
                var d = DateTimeOffset.FromUnixTimeMilliseconds((long)m.ts).LocalDateTime;
                texte.SelectionFont = new Font(Font, FontStyle.Bold);
                texte.SelectionColor = Color.FromArgb(0x85, 0x5A, 0x39);
                texte.AppendText(m.pseudo + "  ");
                texte.SelectionFont = Font;
                texte.SelectionColor = Color.Gray;
                texte.AppendText(d.ToString("HH:mm") + App.Quand(m.ts) + "\n");
                texte.SelectionColor = Color.FromArgb(0x2C, 0x29, 0x25);
                texte.AppendText(m.texte + "\n\n");
            }
            texte.SelectionStart = texte.TextLength;
            texte.ScrollToCaret();
            statut.Text = messagerie.Etat.Length > 0 ? messagerie.Etat : $"Connecté en tant que {messagerie.Pseudo}";
        }
    }
}

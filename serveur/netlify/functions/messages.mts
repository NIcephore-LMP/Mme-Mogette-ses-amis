import type { Config, Context } from "@netlify/functions"
import { store, aujourdhui, premierJourConserve, json } from "../../lib/commun.mts"

const MAX_TEXTE = 280
const MAX_PSEUDO = 24
const MAX_PAR_JOUR = 2000

type Message = { id: string; ts: number; pseudo: string; texte: string; compagnon?: string }

/**
 * GET  /api/messages?depuis=<ms>  → messages des 7 derniers jours plus récents que « depuis »
 * POST /api/messages {pseudo, texte, compagnon}
 * Les deux exigent l'en-tête « X-Code » égal à la variable d'environnement CODE_ACCES.
 */
export default async (req: Request, _context: Context) => {
  const attendu = Netlify.env.get("CODE_ACCES")
  if (!attendu) return json({ erreur: "Messagerie pas encore configurée (CODE_ACCES manquant)." }, 503)
  if (req.headers.get("x-code")?.trim() !== attendu.trim()) return json({ erreur: "Code d'accès incorrect." }, 401)

  const s = store()
  const jour = aujourdhui()

  if (req.method === "GET") {
    const depuis = Number(new URL(req.url).searchParams.get("depuis") ?? 0) || 0
    const debut = premierJourConserve()
    const { blobs } = await s.list()
    const cles = blobs.map(b => b.key)
      .filter(k => k.slice(0, 10) >= debut && Number(k.slice(11).split("-")[0]) > depuis)
      .sort()
      .slice(-300)
    const messages = (await Promise.all(cles.map(k => s.get(k, { type: "json" }) as Promise<Message | null>)))
      .filter((m): m is Message => m !== null)
    return json({ jour, messages })
  }

  if (req.method === "POST") {
    let corps: any
    try { corps = await req.json() } catch { return json({ erreur: "Message illisible." }, 400) }
    const pseudo = String(corps?.pseudo ?? "").trim().slice(0, MAX_PSEUDO)
    const texte = String(corps?.texte ?? "").trim().slice(0, MAX_TEXTE)
    const compagnon = String(corps?.compagnon ?? "").trim().slice(0, 24) || undefined
    if (!pseudo || !texte) return json({ erreur: "Il faut un pseudo et un message." }, 400)

    const { blobs } = await s.list({ prefix: `${jour}/` })
    if (blobs.length >= MAX_PAR_JOUR) return json({ erreur: "Trop de messages aujourd'hui, réessaie demain." }, 429)

    const ts = Date.now()
    const id = `${ts}-${Math.random().toString(36).slice(2, 8)}`
    const message: Message = { id, ts, pseudo, texte, compagnon }
    await s.setJSON(`${jour}/${id}`, message)
    return json({ message }, 201)
  }

  return json({ erreur: "Méthode non prise en charge." }, 405)
}

export const config: Config = {
  path: "/api/messages",
  method: ["GET", "POST"],
  rateLimit: { action: "rate_limit", aggregateBy: ["ip", "domain"], windowSize: 60, windowLimit: 120 },
}

import type { Config } from "@netlify/functions"
import { store, premierJourConserve } from "../../lib/commun.mts"

/** Efface les messages de plus de 7 jours (heure de Paris). */
export default async (_req: Request) => {
  const s = store()
  const debut = premierJourConserve()
  const { blobs } = await s.list()
  const vieux = blobs.filter(b => b.key.slice(0, 10) < debut)
  await Promise.all(vieux.map(b => s.delete(b.key)))
  console.log(`Effacé ${vieux.length} message(s)`)
}

// Toutes les heures (à hh:05).
export const config: Config = { schedule: "5 * * * *" }

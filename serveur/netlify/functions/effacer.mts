import type { Config } from "@netlify/functions"
import { store, aujourdhui } from "../../lib/commun.mts"

/** Chaque nuit : efface tous les messages qui ne sont pas du jour (heure de Paris). */
export default async (_req: Request) => {
  const s = store()
  const jour = aujourdhui()
  const { blobs } = await s.list()
  const vieux = blobs.filter(b => !b.key.startsWith(`${jour}/`))
  await Promise.all(vieux.map(b => s.delete(b.key)))
  console.log(`Effacé ${vieux.length} message(s)`)
}

// Toutes les heures (à hh:05) : efface ce qui n'est pas du jour, à Paris, été comme hiver.
export const config: Config = { schedule: "5 * * * *" }

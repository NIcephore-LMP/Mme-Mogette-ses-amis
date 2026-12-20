import { getStore } from "@netlify/blobs"

/** Messages gardés 7 jours. Clés : "AAAA-MM-JJ/<horodatage>-<aléa>". */
export const store = () => getStore({ name: "messages", consistency: "strong" })

/** Date du jour à Paris : un message n'est visible que le jour où il a été écrit. */
export function aujourdhui(d = new Date()): string {
  return new Intl.DateTimeFormat("en-CA", { timeZone: "Europe/Paris", year: "numeric", month: "2-digit", day: "2-digit" }).format(d)
}

export const json = (data: unknown, status = 200) =>
  new Response(JSON.stringify(data), { status, headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" } })

export const JOURS_CONSERVES = 7

/** Premier jour encore conservé (heure de Paris) : aujourd'hui et les 6 jours précédents. */
export function premierJourConserve(): string {
  return aujourdhui(new Date(Date.now() - (JOURS_CONSERVES - 1) * 86_400_000))
}

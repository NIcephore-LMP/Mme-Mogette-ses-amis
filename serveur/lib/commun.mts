import { getStore } from "@netlify/blobs"

/** Tous les messages du jour, effacés chaque nuit. Clés : "AAAA-MM-JJ/<horodatage>-<aléa>". */
export const store = () => getStore({ name: "messages", consistency: "strong" })

/** Date du jour à Paris : un message n'est visible que le jour où il a été écrit. */
export function aujourdhui(d = new Date()): string {
  return new Intl.DateTimeFormat("en-CA", { timeZone: "Europe/Paris", year: "numeric", month: "2-digit", day: "2-digit" }).format(d)
}

export const json = (data: unknown, status = 200) =>
  new Response(JSON.stringify(data), { status, headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" } })

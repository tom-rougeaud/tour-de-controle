// Gardien de la tour de contrôle (Edge Function Supabase « tdc »)
// Auteur : Tom Rougeaud. Réalisé avec l’aide de l’IA : Claude Sonnet 5.6. Licence CC BY-NC 4.0.
// Lecture (GET) : code de l’iPad. Écriture (POST) : code long du PC. Aucun code n’est écrit ici.
import { createClient } from "npm:@supabase/supabase-js@2";

const ENTETES = {
  "Access-Control-Allow-Origin": "https://tom-rougeaud.github.io",
  "Access-Control-Allow-Headers": "content-type, x-tdc-code",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
  "Content-Type": "application/json; charset=utf-8",
  "Cache-Control": "no-store",
};
// Construit une réponse JSON
const repondre = (statut: number, corps: unknown) => new Response(JSON.stringify(corps), { status: statut, headers: ENTETES });
// Ignore espaces, tirets et minuscules dans un code
const nettoyer = (c: string) => c.replace(/[\s-]/g, "").toUpperCase();
// Coupe un texte reçu à la longueur permise
const couper = (v: unknown, n: number) => (typeof v === "string" ? v.slice(0, n) : "");

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: ENTETES });
  if (req.method !== "GET" && req.method !== "POST") return repondre(405, { erreur: "méthode refusée" });

  const lecture = req.method === "GET";
  const attendu = nettoyer(Deno.env.get(lecture ? "TDC_CODE_LECTURE" : "TDC_CODE_ECRITURE") ?? "");
  if (attendu.length < (lecture ? 10 : 24)) return repondre(503, { erreur: "code non configuré" });
  if (nettoyer(req.headers.get("x-tdc-code") ?? "") !== attendu) {
    await new Promise((r) => setTimeout(r, 1000)); // freine les essais au hasard
    return repondre(401, { erreur: "code refusé" });
  }

  const base = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  // Efface les lignes de plus de 24 heures
  await base.from("tdc_etat").delete().lt("maj", new Date(Date.now() - 864e5).toISOString());

  if (lecture) {
    const { data, error } = await base.from("tdc_etat").select("titre,etat,synthese,appareil,maj").order("maj", { ascending: false }).limit(5);
    return error ? repondre(500, { erreur: "lecture impossible" }) : repondre(200, { maintenant: new Date().toISOString(), conversations: data });
  }

  let c: Record<string, unknown>;
  try { c = await req.json(); } catch { return repondre(400, { erreur: "contenu illisible" }); }
  const etat = couper(c?.etat, 20);
  const session = couper(c?.session_id, 80);
  if (!session || !["reflexion", "autorisation", "reponse"].includes(etat)) return repondre(400, { erreur: "contenu refusé" });
  const { error } = await base.from("tdc_etat").upsert({
    session_id: session, etat, titre: couper(c.titre, 60), synthese: couper(c.synthese, 140),
    appareil: couper(c.appareil, 20), maj: new Date().toISOString(),
  });
  return error ? repondre(500, { erreur: "écriture impossible" }) : repondre(200, { ok: true });
});

import { createServerFn } from "@tanstack/react-start";
import { z } from "zod";
import { requireSupabaseAuth } from "@/integrations/supabase/auth-middleware";

export type GangResult = { ok: true; id?: string } | { ok: false; message: string };

const GangInput = z.object({
  name: z
    .string()
    .trim()
    .min(3, "Il nome deve avere almeno 3 caratteri.")
    .max(30, "Nome: massimo 30 caratteri."),
  description: z.string().trim().max(300, "Descrizione: massimo 300 caratteri."),
  emblem: z.string().trim().min(1).max(16),
});

/** Errori leggibili dalle funzioni del database (il messaggio è già in italiano). */
function dbMessage(error: { message: string }) {
  return error.message.replace(/^.*?ERROR:\s*/, "");
}

async function checkGangText(name: string, description: string): Promise<GangResult | null> {
  const { checkText } = await import("./moderation.server");
  const text = await checkText(
    "gang",
    `Nome della gang: ${name}\nDescrizione: ${description || "-"}`,
  );
  return text.ok ? null : text;
}

/** Crea una gang (chi la crea ne diventa il capo). Nome e descrizione passano dal controllo AI. */
export const createGang = createServerFn({ method: "POST" })
  .middleware([requireSupabaseAuth])
  .inputValidator((d: unknown) =>
    z.object({ name: z.string(), description: z.string(), emblem: z.string() }).parse(d),
  )
  .handler(async ({ data, context }): Promise<GangResult> => {
    const parsed = GangInput.safeParse(data);
    if (!parsed.success) return { ok: false, message: parsed.error.issues[0]!.message };
    const { name, description, emblem } = parsed.data;
    const blocked = await checkGangText(name, description);
    if (blocked) return blocked;
    const { supabaseAdmin } = await import("@/integrations/supabase/client.server");
    const { data: id, error } = await supabaseAdmin.rpc("gang_create_for", {
      _uid: context.userId,
      _name: name,
      _description: description,
      _emblem: emblem,
    });
    if (error) return { ok: false, message: dbMessage(error) };
    return { ok: true, id: id as string };
  });

/** Il capo cambia nome, emblema o descrizione della gang. */
export const updateGang = createServerFn({ method: "POST" })
  .middleware([requireSupabaseAuth])
  .inputValidator((d: unknown) =>
    z.object({ name: z.string(), description: z.string(), emblem: z.string() }).parse(d),
  )
  .handler(async ({ data, context }): Promise<GangResult> => {
    const parsed = GangInput.safeParse(data);
    if (!parsed.success) return { ok: false, message: parsed.error.issues[0]!.message };
    const { name, description, emblem } = parsed.data;
    const blocked = await checkGangText(name, description);
    if (blocked) return blocked;
    const { supabaseAdmin } = await import("@/integrations/supabase/client.server");
    const { error } = await supabaseAdmin.rpc("gang_update_for", {
      _uid: context.userId,
      _name: name,
      _description: description,
      _emblem: emblem,
    });
    if (error) return { ok: false, message: dbMessage(error) };
    return { ok: true };
  });

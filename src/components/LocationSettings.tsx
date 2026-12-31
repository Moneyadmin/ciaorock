import { useEffect, useState } from "react";
import { Loader2, MapPin } from "lucide-react";
import { toast } from "sonner";

type State = "granted" | "prompt" | "denied" | "unsupported" | "unknown";

/**
 * Posizione nel profilo: chi all'inizio ha rifiutato il GPS può chiederlo di nuovo da qui.
 * Se il permesso è "negato" il browser non mostra più la richiesta: in quel caso spieghiamo
 * dove riattivarlo nelle impostazioni del telefono o del browser.
 */
export function LocationSettings() {
  const [state, setState] = useState<State>("unknown");
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    if (typeof navigator === "undefined" || !navigator.geolocation) {
      setState("unsupported");
      return;
    }
    let status: PermissionStatus | null = null;
    const update = () => status && setState(status.state as State);
    navigator.permissions
      ?.query({ name: "geolocation" })
      .then((s) => {
        status = s;
        update();
        s.addEventListener("change", update);
      })
      .catch(() => setState("prompt"));
    return () => status?.removeEventListener("change", update);
  }, []);

  function ask() {
    if (!navigator.geolocation) return;
    setBusy(true);
    navigator.geolocation.getCurrentPosition(
      () => {
        setBusy(false);
        setState("granted");
        toast.success("Posizione attiva: ora la mappa ti segue.");
      },
      (err) => {
        setBusy(false);
        if (err.code === err.PERMISSION_DENIED) setState("denied");
        else toast.error("Non riesco a leggere il GPS adesso: riprova all'aperto.");
      },
      { enableHighAccuracy: true, timeout: 15000, maximumAge: 0 },
    );
  }

  const ios = typeof navigator !== "undefined" && /iphone|ipad|ipod/i.test(navigator.userAgent);

  return (
    <section className="pebble-card mt-4 space-y-2 rounded-[1.6rem] p-4">
      <h2 className="flex items-center gap-2 text-lg">
        <MapPin className="h-5 w-5 text-primary" /> Posizione
      </h2>
      {state === "granted" ? (
        <p className="text-sm text-muted-foreground">
          Attiva ✅ La usiamo per la mappa, le distanze dai sassi e per verificare dove li trovi.
          Non la vede nessuno.
        </p>
      ) : state === "unsupported" ? (
        <p className="text-sm text-muted-foreground">Questo browser non dà accesso al GPS.</p>
      ) : (
        <>
          <p className="text-sm text-muted-foreground">
            {state === "denied"
              ? "La posizione è bloccata: senza non puoi trovare né nascondere sassi."
              : "La posizione non è ancora attiva: serve per trovare e nascondere sassi."}
          </p>
          <button
            type="button"
            disabled={busy}
            onClick={ask}
            className="press bg-brand flex w-full items-center justify-center gap-2 rounded-2xl py-3 text-sm font-extrabold text-white shadow-glow disabled:opacity-60"
          >
            {busy ? <Loader2 className="h-4 w-4 animate-spin" /> : <MapPin className="h-4 w-4" />}
            {state === "denied" ? "Riprova ad attivare la posizione" : "Attiva la posizione"}
          </button>
          {state === "denied" && (
            <div className="rounded-xl bg-muted px-3 py-2.5 text-xs text-muted-foreground">
              <p className="font-extrabold text-foreground">
                Il telefono non la chiede più da solo:
              </p>
              {ios ? (
                <p className="mt-1">
                  Su iPhone apri{" "}
                  <strong>Impostazioni → Privacy e sicurezza → Localizzazione</strong>, attivala e
                  scegli <strong>Safari</strong> (o l'app Ciao Rock) → “Mentre usi l'app”. Da Safari
                  puoi anche toccare <strong>aA</strong> accanto all'indirizzo → Impostazioni sito
                  web → Posizione → Consenti.
                </p>
              ) : (
                <p className="mt-1">
                  Tocca il <strong>lucchetto</strong> accanto all'indirizzo → Autorizzazioni →
                  Posizione → <strong>Consenti</strong>. Se hai aggiunto Ciao Rock alla schermata
                  home: Impostazioni del telefono → App → Chrome → Autorizzazioni → Posizione.
                </p>
              )}
              <p className="mt-1">Poi torna qui e tocca il pulsante qui sopra.</p>
            </div>
          )}
        </>
      )}
    </section>
  );
}

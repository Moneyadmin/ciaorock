import { showNotification } from "@/lib/notify";
import { submitRockRating } from "@/lib/points.functions";
import { createFileRoute, useNavigate } from "@tanstack/react-router";
import { useServerFn } from "@tanstack/react-start";
import { Suspense, lazy, useCallback, useEffect, useRef, useState } from "react";
import {
  Camera,
  CheckCircle2,
  Gem,
  Lightbulb,
  Loader2,
  LocateFixed,
  MapPin,
  Navigation,
  Repeat2,
  ScanSearch,
  SearchX,
  Star,
  Trophy,
  WifiOff,
  Zap,
} from "lucide-react";
import { AppShell } from "@/components/AppShell";
import { InstallPrompt } from "@/components/InstallPrompt";
import { CoopPanel, useCoopMissions } from "@/components/CoopPanel";
import { Tutorial, tutorialPending } from "@/components/Tutorial";
import { supabase } from "@/integrations/supabase/client";
import {
  fetchDoubleDays,
  fetchMyFoundIds,
  forgetRockPhoto,
  fetchRockLore,
  fetchRockPhoto,
  fetchRocks,
  moveRock,
  registerFind,
  reportMissingRock,
  type RockRow,
} from "@/lib/api";
import { adminMoveRock } from "@/lib/admin.functions";
import { importLegacyRocks } from "@/lib/legacy";
import { announceRewards } from "@/lib/rewards";
import { checkCameraPhoto } from "@/lib/photo-origin";
import { CAMERA_TIP, clearCameraOpen, markCameraOpen, takeInterruptedCamera } from "@/lib/camera";
import { enqueue, readQueue } from "@/lib/offline";
import {
  DEFAULT_POSITION,
  compressImage,
  distanceMeters,
  formatDistance,
  getPrecisePosition,
} from "@/lib/rockdex";
import { flushQueue } from "@/lib/sync";
import { useSession } from "@/lib/useSession";
import { avatarGradient, initialOf } from "@/lib/pins";
import { matchRockPhoto } from "@/lib/vision.functions";
import { ADMIN_HOLD_MS, FIND_RADIUS_M, HIDE_RADIUS_M } from "@/lib/rules";

const MapView = lazy(() => import("@/components/MapView"));
const LocationPicker = lazy(() => import("@/components/LocationPicker"));

export const Route = createFileRoute("/")({
  head: () => ({
    meta: [
      { title: "RockDex — Trova sassi dipinti nascosti vicino a te" },
      {
        name: "description",
        content:
          "RockDex è la caccia al tesoro dei sassi dipinti: apri la mappa GPS, segui gli indizi e colleziona i sassi trovati.",
      },
      { property: "og:title", content: "RockDex — La caccia ai sassi dipinti" },
      { property: "og:type", content: "website" },
      { name: "twitter:card", content: "summary" },
      {
        property: "og:description",
        content: "Mappa GPS, indizi e badge: trova e nascondi sassi dipinti nella tua città.",
      },
    ],
  }),
  component: MapPage,
});

type MapFilter = "all" | "todo" | "mine";
const FILTER_KEY = "ciaorock.map-filter";

function notify(title: string, body: string) {
  void showNotification(title, body);
}

function MapPage() {
  const { loading, userId, profile, admin } = useSession();
  const adminMoveRockFn = useServerFn(adminMoveRock);
  const navigate = useNavigate();
  const [position, setPosition] = useState(DEFAULT_POSITION);
  const [rocks, setRocks] = useState<RockRow[]>([]);
  const [foundIds, setFoundIds] = useState<string[]>([]);
  const [selected, setSelected] = useState<RockRow | null>(null);
  const [sheetMode, setSheetMode] = useState<"view" | "find" | "move" | "report">("view");
  const interrupted = useRef<ReturnType<typeof takeInterruptedCamera> | undefined>(undefined);
  const [visible, setVisible] = useState(0);
  const [recenter, setRecenter] = useState(0);
  const [locating, setLocating] = useState(false);
  // Quali sassi mostrare sulla mappa: tutti, quelli che ho trovato o quelli che ho creato.
  const [show, setShow] = useState<MapFilter>("all");
  useEffect(() => {
    try {
      const saved = localStorage.getItem(FILTER_KEY);
      if (saved === "todo" || saved === "mine") setShow(saved);
    } catch {
      /* storage non disponibile: si parte da "tutti" */
    }
  }, []);
  function chooseFilter(value: MapFilter) {
    setShow(value);
    try {
      localStorage.setItem(FILTER_KEY, value);
    } catch {
      /* niente: la scelta vale solo per questa visita */
    }
  }
  const [mounted, setMounted] = useState(false);
  const [online, setOnline] = useState(true);
  const [pending, setPending] = useState(0);
  const [toast, setToast] = useState<string | null>(null);
  const [bonus, setBonus] = useState(1);
  // Admin: sasso da confermare dopo la pressione lunga, e sasso in attesa della nuova posizione.
  const [askMove, setAskMove] = useState<RockRow | null>(null);
  const [moving, setMoving] = useState<RockRow | null>(null);
  const askOpenedAt = useRef(0);

  useEffect(() => setMounted(true), []);
  const [tutorial, setTutorial] = useState(false);

  // Primo accesso: mostra il tutorial una volta sola (per utente, su questo dispositivo).
  useEffect(() => {
    if (userId && profile?.nickname && tutorialPending(userId)) setTutorial(true);
  }, [userId, profile?.nickname]);
  const missions = useCoopMissions(userId);
  const targetIds = missions.filter((m) => m.status === "active").map((m) => m.rock_id);

  // Posizione in tempo reale: segue il GPS solo su questo dispositivo (per la mappa e le
  // distanze). Non viene salvata né mostrata ad altri giocatori.
  useEffect(() => {
    if (!userId || typeof navigator === "undefined" || !navigator.geolocation) return;
    const id = navigator.geolocation.watchPosition(
      (pos) => setPosition({ lat: pos.coords.latitude, lng: pos.coords.longitude }),
      () => undefined,
      { enableHighAccuracy: true, maximumAge: 5000 },
    );
    return () => navigator.geolocation.clearWatch(id);
  }, [userId]);

  // Giornata speciale: messaggio in cima alla mappa + notifica (una volta al giorno).
  useEffect(() => {
    if (!userId) return;
    fetchDoubleDays()
      .then((days) => {
        const today = new Date().toISOString().slice(0, 10);
        const multiplier = days.find((d) => d.day === today)?.multiplier ?? 1;
        setBonus(multiplier);
        if (multiplier <= 1) return;
        const key = `ciaorock.bonus-notified.${today}`;
        if (localStorage.getItem(key)) return;
        localStorage.setItem(key, "1");
        notify(
          "Ciao Rock: giornata speciale! 🎉",
          `Oggi ti regalo un x${multiplier} su tutti i punti che guadagni.`,
        );
      })
      .catch(() => undefined);
  }, [userId]);

  // Notifiche per i sassi vicini (entro 300 m) non ancora trovati.
  useEffect(() => {
    if (!rocks.length) return;
    for (const rock of rocks) {
      if (foundIds.includes(rock.id)) continue;
      if (distanceMeters(position, rock) > 300) continue;
      const key = `ciaorock.near-notified.${rock.id}`;
      if (localStorage.getItem(key)) continue;
      localStorage.setItem(key, "1");
      notify(
        "C'è un sasso vicino a te! 🪨",
        `"${rock.name}" è a ${formatDistance(distanceMeters(position, rock))} da qui.`,
      );
    }
  }, [rocks, foundIds, position]);

  useEffect(() => {
    if (!loading && (!userId || !profile?.nickname)) navigate({ to: "/auth" });
  }, [loading, userId, profile, navigate]);

  const reload = useCallback(async () => {
    try {
      const list = await fetchRocks();
      setRocks(list);
      if (userId) {
        setFoundIds(await fetchMyFoundIds(userId));
      }
    } catch {
      /* offline: keep whatever we already show */
    }
  }, [userId]);

  // Il telefono ha chiuso l'app mentre la fotocamera era aperta: riapriamo il sasso dov'era.
  useEffect(() => {
    if (interrupted.current === undefined) interrupted.current = takeInterruptedCamera();
    const ctx = interrupted.current;
    if (!ctx || ctx.kind !== "sheet" || !rocks.length) return;
    interrupted.current = null;
    const rock = rocks.find((r) => r.id === ctx.rockId);
    if (!rock) return;
    setSheetMode(ctx.mode);
    setSelected(rock);
    setToast(CAMERA_TIP);
  }, [rocks]);

  // La mappa si aggiorna ogni 2 minuti (solo con l'app in primo piano) e dopo le proprie azioni.
  // Niente tempo reale su sassi e ritrovamenti: ogni modifica di chiunque mandava a tutti la foto
  // del sasso e faceva riscaricare l'elenco, consumando la banda (egress) di Supabase.
  useEffect(() => {
    if (!userId) return;
    void reload();
    const tick = () => {
      if (document.visibilityState === "visible") void reload();
    };
    const timer = window.setInterval(tick, 120_000);
    document.addEventListener("visibilitychange", tick);
    return () => {
      window.clearInterval(timer);
      document.removeEventListener("visibilitychange", tick);
    };
  }, [userId, reload]);

  useEffect(() => {
    setOnline(navigator.onLine);
    setPending(readQueue().length);
    const sync = async () => {
      setOnline(navigator.onLine);
      const { synced, rejected } = await flushQueue(userId);
      setPending(readQueue().length);
      if (synced > 0) {
        setToast(
          `${synced} azione${synced === 1 ? "" : "i"} offline sincronizzat${synced === 1 ? "a" : "e"} ✅`,
        );
        void reload();
      }
      if (rejected > 0) {
        setToast(
          `${rejected} azion${rejected === 1 ? "e" : "i"} offline rifiutat${rejected === 1 ? "a" : "e"} (foto non valida o troppo lontano dal sasso)`,
        );
      }
    };
    const queueChanged = () => setPending(readQueue().length);
    window.addEventListener("online", sync);
    window.addEventListener("offline", () => setOnline(false));
    window.addEventListener("rockdex-queue", queueChanged);
    void sync();
    return () => {
      window.removeEventListener("online", sync);
      window.removeEventListener("rockdex-queue", queueChanged);
    };
  }, [userId, reload]);

  useEffect(() => {
    if (!toast) return;
    const timer = setTimeout(() => setToast(null), 4000);
    return () => clearTimeout(timer);
  }, [toast]);

  // Recupera i sassi creati con le versioni precedenti (salvati solo su questo dispositivo).
  useEffect(() => {
    if (!userId) return;
    importLegacyRocks()
      .then((n) => {
        if (n > 0) {
          setToast(
            `${n} sass${n === 1 ? "o" : "i"} delle versioni precedenti importat${n === 1 ? "o" : "i"} 🪨`,
          );
          void reload();
        }
      })
      .catch(() => undefined);
  }, [userId, reload]);

  useEffect(() => {
    getPrecisePosition()
      .then((pos) => setPosition({ lat: pos.lat, lng: pos.lng }))
      .catch(() => undefined);
  }, []);

  const nickname = profile?.nickname ?? "";

  /** Porta la mappa sulla posizione attuale: subito sull'ultima nota, poi su quella aggiornata. */
  async function locateMe() {
    setRecenter((n) => n + 1);
    setLocating(true);
    try {
      const pos = await getPrecisePosition();
      setPosition({ lat: pos.lat, lng: pos.lng });
      setRecenter((n) => n + 1);
    } catch {
      // resta centrata sull'ultima posizione nota; avvisiamo solo se non ne abbiamo nessuna
      if (position.lat === DEFAULT_POSITION.lat && position.lng === DEFAULT_POSITION.lng) {
        setToast(
          "Non riesco a trovare la tua posizione: attiva il GPS dal tuo profilo (sezione Posizione).",
        );
      }
    } finally {
      setLocating(false);
    }
  }
  const foundSet = new Set(foundIds);
  const createdCount = rocks.filter((r) => r.creator_id === userId).length;
  // da trovare: né già trovati né creati da me
  const todoRocks = rocks.filter((r) => !foundSet.has(r.id) && r.creator_id !== userId);
  const shownRocks =
    show === "todo"
      ? todoRocks
      : show === "mine"
        ? rocks.filter((r) => r.creator_id === userId)
        : rocks;

  useEffect(() => {
    if (!moving) return;
    const onKey = (event: KeyboardEvent) => {
      if (event.key === "Escape") setMoving(null);
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [moving]);

  const handleAdminMove = useCallback(
    async (rock: RockRow, lat: number, lng: number) => {
      setMoving(null);
      try {
        await adminMoveRockFn({ data: { rockId: rock.id, lat, lng } });
        setToast(`"${rock.name}" spostato nella nuova posizione ✅`);
        void reload();
      } catch (err) {
        setToast(err instanceof Error ? err.message : "Spostamento non riuscito");
        void reload();
      }
    },
    [adminMoveRockFn, reload],
  );

  return (
    <AppShell title="Mappa" bare>
      <div className="relative h-[100dvh] w-full">
        <div className="absolute inset-0">
          {mounted ? (
            <Suspense fallback={<MapSkeleton />}>
              <MapView
                rocks={shownRocks}
                recenter={recenter}
                userId={userId}
                me={position}
                targetIds={targetIds}
                foundIds={foundIds}
                onSelect={(r) => {
                  setSheetMode("view");
                  setSelected(r);
                }}
                onVisibleCount={setVisible}
                adminMove={admin && !askMove}
                armedId={moving?.id ?? null}
                onAdminMove={handleAdminMove}
                onAdminHoldStart={() =>
                  setToast(
                    `Admin: continua a tenere premuto ${ADMIN_HOLD_MS / 1000} secondi per spostare il sasso…`,
                  )
                }
                onAdminHoldCancel={() => setToast(null)}
                onAdminHoldDone={(rock) => {
                  setToast(null);
                  setSelected(null);
                  askOpenedAt.current = Date.now();
                  setAskMove(rock);
                }}
              />
            </Suspense>
          ) : (
            <MapSkeleton />
          )}
        </div>

        <div className="pointer-events-none absolute inset-x-0 top-0 z-[900] space-y-2 p-3 pt-[max(0.75rem,env(safe-area-inset-top))]">
          <div className="glass pointer-events-auto rounded-[1.6rem] p-2.5">
            <div className="flex items-center gap-3 pr-1.5">
              <span
                className="grid h-12 w-12 shrink-0 place-items-center rounded-2xl font-display text-xl text-white"
                style={{ background: avatarGradient(nickname || "?") }}
              >
                {initialOf(nickname || "?")}
              </span>
              <div className="min-w-0 flex-1">
                <p className="truncate font-display text-xl leading-tight">Ciao {nickname}!</p>
                <div className="mt-1 flex flex-wrap gap-1.5 text-[11px] font-bold">
                  <span className="inline-flex items-center gap-1 rounded-full bg-secondary px-2 py-0.5 text-secondary-foreground">
                    <MapPin className="h-3 w-3" strokeWidth={2.6} />
                    {visible} qui
                  </span>
                  <span className="inline-flex items-center gap-1 rounded-full bg-muted px-2 py-0.5 text-muted-foreground">
                    <Gem className="h-3 w-3" strokeWidth={2.6} />
                    {rocks.length} totali
                  </span>
                  <span className="inline-flex items-center gap-1 rounded-full bg-moss/15 px-2 py-0.5 text-[oklch(0.45_0.12_162)]">
                    <CheckCircle2 className="h-3 w-3" strokeWidth={2.6} />
                    {foundIds.length} trovati
                  </span>
                </div>
              </div>
            </div>
            <div
              role="radiogroup"
              aria-label="Sassi da mostrare sulla mappa"
              className="mt-2 flex gap-1 rounded-xl bg-muted/70 p-0.5 text-[11px] font-extrabold"
            >
              {(
                [
                  ["all", "Tutti", rocks.length],
                  ["todo", "Da trovare", todoRocks.length],
                  ["mine", "Creati", createdCount],
                ] as const
              ).map(([value, label, count]) => (
                <button
                  key={value}
                  type="button"
                  role="radio"
                  aria-checked={show === value}
                  onClick={() => chooseFilter(value)}
                  className={`press flex flex-1 items-center justify-center gap-1 rounded-lg py-1.5 ${
                    show === value
                      ? "bg-ink text-ink-foreground shadow-pebble"
                      : "text-muted-foreground"
                  }`}
                >
                  {label}
                  <span className={show === value ? "opacity-70" : "opacity-60"}>{count}</span>
                </button>
              ))}
            </div>
          </div>
          {userId && (
            <CoopPanel
              userId={userId}
              missions={missions}
              onGoToRock={(rockId) => {
                const rock = rocks.find((r) => r.id === rockId);
                if (rock) setSelected(rock);
                else setToast("Il sasso della missione non è più sulla mappa.");
              }}
            />
          )}
          {bonus > 1 && (
            <div className="pointer-events-auto flex items-center gap-2 rounded-2xl bg-lime px-3.5 py-2.5 text-xs font-extrabold text-lime-foreground shadow-pebble">
              <span className="grid h-7 w-7 shrink-0 place-items-center rounded-full bg-ink text-lime">
                <Zap className="h-4 w-4" fill="currentColor" />
              </span>
              Giornata speciale: oggi tutti i punti valgono x{bonus}!
            </div>
          )}
          {(!online || pending > 0) && (
            <div className="glass pointer-events-auto flex items-center gap-2 rounded-2xl px-3.5 py-2.5 text-xs font-bold text-muted-foreground">
              <WifiOff className="h-4 w-4 shrink-0" />
              {online
                ? `${pending} azione in attesa di sincronizzazione`
                : "Modalità offline: le tue azioni verranno salvate e inviate al ritorno del segnale"}
            </div>
          )}
          {toast && (
            <div className="pointer-events-auto animate-in fade-in slide-in-from-top-2 rounded-2xl bg-ink px-4 py-3 text-xs font-bold text-ink-foreground shadow-lift">
              {toast}
            </div>
          )}
        </div>

        {!moving && (
          <button
            type="button"
            onClick={() => void locateMe()}
            aria-label="Vai alla mia posizione"
            className="press glass absolute bottom-[calc(env(safe-area-inset-bottom)+7.25rem)] right-3 z-[900] grid h-12 w-12 place-items-center rounded-2xl text-primary shadow-lift"
          >
            {locating ? (
              <Loader2 className="h-5 w-5 animate-spin" />
            ) : (
              <LocateFixed className="h-5 w-5" strokeWidth={2.4} />
            )}
          </button>
        )}

        {moving && (
          <div className="pointer-events-none absolute inset-x-0 bottom-0 z-[950] p-3 pb-[calc(env(safe-area-inset-bottom)+6.5rem)]">
            <div className="pointer-events-auto mx-auto flex max-w-md items-center gap-3 rounded-2xl bg-ink px-4 py-3 text-ink-foreground shadow-lift animate-in fade-in slide-in-from-bottom-2">
              <p className="flex-1 text-xs font-bold">
                Tocca il punto della mappa dove spostare “{moving.name}”
              </p>
              <button
                type="button"
                onClick={() => {
                  setMoving(null);
                  setToast("Spostamento annullato: il sasso è rimasto dov'era.");
                }}
                className="press shrink-0 rounded-xl bg-white/15 px-3.5 py-2 text-xs font-extrabold"
              >
                Esci senza spostare
              </button>
            </div>
          </div>
        )}

        {askMove && (
          <div
            className="fixed inset-0 z-[1070] grid place-items-center bg-ink/40 p-6 backdrop-blur-[2px] animate-in fade-in"
            onClick={() => {
              // il dito che si stacca dalla pressione lunga non deve chiudere subito la domanda
              if (Date.now() - askOpenedAt.current > 700) setAskMove(null);
            }}
          >
            <div
              role="alertdialog"
              aria-labelledby="move-title"
              className="w-full max-w-sm rounded-[1.75rem] bg-card p-5 shadow-lift"
              onClick={(e) => e.stopPropagation()}
            >
              <h2 id="move-title" className="text-xl leading-tight">
                Vuoi spostare questo sasso?
              </h2>
              <p className="mt-1 text-sm text-muted-foreground">
                “{askMove.name}”: dopo la conferma tocca la mappa nel punto in cui metterlo. Puoi
                sempre uscire senza spostarlo.
              </p>
              <div className="mt-4 flex gap-2">
                <button
                  type="button"
                  onClick={() => setAskMove(null)}
                  className="press flex-1 rounded-2xl bg-muted py-3 text-sm font-extrabold text-muted-foreground"
                >
                  No
                </button>
                <button
                  type="button"
                  onClick={() => {
                    setMoving(askMove);
                    setAskMove(null);
                  }}
                  className="press bg-brand flex-[1.4] rounded-2xl py-3 text-sm font-extrabold text-white shadow-glow"
                >
                  Sì, spostalo
                </button>
              </div>
            </div>
          </div>
        )}

        {selected && (
          <RockSheet
            key={selected.id}
            rock={selected}
            userId={userId}
            me={position}
            found={foundIds.includes(selected.id)}
            mine={selected.creator_id === userId}
            initialMode={sheetMode}
            onClose={() => {
              setSelected(null);
              setSheetMode("view");
            }}
            onDone={(message) => {
              setToast(message);
              setSelected(null);
              void reload();
              void announceRewards();
            }}
          />
        )}

        {tutorial && userId && <Tutorial userId={userId} onClose={() => setTutorial(false)} />}
        {mounted && !tutorial && <InstallPrompt />}
      </div>
    </AppShell>
  );
}

function MapSkeleton() {
  return (
    <div className="grid h-full w-full place-items-center bg-muted text-sm font-semibold text-muted-foreground">
      <span className="inline-flex items-center gap-2">
        <Loader2 className="h-4 w-4 animate-spin" /> Caricamento mappa…
      </span>
    </div>
  );
}

function RockSheet({
  rock,
  userId,
  me,
  found,
  mine,
  initialMode = "view",
  onClose,
  onDone,
}: {
  initialMode?: "view" | "find" | "move" | "report";
  rock: RockRow;
  userId: string | null;
  me: { lat: number; lng: number };
  found: boolean;
  mine: boolean;
  onClose: () => void;
  onDone: (message: string) => void;
}) {
  const [photo, setPhoto] = useState<string | null>(null);
  const [mode, setMode] = useState<"view" | "find" | "move" | "report">(initialMode);
  const [lore, setLore] = useState<string | null>(null);
  const [proof, setProof] = useState<string | null>(null);
  const [clue, setClue] = useState(rock.clue);
  const [target, setTarget] = useState({ lat: rock.lat, lng: rock.lng });
  const [busy, setBusy] = useState(false);
  const [rating, setRating] = useState(false);
  const [stars, setStars] = useState<number | null>(null);
  const [feedback, setFeedback] = useState("");
  const submitRating = useServerFn(submitRockRating);
  const [error, setError] = useState<string | null>(null);
  const [checking, setChecking] = useState(false);
  const [approved, setApproved] = useState(false);
  const [verdict, setVerdict] = useState<string | null>(null);
  const [token, setToken] = useState<string | undefined>(undefined);
  const fileRef = useRef<HTMLInputElement | null>(null);
  const galleryRef = useRef<HTMLInputElement | null>(null);
  const comparePhoto = useServerFn(matchRockPhoto);
  const distance = distanceMeters(me, rock);
  const near = distance <= FIND_RADIUS_M;
  const canMove = mine || found;

  useEffect(() => {
    let active = true;
    fetchRockLore(rock.id)
      .then((value) => {
        if (active) setLore(value);
      })
      .catch(() => undefined);
    return () => {
      active = false;
    };
  }, [rock.id]);

  useEffect(() => {
    let active = true;
    fetchRockPhoto(rock.id)
      .then((value) => {
        if (active) setPhoto(value);
      })
      .catch(() => undefined);
    return () => {
      active = false;
    };
  }, [rock.id]);

  useEffect(() => {
    if (mode !== "move") return;
    getPrecisePosition()
      .then((pos) => setTarget({ lat: pos.lat, lng: pos.lng }))
      .catch(() => undefined);
  }, [mode]);

  function openCamera() {
    if (mode !== "view") markCameraOpen({ kind: "sheet", rockId: rock.id, mode });
    fileRef.current?.click();
  }

  /** Dalla galleria: solo foto della fotocamera (niente screenshot né immagini scaricate). */
  async function pickFromGallery(input: HTMLInputElement) {
    const file = input.files?.[0];
    input.value = "";
    if (!file) return;
    if (mode === "find" || mode === "move") {
      const origin = await checkCameraPhoto(file);
      if (!origin.ok) {
        setError(origin.message);
        return;
      }
    }
    await pickProof(file);
  }

  async function pickProof(file: File | undefined) {
    clearCameraOpen();
    if (!file) return;
    setError(null);
    setApproved(false);
    setVerdict(null);
    setToken(undefined);
    const dataUrl = await compressImage(file);
    setProof(dataUrl);
    if (mode === "report") return; // foto del punto vuoto: niente verifica AI
    if (!navigator.onLine) {
      setVerdict("Offline: la verifica AI verrà fatta al ritorno del segnale.");
      return;
    }
    setChecking(true);
    try {
      const res = await comparePhoto({ data: { rockId: rock.id, photo: dataUrl } });
      setApproved(res.approved);
      setVerdict(res.message);
      setToken(res.token);
    } catch {
      setApproved(false);
      setVerdict("Verifica della foto non riuscita. Riprova.");
    } finally {
      setChecking(false);
    }
  }

  function proofBlocked() {
    if (checking) {
      setError("Attendi la verifica AI della foto.");
      return true;
    }
    if (navigator.onLine && !approved) {
      setError(
        "La verifica AI non ha riconosciuto un sasso dipinto nella foto: scatta una foto nitida del sasso.",
      );
      return true;
    }
    return false;
  }

  function tooFar() {
    if (near) return false;
    setError(
      `Sei a ${formatDistance(distance)} dal sasso: avvicinati a meno di ${FIND_RADIUS_M} m e riprova.`,
    );
    return true;
  }

  async function confirmFind() {
    if (tooFar()) return;
    if (!proof) return setError("Serve la foto-prova del sasso che hai trovato.");
    if (proofBlocked()) return;
    setBusy(true);
    setError(null);
    try {
      if (!navigator.onLine) {
        enqueue({
          kind: "find",
          payload: { rockId: rock.id, photo: proof, lat: me.lat, lng: me.lng },
        });
        onDone("Ritrovamento salvato offline: lo invio appena torna il segnale 📴");
        return;
      }
      await registerFind({ rockId: rock.id, photo: proof, lat: me.lat, lng: me.lng, token });
      setRating(true);
    } catch (err) {
      setError(err instanceof Error ? err.message : "Registrazione non riuscita.");
    } finally {
      setBusy(false);
    }
  }

  async function confirmReport() {
    if (tooFar()) return;
    if (!proof) return setError("Scatta una foto del punto in cui dovrebbe essere il sasso.");
    if (!navigator.onLine) return setError("Serve la connessione per inviare la segnalazione.");
    setBusy(true);
    setError(null);
    try {
      await reportMissingRock({ rockId: rock.id, photo: proof, lat: me.lat, lng: me.lng });
      onDone(
        "Segnalazione inviata, grazie! Se altri giocatori confermano, lo staff controllerà 🔎",
      );
    } catch (err) {
      setError(err instanceof Error ? err.message : "Segnalazione non riuscita.");
    } finally {
      setBusy(false);
    }
  }

  async function confirmMove() {
    if (tooFar()) return;
    if (distanceMeters(me, target) > HIDE_RADIUS_M) {
      return setError(
        `Il nuovo nascondiglio deve essere vicino a dove ti trovi (entro ${HIDE_RADIUS_M} m).`,
      );
    }
    if (!proof) return setError("Carica la foto del sasso nel nuovo nascondiglio.");
    if (proofBlocked()) return;
    if (clue.trim().length < 10) return setError("Scrivi un nuovo indizio di almeno 10 caratteri.");
    if (!userId) return setError("Sessione scaduta: accedi di nuovo.");
    setBusy(true);
    setError(null);
    try {
      if (!navigator.onLine) {
        enqueue({
          kind: "move",
          payload: {
            rockId: rock.id,
            clue: clue.trim(),
            photo: proof,
            lat: target.lat,
            lng: target.lng,
            fromLat: me.lat,
            fromLng: me.lng,
          },
        });
        onDone("Spostamento salvato offline: lo invio appena torna il segnale 📴");
        return;
      }
      await moveRock({
        rockId: rock.id,
        clue: clue.trim(),
        photo: proof,
        lat: target.lat,
        lng: target.lng,
        fromLat: me.lat,
        fromLng: me.lng,
        token,
      });
      forgetRockPhoto(rock.id);
      onDone(`“${rock.name}” è stato nascosto in un nuovo posto 🪨`);
    } catch (err) {
      setError(err instanceof Error ? err.message : "Spostamento non riuscito.");
    } finally {
      setBusy(false);
    }
  }

  if (rating) {
    const finish = (msg: string) =>
      onDone(`Hai trovato “${rock.name}”! 🎉 +${rock.points} punti. ${msg}`);
    return (
      <div className="absolute inset-0 z-[1050] grid place-items-center bg-ink/50 p-5 backdrop-blur-sm">
        <div className="pebble-card w-full max-w-sm space-y-4 rounded-[2rem] bg-card p-6 text-center animate-in zoom-in-95 fade-in">
          <span className="bg-brand mx-auto grid h-16 w-16 place-items-center rounded-3xl text-white shadow-glow">
            <Trophy className="h-8 w-8" strokeWidth={2.4} />
          </span>
          <h2 className="text-2xl leading-tight">Quanto era difficile trovarlo?</h2>
          <p className="text-sm text-muted-foreground">
            0 stelle = banale · 5 stelle = difficilissimo
          </p>
          <div className="flex items-center justify-center gap-1.5">
            {[0, 1, 2, 3, 4, 5].map((n) => {
              const on = stars != null && n <= stars && n > 0;
              return (
                <button
                  key={n}
                  type="button"
                  aria-label={`${n} stelle`}
                  aria-pressed={stars === n}
                  disabled={busy}
                  onClick={() => setStars(n)}
                  className={
                    n === 0
                      ? `press mr-1 grid h-9 w-9 place-items-center rounded-full text-sm font-extrabold ${
                          stars === 0 ? "bg-ink text-white" : "bg-muted text-muted-foreground"
                        }`
                      : "press"
                  }
                >
                  {n === 0 ? (
                    "0"
                  ) : (
                    <Star
                      className={`h-9 w-9 ${on ? "text-sun" : "text-border"}`}
                      fill="currentColor"
                      strokeWidth={1.5}
                    />
                  )}
                </button>
              );
            })}
          </div>
          <textarea
            value={feedback}
            onChange={(e) => setFeedback(e.target.value.slice(0, 500))}
            rows={3}
            placeholder="Com'è stato trovarlo? es. “banale, era in piena vista” oppure “difficilissimo, mimetizzato tra i sassi”"
            className="w-full rounded-2xl border border-input bg-background px-4 py-3 text-sm outline-none focus:border-ring focus:ring-4 focus:ring-ring/15"
          />
          <button
            type="button"
            disabled={busy || stars == null}
            onClick={async () => {
              if (stars == null) return;
              setBusy(true);
              try {
                await submitRating({ data: { rockId: rock.id, stars, feedback } });
                finish("Grazie per il voto ⭐");
              } catch {
                finish("Voto non salvato.");
              }
            }}
            className="press bg-brand w-full rounded-2xl py-3.5 font-extrabold text-white shadow-glow disabled:opacity-50"
          >
            {busy ? "Invio…" : "Invia valutazione"}
          </button>
          <p className="text-xs text-muted-foreground">
            Dopo almeno 3 voti, i punti del sasso salgono o scendono in base a stelle e commenti.
          </p>
          <button
            type="button"
            onClick={() => finish("")}
            className="press text-sm font-bold text-muted-foreground"
          >
            Salta
          </button>
        </div>
      </div>
    );
  }

  return (
    <div
      className="absolute inset-0 z-[1050] flex items-end bg-ink/40 backdrop-blur-[2px] animate-in fade-in"
      onClick={onClose}
    >
      <div
        className="max-h-[90dvh] w-full overflow-y-auto rounded-t-[2.25rem] bg-card p-4 pb-[max(1.5rem,env(safe-area-inset-bottom))] shadow-lift animate-in slide-in-from-bottom-10 duration-300"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="mx-auto mb-3 h-1.5 w-10 rounded-full bg-border" />
        <div className="relative">
          {photo ? (
            <img
              src={photo}
              alt={`Sasso dipinto: ${rock.name}`}
              className="h-52 w-full rounded-[1.6rem] object-cover"
              loading="lazy"
            />
          ) : (
            <div className="grid h-52 w-full place-items-center rounded-[1.6rem] bg-muted text-sm font-semibold text-muted-foreground">
              <span className="inline-flex items-center gap-2">
                <Loader2 className="h-4 w-4 animate-spin" /> Caricamento foto…
              </span>
            </div>
          )}
          <span className="bg-brand absolute right-3 top-3 rounded-full px-3 py-1.5 font-display text-sm text-white shadow-glow">
            {rock.points} pt
          </span>
          {found && (
            <span className="absolute left-3 top-3 inline-flex items-center gap-1 rounded-full bg-moss px-3 py-1.5 text-xs font-extrabold text-white">
              <CheckCircle2 className="h-3.5 w-3.5" strokeWidth={3} /> Trovato
            </span>
          )}
        </div>
        <div className="mt-4 flex items-start justify-between gap-3 px-1">
          <div className="min-w-0">
            <h2 className="text-[1.75rem] leading-tight">{rock.name}</h2>
            <p className="mt-0.5 text-sm text-muted-foreground">
              Creato da <span className="font-bold text-foreground">@{rock.creator_nickname}</span>
              {rock.hider_nickname && rock.hider_nickname !== rock.creator_nickname
                ? ` · nascosto da @${rock.hider_nickname}`
                : ""}
            </p>
          </div>
          <DifficultyChip level={rock.difficulty} />
        </div>
        {rock.gang_name && (
          <p className="mt-2 inline-flex items-center gap-1.5 rounded-full bg-ink px-3 py-1 text-xs font-extrabold text-ink-foreground">
            {rock.gang_emblem} Sasso della gang {rock.gang_name}
          </p>
        )}

        <div className="mt-4 flex gap-3 rounded-[1.4rem] bg-secondary p-4">
          <span className="grid h-9 w-9 shrink-0 place-items-center rounded-xl bg-primary text-primary-foreground">
            <Lightbulb className="h-5 w-5" strokeWidth={2.4} />
          </span>
          <div>
            <p className="text-[11px] font-extrabold uppercase tracking-wider text-secondary-foreground">
              Indizio
            </p>
            <p className="mt-0.5 text-[15px] font-medium leading-snug">{rock.clue}</p>
          </div>
        </div>

        {lore && (
          <div className="mt-3 rounded-[1.4rem] bg-sun/20 p-4">
            <p className="text-[11px] font-extrabold uppercase tracking-wider text-ink/70">
              📜 La storia del sasso
            </p>
            <p className="mt-1 whitespace-pre-line text-[15px] leading-snug">{lore}</p>
          </div>
        )}

        <div className="mt-3 grid grid-cols-2 gap-2 text-[13px] font-bold">
          <StatChip
            icon={<Navigation className="h-4 w-4" />}
            label={formatDistance(distanceMeters(me, rock))}
          />
          <StatChip
            icon={<Trophy className="h-4 w-4" />}
            label={`Trovato ${rock.found_count} volte`}
          />
          <StatChip
            icon={<Repeat2 className="h-4 w-4" />}
            label={`Spostato ${rock.move_count} volte`}
          />
          {rock.rating_count > 0 && rock.rating_avg != null && (
            <StatChip
              icon={<Star className="h-4 w-4 text-sun" fill="currentColor" />}
              label={`${rock.rating_avg.toFixed(1)} (${rock.rating_count} voti)`}
            />
          )}
        </div>

        {mode !== "view" && (
          <div className="mt-4 space-y-3">
            <button
              type="button"
              onClick={openCamera}
              className="press grid h-44 w-full place-items-center overflow-hidden rounded-[1.4rem] border-2 border-dashed border-primary/35 bg-secondary/60"
            >
              {proof ? (
                <img src={proof} alt="Foto-prova" className="h-full w-full object-cover" />
              ) : (
                <span className="flex flex-col items-center gap-2 px-6 text-center text-sm font-semibold text-secondary-foreground">
                  <span className="bg-brand grid h-12 w-12 place-items-center rounded-2xl text-white shadow-glow">
                    <Camera className="h-6 w-6" />
                  </span>
                  {mode === "report"
                    ? "Tocca per fotografare il punto in cui dovrebbe essere il sasso"
                    : `Tocca per scattare la foto${
                        mode === "find" ? "-prova del ritrovamento" : " del nuovo nascondiglio"
                      }`}
                </span>
              )}
            </button>
            <input
              ref={fileRef}
              type="file"
              accept="image/*"
              capture="environment"
              className="hidden"
              onChange={(e) => void pickProof(e.target.files?.[0])}
            />
            <input
              ref={galleryRef}
              type="file"
              accept="image/jpeg,image/heic,image/heif"
              className="hidden"
              onChange={(e) => void pickFromGallery(e.target)}
            />
            <button
              type="button"
              onClick={() => galleryRef.current?.click()}
              className="press w-full text-center text-xs font-extrabold text-primary"
            >
              Oppure scegli la foto dalla galleria
            </button>

            {(checking || verdict) && (
              <div
                className={`flex items-start gap-2 rounded-2xl p-3 text-sm font-semibold ${
                  checking
                    ? "bg-muted text-muted-foreground"
                    : approved
                      ? "bg-moss/15 text-foreground"
                      : "bg-destructive/10 text-destructive"
                }`}
              >
                {checking ? (
                  <>
                    <ScanSearch className="mt-0.5 h-4 w-4 shrink-0 animate-pulse" /> Verifica AI
                    della foto in corso…
                  </>
                ) : (
                  verdict
                )}
              </div>
            )}

            {mode === "report" && (
              <p className="rounded-2xl bg-muted px-4 py-3 text-xs font-semibold text-muted-foreground">
                Hai cercato bene ma il sasso non c'è? Fotografa il punto in cui dovrebbe essere
                secondo l'indizio. Dopo 3 segnalazioni di giocatori diversi lo staff controlla e, se
                serve, lo toglie dalla mappa.
              </p>
            )}

            {mode === "move" && (
              <>
                <textarea
                  value={clue}
                  onChange={(e) => setClue(e.target.value)}
                  rows={3}
                  placeholder="Nuovo indizio per il nuovo nascondiglio"
                  className="w-full rounded-2xl border border-input bg-background px-4 py-3 text-base outline-none focus:border-ring focus:ring-4 focus:ring-ring/15"
                />
                <Suspense
                  fallback={
                    <div className="grid h-56 place-items-center rounded-2xl bg-muted text-sm text-muted-foreground">
                      Caricamento mappa…
                    </div>
                  }
                >
                  <LocationPicker value={target} onChange={setTarget} />
                </Suspense>
                <p className="font-mono text-xs text-muted-foreground">
                  {target.lat.toFixed(6)}, {target.lng.toFixed(6)}
                </p>
              </>
            )}

            {error && <p className="text-sm font-semibold text-destructive">{error}</p>}

            <div className="flex gap-2">
              <button
                type="button"
                onClick={() => {
                  setMode("view");
                  setProof(null);
                  setError(null);
                  setApproved(false);
                  setVerdict(null);
                  setToken(undefined);
                }}
                className="press flex-1 rounded-2xl bg-muted py-3.5 text-sm font-extrabold text-muted-foreground"
              >
                Annulla
              </button>
              <button
                type="button"
                disabled={busy}
                onClick={() =>
                  void (mode === "find"
                    ? confirmFind()
                    : mode === "report"
                      ? confirmReport()
                      : confirmMove())
                }
                className="press bg-brand flex-[1.4] rounded-2xl py-3.5 text-sm font-extrabold text-white shadow-glow disabled:opacity-60"
              >
                {busy
                  ? "Invio…"
                  : mode === "find"
                    ? "Conferma ritrovamento"
                    : mode === "report"
                      ? "Invia segnalazione"
                      : "Conferma spostamento"}
              </button>
            </div>
          </div>
        )}

        {mode === "view" && (
          <div className="mt-5 space-y-2">
            {!found && !mine && !near && (
              <p className="flex items-center gap-2 rounded-2xl bg-muted px-4 py-3 text-sm font-semibold text-muted-foreground">
                <Navigation className="h-4 w-4 shrink-0 text-primary" />
                Avvicinati a meno di {FIND_RADIUS_M} m per registrare il ritrovamento.
              </p>
            )}
            <button
              type="button"
              onClick={() => setMode("find")}
              disabled={found || mine || !near}
              className="press bg-brand flex w-full items-center justify-center gap-2 rounded-2xl py-4 text-base font-extrabold text-white shadow-glow disabled:bg-none disabled:bg-muted disabled:text-muted-foreground disabled:shadow-none"
            >
              {found ? (
                <>
                  <CheckCircle2 className="h-5 w-5" strokeWidth={2.6} /> Già trovato
                </>
              ) : mine ? (
                "È un tuo sasso"
              ) : (
                <>
                  <Camera className="h-5 w-5" strokeWidth={2.6} /> L'ho trovato! (con foto-prova)
                </>
              )}
            </button>
            <button
              type="button"
              onClick={() => setMode("move")}
              disabled={!canMove || !near}
              className="press flex w-full items-center justify-center gap-2 rounded-2xl bg-secondary py-4 text-base font-extrabold text-secondary-foreground disabled:opacity-50"
            >
              <Repeat2 className="h-5 w-5" strokeWidth={2.6} />
              {canMove ? "Sposta / nascondi di nuovo" : "Trovalo prima di spostarlo"}
            </button>
            {!mine && (
              <button
                type="button"
                onClick={() => setMode("report")}
                disabled={!near}
                className="press flex w-full items-center justify-center gap-2 rounded-2xl py-3 text-sm font-extrabold text-muted-foreground disabled:opacity-50"
              >
                <SearchX className="h-4 w-4" />
                {near
                  ? "Non lo trovi? Segnala che non c'è"
                  : `Per segnalare che non c'è devi essere entro ${FIND_RADIUS_M} m`}
              </button>
            )}
          </div>
        )}
      </div>
    </div>
  );
}

function StatChip({ icon, label }: { icon: React.ReactNode; label: string }) {
  return (
    <span className="flex items-center gap-2 rounded-2xl bg-muted px-3 py-2.5 text-foreground">
      <span className="text-primary">{icon}</span>
      <span className="truncate">{label}</span>
    </span>
  );
}

const DIFFICULTY_STYLE: Record<string, string> = {
  Facile: "bg-moss/15 text-[oklch(0.45_0.12_162)]",
  Medio: "bg-sun/25 text-[oklch(0.45_0.11_70)]",
  Difficile: "bg-paint/15 text-paint",
};

function DifficultyChip({ level }: { level: string }) {
  return (
    <span
      className={`shrink-0 rounded-full px-3 py-1.5 text-xs font-extrabold ${
        DIFFICULTY_STYLE[level] ?? "bg-secondary text-secondary-foreground"
      }`}
    >
      {level}
    </span>
  );
}

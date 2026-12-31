import { createFileRoute, useNavigate } from "@tanstack/react-router";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { useServerFn } from "@tanstack/react-start";
import { useEffect, useRef, useState } from "react";
import {
  Crown,
  Flag,
  Loader2,
  LogOut,
  MessageCircle,
  Pencil,
  SendHorizontal,
  Swords,
  Target,
  Trash2,
  UserMinus,
  Users,
  Zap,
} from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/AppShell";
import { Avatar } from "@/components/Avatar";
import { ConsentGate } from "@/components/ConsentGate";
import { Plate } from "@/components/Plate";
import { supabase } from "@/integrations/supabase/client";
import { createGang, updateGang } from "@/lib/gang.functions";
import {
  boostActive,
  cancelChallenge,
  challengeGang,
  deleteGangMessage,
  fetchGangChallenges,
  fetchGangMessages,
  fetchGangRanking,
  fetchGangWeekly,
  fetchMyGang,
  gangChatAllowed,
  joinGang,
  kickMember,
  leaveGang,
  promoteMember,
  respondChallenge,
  sendGangMessage,
  type GangChallenge,
  type GangMessage,
  type MyGang,
} from "@/lib/gang";
import { useSession } from "@/lib/useSession";
import { useShopItems } from "@/lib/useShop";

export const Route = createFileRoute("/gang")({
  head: () => ({ meta: [{ title: "Gang — Ciao Rock" }] }),
  component: GangPage,
});

const EMBLEMS = [
  "🏴",
  "🦊",
  "🦉",
  "🐺",
  "🐉",
  "🦄",
  "🐙",
  "🦅",
  "🐸",
  "🌋",
  "⚡",
  "🌙",
  "🔥",
  "🍀",
  "💎",
  "🚀",
];

const field =
  "w-full rounded-2xl border border-input bg-card px-4 py-3 text-base outline-none focus:border-ring focus:ring-4 focus:ring-ring/15";

function useMyGang(userId: string | null) {
  return useQuery({
    queryKey: ["my-gang", userId],
    queryFn: () => fetchMyGang(userId!),
    enabled: Boolean(userId),
  });
}

function GangPage() {
  const { loading, userId, profile } = useSession();
  const navigate = useNavigate();
  const mine = useMyGang(userId);

  useEffect(() => {
    if (!loading && (!userId || !profile)) navigate({ to: "/auth" });
  }, [loading, userId, profile, navigate]);

  return (
    <AppShell
      title="Gang"
      subtitle={mine.data ? `${mine.data.gang.emblem} ${mine.data.gang.name}` : "Gioca in squadra"}
    >
      {mine.isLoading || !userId ? (
        <p className="pebble-card flex items-center gap-2 p-5 text-sm font-semibold text-muted-foreground">
          <Loader2 className="h-4 w-4 animate-spin" /> Carico…
        </p>
      ) : mine.data ? (
        <InGang userId={userId} data={mine.data} />
      ) : (
        <NoGang />
      )}
    </AppShell>
  );
}

// ---------------------------------------------------------------------------
// Senza gang: crea o entra
// ---------------------------------------------------------------------------
function NoGang() {
  const { consented, refresh, signOut } = useSession();
  const queryClient = useQueryClient();
  const create = useServerFn(createGang);
  const ranking = useQuery({ queryKey: ["gang-ranking"], queryFn: fetchGangRanking });
  const [name, setName] = useState("");
  const [description, setDescription] = useState("");
  const [emblem, setEmblem] = useState("🏴");
  const [search, setSearch] = useState("");
  const [busy, setBusy] = useState<string | null>(null);
  const [creating, setCreating] = useState(false);

  async function done() {
    await queryClient.invalidateQueries({ queryKey: ["my-gang"] });
    await queryClient.invalidateQueries({ queryKey: ["gang-ranking"] });
  }

  if (!consented) {
    return <ConsentGate reason="gang" hasProfile onDone={refresh} onSignOut={signOut} />;
  }

  async function submit() {
    setBusy("create");
    try {
      const res = await create({ data: { name, description, emblem } });
      if (!res.ok) return void toast.error(res.message);
      toast.success(`${emblem} Gang “${name.trim()}” creata: ora invita i tuoi amici!`);
      await done();
    } catch (err) {
      toast.error(err instanceof Error ? err.message : "Non riuscito");
    } finally {
      setBusy(null);
    }
  }

  async function join(id: string, gangName: string) {
    setBusy(id);
    try {
      await joinGang(id);
      toast.success(`Sei entrato nella gang “${gangName}”!`);
      await done();
    } catch (err) {
      toast.error(err instanceof Error ? err.message : "Non riuscito");
    } finally {
      setBusy(null);
    }
  }

  const list = (ranking.data ?? [])
    .filter((g) => g.name.toLowerCase().includes(search.trim().toLowerCase()))
    .sort((a, b) => b.total - a.total);

  return (
    <div className="space-y-4">
      <div className="bg-brand rounded-[1.75rem] p-5 text-white shadow-glow">
        <p className="font-display text-2xl leading-tight">Unisciti a una gang</p>
        <p className="mt-1 text-sm text-white/85">
          Chat di squadra, sassi di gang che fanno guadagnare punti a tutti, missioni della
          settimana e sfide contro le altre gang.
        </p>
      </div>

      {creating ? (
        <div className="pebble-card space-y-3 p-4">
          <p className="font-bold">Crea la tua gang</p>
          <div className="flex flex-wrap gap-1.5">
            {EMBLEMS.map((e) => (
              <button
                key={e}
                type="button"
                onClick={() => setEmblem(e)}
                aria-label={`Emblema ${e}`}
                className={`press grid h-10 w-10 place-items-center rounded-xl text-xl ${
                  emblem === e ? "bg-brand shadow-glow" : "bg-muted"
                }`}
              >
                {e}
              </button>
            ))}
          </div>
          <input
            value={name}
            onChange={(e) => setName(e.target.value)}
            maxLength={30}
            placeholder="Nome della gang (es. Le Volpi del Parco)"
            className={field}
          />
          <textarea
            value={description}
            onChange={(e) => setDescription(e.target.value)}
            maxLength={300}
            rows={3}
            placeholder="Descrizione: chi siete, dove cercate sassi…"
            className={field}
          />
          <div className="flex gap-2">
            <button
              type="button"
              onClick={() => setCreating(false)}
              className="press flex-1 rounded-2xl bg-muted py-3 text-sm font-extrabold text-muted-foreground"
            >
              Annulla
            </button>
            <button
              type="button"
              disabled={busy !== null || name.trim().length < 3}
              onClick={() => void submit()}
              className="press bg-brand flex-[1.4] rounded-2xl py-3 text-sm font-extrabold text-white shadow-glow disabled:opacity-50"
            >
              {busy === "create" ? (
                <Loader2 className="mx-auto h-4 w-4 animate-spin" />
              ) : (
                "Crea gang"
              )}
            </button>
          </div>
        </div>
      ) : (
        <button
          type="button"
          onClick={() => setCreating(true)}
          className="press flex w-full items-center justify-center gap-2 rounded-2xl bg-ink py-3.5 font-extrabold text-ink-foreground"
        >
          <Flag className="h-5 w-5 text-lime" /> Crea una nuova gang
        </button>
      )}

      <section>
        <h2 className="px-1 text-xl">Entra in una gang</h2>
        <input
          value={search}
          onChange={(e) => setSearch(e.target.value)}
          placeholder="Cerca per nome…"
          className={`${field} mt-2`}
        />
        <div className="mt-2 space-y-2">
          {ranking.isLoading && (
            <p className="flex items-center gap-2 text-sm text-muted-foreground">
              <Loader2 className="h-4 w-4 animate-spin" /> Carico le gang…
            </p>
          )}
          {!ranking.isLoading && list.length === 0 && (
            <p className="pebble-card p-4 text-sm text-muted-foreground">
              Nessuna gang trovata: creane una tu!
            </p>
          )}
          {list.map((g) => (
            <div key={g.id} className="pebble-card flex items-center gap-3 rounded-[1.3rem] p-3">
              <span className="grid h-11 w-11 shrink-0 place-items-center rounded-2xl bg-secondary text-2xl">
                {g.emblem}
              </span>
              <span className="min-w-0 flex-1">
                <span className="block truncate font-extrabold">{g.name}</span>
                <span className="text-xs text-muted-foreground">
                  {g.members}/20 membri · {g.total.toLocaleString("it-IT")} punti
                </span>
              </span>
              <button
                type="button"
                disabled={busy !== null || g.members >= 20}
                onClick={() => void join(g.id, g.name)}
                className="press shrink-0 rounded-xl bg-primary px-3 py-2 text-xs font-extrabold text-primary-foreground disabled:opacity-50"
              >
                {busy === g.id ? (
                  <Loader2 className="h-4 w-4 animate-spin" />
                ) : g.members >= 20 ? (
                  "Piena"
                ) : (
                  "Entra"
                )}
              </button>
            </div>
          ))}
        </div>
      </section>
    </div>
  );
}

// ---------------------------------------------------------------------------
// Nella gang
// ---------------------------------------------------------------------------
function InGang({ userId, data }: { userId: string; data: MyGang }) {
  const [tab, setTab] = useState<"gang" | "chat" | "sfide">("gang");
  return (
    <div className="space-y-4 pb-6">
      <div className="flex gap-1 rounded-2xl bg-muted p-1 text-sm font-extrabold" role="tablist">
        {(
          [
            ["gang", "La gang", Users],
            ["chat", "Chat", MessageCircle],
            ["sfide", "Sfide", Swords],
          ] as const
        ).map(([key, label, Icon]) => (
          <button
            key={key}
            role="tab"
            aria-selected={tab === key}
            onClick={() => setTab(key)}
            className={`press flex flex-1 items-center justify-center gap-1.5 rounded-xl py-2.5 text-xs ${
              tab === key ? "bg-ink text-ink-foreground shadow-pebble" : "text-muted-foreground"
            }`}
          >
            <Icon className="h-4 w-4" /> {label}
          </button>
        ))}
      </div>
      {tab === "gang" && <GangHome userId={userId} data={data} />}
      {tab === "chat" && <GangChat userId={userId} data={data} />}
      {tab === "sfide" && <GangChallenges data={data} />}
    </div>
  );
}

function GangHome({ userId, data }: { userId: string; data: MyGang }) {
  const queryClient = useQueryClient();
  const update = useServerFn(updateGang);
  const { byId } = useShopItems();
  const weekly = useQuery({ queryKey: ["gang-weekly", data.gang.id], queryFn: fetchGangWeekly });
  const ranking = useQuery({ queryKey: ["gang-ranking"], queryFn: fetchGangRanking });
  const [editing, setEditing] = useState(false);
  const [name, setName] = useState(data.gang.name);
  const [description, setDescription] = useState(data.gang.description);
  const [emblem, setEmblem] = useState(data.gang.emblem);
  const [busy, setBusy] = useState(false);

  const sorted = [...(ranking.data ?? [])].sort((a, b) => b.total - a.total);
  const position = sorted.findIndex((g) => g.id === data.gang.id) + 1;
  const me = sorted.find((g) => g.id === data.gang.id);
  const boostUntil = weekly.data?.boost_until ?? data.gang.boost_until;

  async function refresh() {
    await Promise.all([
      queryClient.invalidateQueries({ queryKey: ["my-gang"] }),
      queryClient.invalidateQueries({ queryKey: ["gang-ranking"] }),
    ]);
  }

  async function act(task: () => Promise<unknown>, ok: string) {
    setBusy(true);
    try {
      await task();
      toast.success(ok);
      await refresh();
    } catch (err) {
      toast.error(err instanceof Error ? err.message : "Non riuscito");
    } finally {
      setBusy(false);
    }
  }

  async function save() {
    setBusy(true);
    try {
      const res = await update({ data: { name, description, emblem } });
      if (!res.ok) return void toast.error(res.message);
      toast.success("Gang aggiornata");
      setEditing(false);
      await refresh();
    } finally {
      setBusy(false);
    }
  }

  return (
    <>
      <section className="pebble-card rounded-[1.75rem] p-5">
        {editing ? (
          <div className="space-y-3">
            <div className="flex flex-wrap gap-1.5">
              {EMBLEMS.map((e) => (
                <button
                  key={e}
                  type="button"
                  onClick={() => setEmblem(e)}
                  className={`press grid h-10 w-10 place-items-center rounded-xl text-xl ${
                    emblem === e ? "bg-brand shadow-glow" : "bg-muted"
                  }`}
                >
                  {e}
                </button>
              ))}
            </div>
            <input
              value={name}
              maxLength={30}
              onChange={(e) => setName(e.target.value)}
              className={field}
            />
            <textarea
              value={description}
              maxLength={300}
              rows={3}
              onChange={(e) => setDescription(e.target.value)}
              className={field}
            />
            <div className="flex gap-2">
              <button
                type="button"
                onClick={() => setEditing(false)}
                className="press flex-1 rounded-2xl bg-muted py-3 text-sm font-extrabold text-muted-foreground"
              >
                Annulla
              </button>
              <button
                type="button"
                disabled={busy}
                onClick={() => void save()}
                className="press flex-[1.4] rounded-2xl bg-primary py-3 text-sm font-extrabold text-primary-foreground"
              >
                Salva
              </button>
            </div>
          </div>
        ) : (
          <div className="flex items-start gap-3">
            <span className="bg-brand grid h-16 w-16 shrink-0 place-items-center rounded-[1.3rem] text-4xl shadow-glow">
              {data.gang.emblem}
            </span>
            <div className="min-w-0 flex-1">
              <h2 className="text-2xl leading-tight">{data.gang.name}</h2>
              <p className="mt-1 whitespace-pre-line break-words text-sm text-muted-foreground">
                {data.gang.description || "Nessuna descrizione."}
              </p>
            </div>
            {data.leader && (
              <button
                type="button"
                onClick={() => setEditing(true)}
                aria-label="Modifica la gang"
                className="press grid h-9 w-9 shrink-0 place-items-center rounded-xl bg-muted"
              >
                <Pencil className="h-4 w-4" />
              </button>
            )}
          </div>
        )}
        <div className="mt-4 grid grid-cols-3 gap-2 text-center">
          {[
            ["Membri", `${data.members.length}/20`],
            ["Punti", me ? me.total.toLocaleString("it-IT") : "…"],
            ["Posizione", position ? `${position}°` : "…"],
          ].map(([label, value]) => (
            <div key={label} className="rounded-2xl bg-muted p-3">
              <p className="font-display text-xl">{value}</p>
              <p className="text-[10px] font-bold uppercase tracking-wide text-muted-foreground">
                {label}
              </p>
            </div>
          ))}
        </div>
      </section>

      {boostActive(boostUntil) && (
        <div className="flex items-center gap-2 rounded-2xl bg-lime px-4 py-3 text-sm font-extrabold text-lime-foreground shadow-pebble">
          <Zap className="h-5 w-5" fill="currentColor" />
          Punti ×{weekly.data?.boost_multiplier ?? 2} per tutta la gang fino alle{" "}
          {new Date(boostUntil!).toLocaleString("it-IT", {
            weekday: "short",
            hour: "2-digit",
            minute: "2-digit",
          })}
        </div>
      )}

      {weekly.data && (
        <section className="pebble-card rounded-[1.6rem] p-4">
          <p className="flex items-center justify-between gap-2 text-xs font-extrabold uppercase tracking-wider text-muted-foreground">
            <span className="flex items-center gap-1.5">
              <Target className="h-4 w-4 text-primary" /> Missione n. {weekly.data.seq + 1} della
              settimana
            </span>
            {weekly.data.seq > 0 && (
              <span className="rounded-full bg-moss/15 px-2 py-0.5 normal-case tracking-normal text-[oklch(0.45_0.12_162)]">
                ✅ {weekly.data.seq} completat{weekly.data.seq === 1 ? "a" : "e"}
              </span>
            )}
          </p>
          <p className="mt-1 font-display text-xl leading-tight">{weekly.data.title}</p>
          <div className="mt-3 h-3 overflow-hidden rounded-full bg-muted">
            <div
              className="bg-brand h-full rounded-full transition-all"
              style={{
                width: `${Math.min(100, (weekly.data.progress / Math.max(1, weekly.data.target)) * 100)}%`,
              }}
            />
          </div>
          <p className="mt-1.5 flex justify-between text-xs font-bold text-muted-foreground">
            <span>
              {Math.min(weekly.data.progress, weekly.data.target).toLocaleString("it-IT")}/
              {weekly.data.target.toLocaleString("it-IT")}
            </span>
            <span>
              Fino a domenica{" "}
              {new Date(weekly.data.week_end).toLocaleDateString("it-IT", {
                day: "numeric",
                month: "short",
              })}
            </span>
          </p>
          <p className="mt-2 rounded-xl bg-sun/25 px-3 py-2 text-xs font-extrabold">
            🎁 Premio: {weekly.data.reward_label}
          </p>
          <p className="mt-1.5 text-[11px] text-muted-foreground">
            Appena la completate ne parte un'altra, un po' più impegnativa e con un altro premio.
          </p>
        </section>
      )}

      <section>
        <h2 className="px-1 text-xl">Membri</h2>
        <div className="mt-2 space-y-2">
          {data.members.map((m) => {
            const plate = m.profile.plate_id ? byId.get(m.profile.plate_id) : null;
            const isMe = m.profile.id === userId;
            return (
              <div
                key={m.profile.id}
                className="pebble-card flex items-center gap-3 rounded-[1.3rem] p-3"
              >
                <Avatar
                  name={m.profile.nickname}
                  src={m.profile.avatar_url}
                  className="h-11 w-11 text-lg"
                />
                <div className="min-w-0 flex-1">
                  <p className="flex items-center gap-1 truncate font-extrabold">
                    @{m.profile.nickname}
                    {m.role === "leader" && (
                      <Crown className="h-4 w-4 shrink-0 text-sun" fill="currentColor" />
                    )}
                  </p>
                  {plate && <Plate label={plate.label} style={plate.style} />}
                </div>
                {data.leader && !isMe && (
                  <div className="flex shrink-0 gap-1">
                    <button
                      type="button"
                      disabled={busy}
                      onClick={() =>
                        window.confirm(`Passare il ruolo di capo a @${m.profile.nickname}?`) &&
                        void act(() => promoteMember(m.profile.id), "Nuovo capo della gang")
                      }
                      aria-label="Rendi capo"
                      className="press grid h-9 w-9 place-items-center rounded-xl bg-muted"
                    >
                      <Crown className="h-4 w-4" />
                    </button>
                    <button
                      type="button"
                      disabled={busy}
                      onClick={() =>
                        window.confirm(`Allontanare @${m.profile.nickname} dalla gang?`) &&
                        void act(() => kickMember(m.profile.id), "Membro allontanato")
                      }
                      aria-label="Allontana"
                      className="press grid h-9 w-9 place-items-center rounded-xl border border-border text-destructive"
                    >
                      <UserMinus className="h-4 w-4" />
                    </button>
                  </div>
                )}
              </div>
            );
          })}
        </div>
        <p className="mt-2 px-1 text-xs text-muted-foreground">
          Per far entrare un amico: digli di aprire Gang e cercare “{data.gang.name}”.
        </p>
      </section>

      <button
        type="button"
        disabled={busy}
        onClick={() =>
          window.confirm(
            data.members.length === 1
              ? "Sei l'ultimo membro: uscendo la gang si scioglie. Continuare?"
              : "Vuoi lasciare la gang?",
          ) && void act(leaveGang, "Hai lasciato la gang")
        }
        className="press flex w-full items-center justify-center gap-2 rounded-2xl bg-muted py-3.5 text-sm font-extrabold text-muted-foreground"
      >
        <LogOut className="h-4 w-4" /> Lascia la gang
      </button>
    </>
  );
}

function GangChat({ userId, data }: { userId: string; data: MyGang }) {
  const { consented, refresh, signOut } = useSession();
  const [messages, setMessages] = useState<GangMessage[]>([]);
  const [allowed, setAllowed] = useState<boolean | null>(null);
  const [text, setText] = useState("");
  const [sending, setSending] = useState(false);
  const endRef = useRef<HTMLDivElement>(null);
  const names = new Map(data.members.map((m) => [m.profile.id, m.profile]));

  useEffect(() => {
    void gangChatAllowed().then(setAllowed);
  }, [consented]);

  useEffect(() => {
    let alive = true;
    const reload = () =>
      fetchGangMessages(data.gang.id)
        .then((list) => alive && setMessages(list))
        .catch(() => undefined);
    void reload();
    const channel = supabase
      .channel(`gang-chat-${data.gang.id}-${Date.now()}`)
      .on(
        "postgres_changes",
        {
          event: "*",
          schema: "public",
          table: "gang_messages",
          filter: `gang_id=eq.${data.gang.id}`,
        },
        () => void reload(),
      )
      .subscribe();
    return () => {
      alive = false;
      void supabase.removeChannel(channel);
    };
  }, [data.gang.id]);

  useEffect(() => {
    endRef.current?.scrollIntoView({ behavior: "smooth" });
  }, [messages.length]);

  async function send() {
    const body = text.trim();
    if (!body) return;
    setSending(true);
    try {
      await sendGangMessage(data.gang.id, body);
      setText("");
      setMessages(await fetchGangMessages(data.gang.id));
    } catch (err) {
      toast.error(err instanceof Error ? err.message : "Messaggio non inviato");
    } finally {
      setSending(false);
    }
  }

  if (!consented) {
    return <ConsentGate reason="chat" hasProfile onDone={refresh} onSignOut={signOut} />;
  }

  return (
    <div className="space-y-1.5 pb-36">
      {messages.length === 0 && (
        <p className="py-10 text-center text-sm font-semibold text-muted-foreground">
          Nessun messaggio. Scrivi il primo alla tua gang!
        </p>
      )}
      {messages.map((m) => {
        const mine = m.sender_id === userId;
        const who = names.get(m.sender_id);
        return (
          <div key={m.id} className={`flex ${mine ? "justify-end" : "justify-start"}`}>
            <div
              className={`max-w-[80%] rounded-[1.3rem] px-3.5 py-2.5 text-[15px] ${
                mine
                  ? "bg-brand rounded-br-md text-white shadow-pebble"
                  : "rounded-bl-md bg-card text-foreground shadow-pebble ring-1 ring-border"
              }`}
            >
              {!mine && (
                <p className="mb-0.5 text-[11px] font-extrabold text-primary">
                  @{who?.nickname ?? "ex membro"}
                </p>
              )}
              <p className="whitespace-pre-wrap break-words">{m.body}</p>
              <div className="mt-1 flex items-center justify-between gap-3 text-[10px] font-semibold opacity-70">
                <span>
                  {new Date(m.created_at).toLocaleString("it-IT", {
                    day: "numeric",
                    month: "short",
                    hour: "2-digit",
                    minute: "2-digit",
                  })}
                </span>
                {mine && (
                  <button
                    type="button"
                    onClick={() =>
                      void deleteGangMessage(m.id).then(() =>
                        setMessages((prev) => prev.filter((x) => x.id !== m.id)),
                      )
                    }
                    aria-label="Elimina messaggio"
                    className="press inline-flex items-center gap-0.5 font-bold"
                  >
                    <Trash2 className="h-3 w-3" /> Elimina
                  </button>
                )}
              </div>
            </div>
          </div>
        );
      })}
      <div ref={endRef} />
      {allowed === false ? (
        <p className="fixed inset-x-0 bottom-[calc(6.75rem+env(safe-area-inset-bottom))] z-[850] mx-auto max-w-md rounded-2xl bg-muted px-4 py-3 text-center text-sm font-semibold text-muted-foreground shadow-pebble">
          Per scrivere nella chat della gang conferma la tua email: apri il link che ti abbiamo
          mandato o accedi con “Accedi senza password”.
        </p>
      ) : (
        <form
          onSubmit={(e) => {
            e.preventDefault();
            void send();
          }}
          className="fixed inset-x-0 bottom-[calc(6.75rem+env(safe-area-inset-bottom))] z-[850] mx-auto flex max-w-md gap-2 px-3"
        >
          <input
            value={text}
            onChange={(e) => setText(e.target.value)}
            maxLength={1000}
            placeholder={`Scrivi a ${data.gang.name}…`}
            aria-label="Messaggio alla gang"
            className="glass flex-1 rounded-full px-5 py-3.5 text-base outline-none focus:ring-4 focus:ring-ring/20"
          />
          <button
            disabled={sending || !text.trim()}
            aria-label="Invia"
            className="press bg-brand grid h-[3.25rem] w-[3.25rem] shrink-0 place-items-center rounded-full text-white shadow-glow disabled:opacity-50"
          >
            {sending ? (
              <Loader2 className="h-5 w-5 animate-spin" />
            ) : (
              <SendHorizontal className="h-5 w-5" />
            )}
          </button>
        </form>
      )}
    </div>
  );
}

const METRIC_LABEL = { finds: "sassi trovati", points: "punti" } as const;

function GangChallenges({ data }: { data: MyGang }) {
  const queryClient = useQueryClient();
  const challenges = useQuery({
    queryKey: ["gang-challenges", data.gang.id],
    queryFn: fetchGangChallenges,
  });
  const ranking = useQuery({ queryKey: ["gang-ranking"], queryFn: fetchGangRanking });
  const [target, setTarget] = useState("");
  const [metric, setMetric] = useState<"finds" | "points">("finds");
  const [days, setDays] = useState<3 | 7>(3);
  const [busy, setBusy] = useState(false);

  async function act(task: () => Promise<unknown>, ok: string) {
    setBusy(true);
    try {
      await task();
      toast.success(ok);
      await queryClient.invalidateQueries({ queryKey: ["gang-challenges"] });
    } catch (err) {
      toast.error(err instanceof Error ? err.message : "Non riuscito");
    } finally {
      setBusy(false);
    }
  }

  const others = (ranking.data ?? [])
    .filter((g) => g.id !== data.gang.id)
    .sort((a, b) => a.name.localeCompare(b.name));
  const list = challenges.data ?? [];

  return (
    <div className="space-y-4">
      <p className="px-1 text-sm text-muted-foreground">
        Sfida un'altra gang: vince chi trova più sassi (o fa più punti) nel periodo scelto. Il
        premio si scopre quando lanci la sfida: una targhetta di gang, punti ×3 per 24 ore a tutta
        la gang oppure fino a 3000 punti di gang.
      </p>

      {data.leader ? (
        <div className="pebble-card space-y-2 p-4">
          <p className="font-bold">Lancia una sfida</p>
          <select value={target} onChange={(e) => setTarget(e.target.value)} className={field}>
            <option value="">Scegli la gang da sfidare…</option>
            {others.map((g) => (
              <option key={g.id} value={g.id}>
                {g.emblem} {g.name} ({g.members} membri)
              </option>
            ))}
          </select>
          <div className="grid grid-cols-2 gap-2">
            <select
              value={metric}
              onChange={(e) => setMetric(e.target.value as "finds" | "points")}
              className={field}
            >
              <option value="finds">Più sassi trovati</option>
              <option value="points">Più punti</option>
            </select>
            <select
              value={days}
              onChange={(e) => setDays(Number(e.target.value) as 3 | 7)}
              className={field}
            >
              <option value={3}>3 giorni</option>
              <option value={7}>7 giorni</option>
            </select>
          </div>
          <button
            type="button"
            disabled={busy || !target}
            onClick={() =>
              void act(
                () => challengeGang(target, metric, days),
                "Sfida inviata: aspetta che il loro capo accetti",
              )
            }
            className="press bg-brand flex w-full items-center justify-center gap-2 rounded-2xl py-3 text-sm font-extrabold text-white shadow-glow disabled:opacity-50"
          >
            <Swords className="h-4 w-4" /> Invia la sfida
          </button>
        </div>
      ) : (
        <p className="pebble-card p-4 text-sm text-muted-foreground">
          Le sfide le lancia e le accetta il capo della gang.
        </p>
      )}

      {challenges.isLoading && (
        <p className="flex items-center gap-2 text-sm text-muted-foreground">
          <Loader2 className="h-4 w-4 animate-spin" /> Carico le sfide…
        </p>
      )}
      {!challenges.isLoading && list.length === 0 && (
        <p className="pebble-card p-4 text-sm text-muted-foreground">Nessuna sfida, per ora.</p>
      )}
      {list.map((c) => (
        <ChallengeCard key={c.id} c={c} leader={data.leader} busy={busy} act={act} />
      ))}
    </div>
  );
}

function ChallengeCard({
  c,
  leader,
  busy,
  act,
}: {
  c: GangChallenge;
  leader: boolean;
  busy: boolean;
  act: (task: () => Promise<unknown>, ok: string) => Promise<void>;
}) {
  const what = `${c.days} giorni · vince chi ha più ${METRIC_LABEL[c.metric]}`;
  const ends = c.ends_at ? new Date(c.ends_at) : null;
  return (
    <div className="pebble-card space-y-2 p-4">
      <div className="flex items-center gap-2">
        <span className="text-2xl">{c.other_emblem}</span>
        <div className="min-w-0 flex-1">
          <p className="truncate font-extrabold">
            {c.mine_is_challenger ? "Contro" : "Sfidati da"} {c.other_name}
          </p>
          <p className="text-xs text-muted-foreground">{what}</p>
          <p className="mt-0.5 text-[11px] font-extrabold text-primary">🎁 {c.reward_label}</p>
        </div>
        <StatusChip c={c} />
      </div>
      {(c.status === "active" || c.status === "finished") && (
        <div className="grid grid-cols-2 gap-2 text-center">
          <div className="rounded-2xl bg-secondary p-2">
            <p className="font-display text-2xl">{c.my_score ?? 0}</p>
            <p className="text-[10px] font-bold uppercase text-muted-foreground">Noi</p>
          </div>
          <div className="rounded-2xl bg-muted p-2">
            <p className="font-display text-2xl">{c.other_score ?? 0}</p>
            <p className="text-[10px] font-bold uppercase text-muted-foreground">Loro</p>
          </div>
        </div>
      )}
      {c.status === "active" && ends && (
        <p className="text-xs font-semibold text-muted-foreground">
          Finisce{" "}
          {ends.toLocaleString("it-IT", { weekday: "long", hour: "2-digit", minute: "2-digit" })}
        </p>
      )}
      {c.status === "pending" && leader && !c.mine_is_challenger && (
        <div className="flex gap-2">
          <button
            type="button"
            disabled={busy}
            onClick={() => void act(() => respondChallenge(c.id, false), "Sfida rifiutata")}
            className="press flex-1 rounded-xl bg-muted py-2.5 text-sm font-extrabold"
          >
            Rifiuta
          </button>
          <button
            type="button"
            disabled={busy}
            onClick={() =>
              void act(() => respondChallenge(c.id, true), "Sfida accettata: si parte!")
            }
            className="press flex-1 rounded-xl bg-primary py-2.5 text-sm font-extrabold text-primary-foreground"
          >
            Accetta
          </button>
        </div>
      )}
      {c.status === "pending" && leader && c.mine_is_challenger && (
        <button
          type="button"
          disabled={busy}
          onClick={() => void act(() => cancelChallenge(c.id), "Sfida annullata")}
          className="press w-full rounded-xl bg-muted py-2.5 text-sm font-extrabold"
        >
          Annulla la sfida
        </button>
      )}
    </div>
  );
}

function StatusChip({ c }: { c: GangChallenge }) {
  const [label, tone] =
    c.status === "pending"
      ? ["In attesa", "bg-sun/30"]
      : c.status === "active"
        ? ["In corso", "bg-lime text-lime-foreground"]
        : c.status === "finished"
          ? c.won === true
            ? ["Vinta 🏆", "bg-moss/20"]
            : c.won === false
              ? ["Persa", "bg-muted text-muted-foreground"]
              : ["Pareggio", "bg-muted"]
          : c.status === "declined"
            ? ["Rifiutata", "bg-muted text-muted-foreground"]
            : ["Annullata", "bg-muted text-muted-foreground"];
  return (
    <span className={`shrink-0 rounded-full px-2.5 py-1 text-[11px] font-extrabold ${tone}`}>
      {label}
    </span>
  );
}

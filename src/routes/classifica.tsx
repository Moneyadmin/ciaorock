import { createFileRoute } from "@tanstack/react-router";
import { useQuery } from "@tanstack/react-query";
import { useState } from "react";
import { Crown, Loader2, Trophy } from "lucide-react";
import { AppShell } from "@/components/AppShell";
import { Avatar } from "@/components/Avatar";
import { Plate } from "@/components/Plate";
import { fetchLeaderboard, type LeaderRow } from "@/lib/api";
import { useSession } from "@/lib/useSession";
import { boostActive, fetchGangRanking, fetchMyGang } from "@/lib/gang";

export const Route = createFileRoute("/classifica")({
  head: () => ({
    meta: [
      { title: "Classifica cercatori — RockDex" },
      {
        name: "description",
        content:
          "La classifica RockDex dei migliori cercatori: punti, sassi trovati, sassi creati e serie di giorni consecutivi.",
      },
      { property: "og:title", content: "Classifica cercatori — RockDex" },
      { property: "og:type", content: "website" },
      { name: "twitter:card", content: "summary" },
      {
        property: "og:description",
        content: "Scopri chi guida la caccia ai sassi dipinti.",
      },
    ],
  }),
  component: LeaderboardPage,
});

type SortKey = "points" | "found" | "created" | "streak_best";

const SORTS: Array<{ key: SortKey; label: string }> = [
  { key: "points", label: "Punti" },
  { key: "found", label: "Trovati" },
  { key: "created", label: "Creati" },
  { key: "streak_best", label: "Serie" },
];

function LeaderboardPage() {
  const { userId } = useSession();
  const [sort, setSort] = useState<SortKey>("points");
  const [view, setView] = useState<"players" | "gang">("players");

  const query = useQuery({ queryKey: ["leaderboard"], queryFn: fetchLeaderboard });
  const rows = [...(query.data ?? [])].sort((a, b) => value(b, sort) - value(a, sort));

  const podium = rows.length >= 3 ? rows.slice(0, 3) : [];
  const rest = podium.length ? rows.slice(3) : rows;

  return (
    <AppShell title="Classifica" subtitle="Sassi trovati · sassi creati · bonus del giorno e co-op">
      <div className="mb-3 flex gap-1 rounded-2xl bg-secondary p-1" role="tablist">
        {(
          [
            ["players", "Giocatori"],
            ["gang", "Gang"],
          ] as const
        ).map(([key, label]) => (
          <button
            key={key}
            role="tab"
            aria-selected={view === key}
            onClick={() => setView(key)}
            className={`press flex-1 rounded-xl py-2.5 text-sm font-extrabold ${
              view === key ? "bg-card shadow-pebble" : "text-secondary-foreground"
            }`}
          >
            {label}
          </button>
        ))}
      </div>
      {view === "gang" ? (
        <GangBoard userId={userId} />
      ) : (
        <>
          <div className="flex gap-1 rounded-2xl bg-muted p-1" role="tablist">
            {SORTS.map((option) => (
              <button
                key={option.key}
                role="tab"
                aria-selected={sort === option.key}
                onClick={() => setSort(option.key)}
                className={`press flex-1 rounded-xl py-2.5 text-xs font-extrabold ${
                  sort === option.key
                    ? "bg-ink text-ink-foreground shadow-pebble"
                    : "text-muted-foreground"
                }`}
              >
                {option.label}
              </button>
            ))}
          </div>

          {query.isLoading && (
            <p className="pebble-card mt-4 flex items-center gap-2 p-5 text-sm font-semibold text-muted-foreground">
              <Loader2 className="h-4 w-4 animate-spin" /> Carico la classifica…
            </p>
          )}
          {!query.isLoading && rows.length === 0 && (
            <div className="pebble-card mt-4 p-6 text-center">
              <span className="bg-brand mx-auto grid h-14 w-14 place-items-center rounded-2xl text-white shadow-glow">
                <Trophy className="h-7 w-7" />
              </span>
              <p className="mt-3 text-sm text-muted-foreground">
                Nessun cercatore in classifica. Sii il primo a nascondere un sasso!
              </p>
            </div>
          )}

          {podium.length > 0 && (
            <div className="bg-brand relative mt-4 overflow-hidden rounded-[1.75rem] px-3 pb-0 pt-5 text-white shadow-glow">
              <div className="pointer-events-none absolute -right-10 -top-10 h-40 w-40 rounded-full bg-white/10" />
              <div className="pointer-events-none absolute -bottom-16 -left-8 h-40 w-40 rounded-full bg-white/10" />
              <div className="relative grid grid-cols-3 items-end gap-2">
                {[1, 0, 2].map((i) => {
                  const row = podium[i]!;
                  const first = i === 0;
                  return (
                    <div key={row.id} className="flex flex-col items-center text-center">
                      {first && <Crown className="mb-1 h-6 w-6 text-sun" fill="currentColor" />}
                      <Avatar
                        name={row.nickname}
                        src={row.avatar_url}
                        className={`border-[3px] shadow-lift ${
                          first
                            ? "h-[4.5rem] w-[4.5rem] border-sun text-3xl"
                            : "h-14 w-14 border-white/80 text-2xl"
                        }`}
                      />
                      <p className="mt-1.5 w-full truncate text-xs font-extrabold">
                        @{row.nickname}
                        {row.id === userId && " (tu)"}
                      </p>
                      {row.plate_label && (
                        <div className="mt-0.5 flex max-w-full justify-center">
                          <Plate label={row.plate_label} style={row.plate_style} />
                        </div>
                      )}
                      <p className="font-display text-lg leading-tight">
                        {value(row, sort).toLocaleString("it-IT")}
                      </p>
                      <div
                        className={`mt-2 grid w-full place-items-center rounded-t-2xl bg-white/20 font-display text-2xl backdrop-blur ${
                          first ? "h-20" : i === 1 ? "h-14" : "h-10"
                        }`}
                      >
                        {i + 1}
                      </div>
                    </div>
                  );
                })}
              </div>
            </div>
          )}

          <div className="mt-4 space-y-2">
            {rest.map((row) => {
              const index = rows.indexOf(row);
              const me = row.id === userId;
              return (
                <article
                  key={row.id}
                  className={`flex items-center gap-3 rounded-[1.3rem] p-2.5 pr-4 ${
                    me ? "bg-ink text-ink-foreground shadow-lift" : "pebble-card"
                  }`}
                >
                  <span
                    className={`w-7 shrink-0 text-center font-display text-lg ${me ? "text-lime" : "text-muted-foreground"}`}
                  >
                    {medal(index)}
                  </span>
                  <Avatar
                    name={row.nickname}
                    src={row.avatar_url}
                    className="h-10 w-10 text-base"
                  />
                  <div className="min-w-0 flex-1">
                    <p className="truncate font-extrabold">
                      @{row.nickname}
                      {me && (
                        <span className="ml-2 rounded-full bg-lime px-2 py-0.5 text-[10px] font-extrabold text-ink">
                          TU
                        </span>
                      )}
                    </p>
                    {row.plate_label && (
                      <div className="my-0.5">
                        <Plate label={row.plate_label} style={row.plate_style} />
                      </div>
                    )}
                    <p className={`text-xs ${me ? "text-white/60" : "text-muted-foreground"}`}>
                      {row.found} trovati · {row.created} creati · serie {row.streak_best}
                    </p>
                  </div>
                  <span className="shrink-0 font-display text-xl">
                    {value(row, sort).toLocaleString("it-IT")}
                  </span>
                </article>
              );
            })}
          </div>
        </>
      )}
    </AppShell>
  );
}

function value(row: LeaderRow, key: SortKey) {
  return key === "points"
    ? row.points
    : key === "found"
      ? row.found
      : key === "created"
        ? row.created
        : row.streak_best;
}

function medal(index: number) {
  return String(index + 1);
}

function GangBoard({ userId }: { userId: string | null }) {
  const [metric, setMetric] = useState<"total" | "average">("total");
  const ranking = useQuery({ queryKey: ["gang-ranking"], queryFn: fetchGangRanking });
  const mine = useQuery({
    queryKey: ["my-gang", userId],
    queryFn: () => fetchMyGang(userId!),
    enabled: Boolean(userId),
  });
  const rows = [...(ranking.data ?? [])]
    .filter((g) => g.members > 0)
    .sort((a, b) => b[metric] - a[metric]);
  return (
    <>
      <div className="flex gap-1 rounded-2xl bg-muted p-1" role="tablist">
        {(
          [
            ["total", "Punti totali"],
            ["average", "Media per membro"],
          ] as const
        ).map(([key, label]) => (
          <button
            key={key}
            role="tab"
            aria-selected={metric === key}
            onClick={() => setMetric(key)}
            className={`press flex-1 rounded-xl py-2.5 text-xs font-extrabold ${
              metric === key ? "bg-ink text-ink-foreground shadow-pebble" : "text-muted-foreground"
            }`}
          >
            {label}
          </button>
        ))}
      </div>
      <p className="mt-2 px-1 text-xs text-muted-foreground">
        Contano i punti fatti dai membri da quando sono nella gang. La media premia anche le gang
        piccole.
      </p>
      {ranking.isLoading && (
        <p className="pebble-card mt-4 flex items-center gap-2 p-5 text-sm font-semibold text-muted-foreground">
          <Loader2 className="h-4 w-4 animate-spin" /> Carico la classifica delle gang…
        </p>
      )}
      {!ranking.isLoading && rows.length === 0 && (
        <p className="pebble-card mt-4 p-5 text-sm text-muted-foreground">
          Nessuna gang ancora. Creane una dalla pagina Gang!
        </p>
      )}
      <div className="mt-4 space-y-2">
        {rows.map((g, index) => {
          const me = g.id === mine.data?.gang.id;
          return (
            <article
              key={g.id}
              className={`flex items-center gap-3 rounded-[1.3rem] p-3 ${
                me ? "bg-brand text-white shadow-glow" : "pebble-card"
              }`}
            >
              <span className="w-7 text-center font-display text-lg">{index + 1}</span>
              <span className="grid h-11 w-11 shrink-0 place-items-center rounded-2xl bg-white/20 text-2xl">
                {g.emblem}
              </span>
              <span className="min-w-0 flex-1">
                <span className="block truncate font-extrabold">
                  {g.name}
                  {me && " (la tua)"}
                </span>
                <span className={`text-xs ${me ? "text-white/80" : "text-muted-foreground"}`}>
                  {g.members} membr{g.members === 1 ? "o" : "i"}
                  {boostActive(g.boost_until) ? " · ⚡ ×2 attivo" : ""}
                </span>
              </span>
              <span className="shrink-0 font-display text-lg">
                {g[metric].toLocaleString("it-IT")}
              </span>
            </article>
          );
        })}
      </div>
    </>
  );
}

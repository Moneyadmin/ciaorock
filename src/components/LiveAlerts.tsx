import { showNotification } from "@/lib/notify";
import { useEffect } from "react";
import { toast } from "sonner";
import { supabase } from "@/integrations/supabase/client";
import { fetchLatestAnnouncement, fetchProfileById } from "@/lib/api";
import { useSession } from "@/lib/useSession";

const SEEN_KEY = "rockdex.announcement.seen";

function notify(title: string, body: string) {
  void showNotification(title, body);
}

/** Ascolta in tempo reale avvisi dello staff, nuovi messaggi privati e (admin) segnalazioni. */
export function LiveAlerts() {
  const { userId, admin } = useSession();

  // Solo admin: sassi segnalati 3 volte come smarriti (in tempo reale e, all'apertura, quelli
  // non ancora gestiti).
  useEffect(() => {
    if (!userId || !admin) return;
    const alert = async (rockId: string | null) => {
      const { data } = rockId
        ? await supabase.from("rocks").select("name").eq("id", rockId).maybeSingle()
        : { data: null };
      const title = `🔎 Sasso segnalato come smarrito`;
      const body = `“${data?.name ?? "Un sasso"}” è stato segnalato 3 volte. Decidi dal pannello admin, scheda Smarriti.`;
      toast(title, {
        id: `missing-${rockId}`,
        description: body,
        duration: 15000,
        action: { label: "Apri", onClick: () => (window.location.href = "/admin") },
      });
      notify(title, body);
    };
    void supabase
      .from("admin_notifications")
      .select("rock_id")
      .is("read_at", null)
      .eq("kind", "rock_missing")
      .then(({ data }) => {
        for (const n of data ?? []) void alert(n.rock_id);
      });
    const channel = supabase
      .channel(`admin-${userId}`)
      .on(
        "postgres_changes",
        { event: "INSERT", schema: "public", table: "admin_notifications" },
        (p) => void alert((p.new as { rock_id: string | null }).rock_id),
      )
      .subscribe();
    return () => {
      void supabase.removeChannel(channel);
    };
  }, [userId, admin]);

  useEffect(() => {
    if (!userId) return;
    let cancelled = false;

    const show = (a: { id: string; title: string; body: string }) => {
      if (localStorage.getItem(SEEN_KEY) === a.id) return;
      localStorage.setItem(SEEN_KEY, a.id);
      toast(`📣 ${a.title}`, { description: a.body, duration: 10000 });
      notify(`📣 ${a.title}`, a.body);
    };

    void fetchLatestAnnouncement()
      .then((a) => {
        if (!cancelled && a) show(a);
      })
      .catch(() => {});

    const channel = supabase
      .channel(`alerts-${userId}`)
      .on("postgres_changes", { event: "INSERT", schema: "public", table: "announcements" }, (p) =>
        show(p.new as { id: string; title: string; body: string }),
      )
      .on(
        "postgres_changes",
        {
          event: "INSERT",
          schema: "public",
          table: "messages",
          filter: `recipient_id=eq.${userId}`,
        },
        async (p) => {
          const msg = p.new as { sender_id: string; body: string };
          if (window.location.pathname === `/chat/${msg.sender_id}`) return;
          const sender = await fetchProfileById(msg.sender_id).catch(() => null);
          const title = `💬 ${sender ? "@" + sender.nickname : "Nuovo messaggio"}`;
          toast(title, { description: msg.body });
          notify(title, msg.body);
        },
      )
      .on(
        "postgres_changes",
        {
          event: "INSERT",
          schema: "public",
          table: "coop_missions",
          filter: `partner_id=eq.${userId}`,
        },
        async (p) => {
          const m = p.new as { creator_id: string };
          const sender = await fetchProfileById(m.creator_id).catch(() => null);
          const title = `⚔️ ${sender ? "@" + sender.nickname : "Un amico"} ti sfida a una Missione Co-op!`;
          const body = "Apri la mappa per accettare: 30 minuti, punti ×2.";
          toast(title, { description: body, duration: 10000 });
          notify(title, body);
        },
      )
      .subscribe();

    return () => {
      cancelled = true;
      void supabase.removeChannel(channel);
    };
  }, [userId]);

  // Messaggi nella chat della mia gang (se non la sto già guardando).
  useEffect(() => {
    if (!userId) return;
    let channel: ReturnType<typeof supabase.channel> | null = null;
    let alive = true;
    void supabase
      .from("gang_members")
      .select("gang_id")
      .eq("user_id", userId)
      .maybeSingle()
      .then(({ data }) => {
        if (!alive || !data) return;
        channel = supabase
          .channel(`gang-alerts-${userId}`)
          .on(
            "postgres_changes",
            {
              event: "INSERT",
              schema: "public",
              table: "gang_messages",
              filter: `gang_id=eq.${data.gang_id}`,
            },
            async (p) => {
              const msg = p.new as { sender_id: string; body: string };
              if (msg.sender_id === userId || window.location.pathname === "/gang") return;
              const sender = await fetchProfileById(msg.sender_id).catch(() => null);
              const title = `🏴 ${sender ? "@" + sender.nickname : "La tua gang"} nella chat della gang`;
              toast(title, { description: msg.body });
              notify(title, msg.body);
            },
          )
          .subscribe();
      });
    return () => {
      alive = false;
      if (channel) void supabase.removeChannel(channel);
    };
  }, [userId]);

  return null;
}

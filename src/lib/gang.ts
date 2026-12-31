import { supabase } from "@/integrations/supabase/client";
import { profilesByIds, type ProfileRow } from "@/lib/api";

/** Gang: dati letti dal browser (le regole le applica il database, vedi migrazione gang). */

export type Gang = {
  id: string;
  name: string;
  description: string;
  emblem: string;
  boost_until: string | null;
};
export type GangMember = { profile: ProfileRow; role: "leader" | "member"; joined_at: string };
export type MyGang = { gang: Gang; members: GangMember[]; leader: boolean };
export type GangRank = {
  id: string;
  name: string;
  emblem: string;
  members: number;
  total: number;
  average: number;
  boost_until: string | null;
};
export type GangWeekly = {
  kind: string;
  title: string;
  target: number;
  progress: number;
  week_start: string;
  week_end: string;
  /** missioni già completate questa settimana (questa è la numero seq + 1) */
  seq: number;
  reward_kind: string;
  reward_value: string | null;
  reward_label: string;
  boost_until: string | null;
  boost_multiplier: number;
};
export type GangChallenge = {
  id: string;
  status: "pending" | "active" | "declined" | "cancelled" | "finished";
  metric: "finds" | "points";
  days: number;
  created_at: string;
  starts_at: string | null;
  ends_at: string | null;
  mine_is_challenger: boolean;
  other_gang: string;
  other_name: string;
  other_emblem: string;
  my_score: number | null;
  other_score: number | null;
  won: boolean | null;
  reward_label: string;
};
export type GangMessage = { id: string; sender_id: string; body: string; created_at: string };

const GANG_COLS = "id,name,description,emblem,boost_until";

function dbError(error: { message: string }) {
  return new Error(error.message.replace(/^.*?ERROR:\s*/, ""));
}

export function boostActive(until: string | null | undefined) {
  return Boolean(until && new Date(until).getTime() > Date.now());
}

/** La mia gang con i membri, oppure null (anche se il database non ha ancora le gang). */
export async function fetchMyGang(userId: string): Promise<MyGang | null> {
  const { data: me, error } = await supabase
    .from("gang_members")
    .select("gang_id")
    .eq("user_id", userId)
    .maybeSingle();
  if (error || !me) return null;
  return fetchGang(me.gang_id, userId);
}

export async function fetchGang(gangId: string, userId?: string): Promise<MyGang | null> {
  const [{ data: gang }, { data: rows }] = await Promise.all([
    supabase.from("gangs").select(GANG_COLS).eq("id", gangId).maybeSingle(),
    supabase.from("gang_members").select("user_id,role,joined_at").eq("gang_id", gangId),
  ]);
  if (!gang) return null;
  const profiles = await profilesByIds((rows ?? []).map((r) => r.user_id));
  const byId = new Map(profiles.map((p) => [p.id, p]));
  const members = (rows ?? [])
    .filter((r) => byId.has(r.user_id))
    .map((r) => ({
      profile: byId.get(r.user_id)!,
      role: r.role as "leader" | "member",
      joined_at: r.joined_at,
    }))
    .sort((a, b) =>
      a.role === b.role ? a.joined_at.localeCompare(b.joined_at) : a.role === "leader" ? -1 : 1,
    );
  return {
    gang: gang as Gang,
    members,
    leader: members.some((m) => m.profile.id === userId && m.role === "leader"),
  };
}

export async function fetchGangRanking(): Promise<GangRank[]> {
  const { data, error } = await supabase.rpc("gang_leaderboard");
  if (error) return [];
  return data ?? [];
}

export async function joinGang(gangId: string) {
  const { error } = await supabase.rpc("gang_join", { _gang: gangId });
  if (error) throw dbError(error);
}
export async function leaveGang() {
  const { error } = await supabase.rpc("gang_leave");
  if (error) throw dbError(error);
}
export async function kickMember(userId: string) {
  const { error } = await supabase.rpc("gang_kick", { _user: userId });
  if (error) throw dbError(error);
}
export async function promoteMember(userId: string) {
  const { error } = await supabase.rpc("gang_promote", { _user: userId });
  if (error) throw dbError(error);
}

export async function fetchGangWeekly(): Promise<GangWeekly | null> {
  const { data, error } = await supabase.rpc("my_gang_weekly");
  if (error) return null;
  return data?.[0] ?? null;
}

export async function fetchGangChallenges(): Promise<GangChallenge[]> {
  const { data, error } = await supabase.rpc("my_gang_challenges");
  if (error) return [];
  return (data ?? []) as GangChallenge[];
}
export async function challengeGang(target: string, metric: "finds" | "points", days: 3 | 7) {
  const { error } = await supabase.rpc("gang_challenge", {
    _target: target,
    _metric: metric,
    _days: days,
  });
  if (error) throw dbError(error);
}
export async function respondChallenge(id: string, accept: boolean) {
  const { error } = await supabase.rpc("gang_challenge_respond", {
    _challenge: id,
    _accept: accept,
  });
  if (error) throw dbError(error);
}
export async function cancelChallenge(id: string) {
  const { error } = await supabase.rpc("gang_challenge_cancel", { _challenge: id });
  if (error) throw dbError(error);
}

export async function fetchGangMessages(gangId: string): Promise<GangMessage[]> {
  const { data, error } = await supabase
    .from("gang_messages")
    .select("id,sender_id,body,created_at")
    .eq("gang_id", gangId)
    .order("created_at", { ascending: false })
    .limit(100);
  if (error) throw new Error(error.message);
  return (data ?? []).reverse();
}
export async function sendGangMessage(gangId: string, body: string) {
  const { error } = await supabase
    .from("gang_messages")
    .insert({ gang_id: gangId, body: body.trim() });
  if (error) {
    if (error.code === "42501" || /row-level security/i.test(error.message)) {
      throw new Error("Per scrivere nella chat della gang conferma età ed email.");
    }
    throw new Error(error.message);
  }
}
export async function deleteGangMessage(id: string) {
  const { error } = await supabase.from("gang_messages").delete().eq("id", id);
  if (error) throw new Error(error.message);
}
export async function gangChatAllowed(): Promise<boolean> {
  const { data, error } = await supabase.rpc("gang_chat_allowed");
  return error ? false : data === true;
}

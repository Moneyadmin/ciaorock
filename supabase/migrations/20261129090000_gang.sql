-- Gang: gruppi di giocatori con nome, emblema e descrizione, chat interna, sassi di gang,
-- classifica delle gang, missione settimanale e sfide tra gang con premi.
--
-- Regole (tutte nel database):
--  * una gang alla volta per giocatore, al massimo 20 membri;
--  * per creare o entrare in una gang serve aver confermato l'età: ogni gang è di minorenni o di
--    maggiorenni (la chat di gang non mette mai in contatto le due fasce);
--  * sasso di gang: quando viene nascosto, gli altri membri ricevono anche loro i punti della
--    creazione; quando lo trova un giocatore di un'ALTRA gang (o senza gang), tutti i membri
--    (tranne chi l'ha creato, che ha già il bonus creatore) ricevono i punti del ritrovamento;
--  * missione settimanale a rotazione: se la gang la completa, punti ×2 per 24 ore a tutti;
--  * sfide tra gang (sassi trovati o punti in 3 o 7 giorni): chi vince riceve una targhetta
--    esclusiva.

-- ---------------------------------------------------------------------------
-- Tabelle
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.gangs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL,
  description text NOT NULL DEFAULT '',
  emblem text NOT NULL DEFAULT '🏴',
  adult boolean NOT NULL,
  created_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  boost_until timestamptz,
  CONSTRAINT gangs_name_len CHECK (char_length(name) BETWEEN 3 AND 30),
  CONSTRAINT gangs_description_len CHECK (char_length(description) <= 300),
  CONSTRAINT gangs_emblem_len CHECK (char_length(emblem) BETWEEN 1 AND 16)
);
CREATE UNIQUE INDEX IF NOT EXISTS gangs_name_unique ON public.gangs (lower(name));

CREATE TABLE IF NOT EXISTS public.gang_members (
  user_id uuid PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
  gang_id uuid NOT NULL REFERENCES public.gangs(id) ON DELETE CASCADE,
  role text NOT NULL DEFAULT 'member' CHECK (role IN ('leader', 'member')),
  joined_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS gang_members_gang_idx ON public.gang_members (gang_id);

CREATE TABLE IF NOT EXISTS public.gang_messages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  gang_id uuid NOT NULL REFERENCES public.gangs(id) ON DELETE CASCADE,
  sender_id uuid NOT NULL DEFAULT auth.uid() REFERENCES public.profiles(id) ON DELETE CASCADE,
  body text NOT NULL CHECK (char_length(body) BETWEEN 1 AND 1000),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS gang_messages_gang_idx ON public.gang_messages (gang_id, created_at DESC);

CREATE TABLE IF NOT EXISTS public.gang_mission_rewards (
  gang_id uuid NOT NULL REFERENCES public.gangs(id) ON DELETE CASCADE,
  week_start date NOT NULL,
  completed_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (gang_id, week_start)
);

CREATE TABLE IF NOT EXISTS public.gang_challenges (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  challenger_gang uuid NOT NULL REFERENCES public.gangs(id) ON DELETE CASCADE,
  challenged_gang uuid NOT NULL REFERENCES public.gangs(id) ON DELETE CASCADE,
  metric text NOT NULL CHECK (metric IN ('finds', 'points')),
  days integer NOT NULL CHECK (days IN (3, 7)),
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'active', 'declined', 'cancelled', 'finished')),
  created_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  starts_at timestamptz,
  ends_at timestamptz,
  challenger_score integer,
  challenged_score integer,
  winner_gang uuid REFERENCES public.gangs(id) ON DELETE SET NULL,
  CHECK (challenger_gang <> challenged_gang)
);
CREATE INDEX IF NOT EXISTS gang_challenges_a_idx ON public.gang_challenges (challenger_gang, status);
CREATE INDEX IF NOT EXISTS gang_challenges_b_idx ON public.gang_challenges (challenged_gang, status);

ALTER TABLE public.rocks ADD COLUMN IF NOT EXISTS gang_id uuid REFERENCES public.gangs(id) ON DELETE SET NULL;

-- Punti di gang nel registro dei punti
ALTER TABLE public.points_ledger DROP CONSTRAINT IF EXISTS points_ledger_reason_check;
ALTER TABLE public.points_ledger ADD CONSTRAINT points_ledger_reason_check
  CHECK (reason IN ('daily', 'creator', 'coop', 'gang', 'gang_boost'));

-- Premi che non si comprano né si sbloccano: li assegna il gioco (es. vittoria di una sfida)
ALTER TABLE public.shop_items ADD COLUMN IF NOT EXISTS reward_only boolean NOT NULL DEFAULT false;
ALTER TABLE public.shop_items DROP CONSTRAINT IF EXISTS shop_items_how;
ALTER TABLE public.shop_items ADD CONSTRAINT shop_items_how
  CHECK (price IS NOT NULL OR unlock IS NOT NULL OR reward_only);
ALTER TABLE public.purchases DROP CONSTRAINT IF EXISTS purchases_source_check;
ALTER TABLE public.purchases ADD CONSTRAINT purchases_source_check
  CHECK (source IN ('shop', 'unlock', 'reward'));

INSERT INTO public.shop_items (id, kind, label, description, icon, price, style, sort, reward_only)
VALUES ('gang-campioni', 'plate', 'Campioni di gang', 'Per chi ha vinto una sfida tra gang', '🏆',
        NULL, 'violet-shine', 900, true)
ON CONFLICT (id) DO NOTHING;

-- ---------------------------------------------------------------------------
-- Permessi e visibilità
-- ---------------------------------------------------------------------------
-- Le gang e i loro membri si vedono (nomi, emblemi, classifica), ma non la fascia d'età.
GRANT SELECT (id, name, description, emblem, created_by, created_at, boost_until)
  ON public.gangs TO authenticated;
GRANT ALL ON public.gangs TO service_role;
GRANT SELECT ON public.gang_members TO authenticated;
GRANT ALL ON public.gang_members TO service_role;
GRANT SELECT, INSERT, DELETE ON public.gang_messages TO authenticated;
GRANT ALL ON public.gang_messages TO service_role;
GRANT SELECT ON public.gang_mission_rewards TO authenticated;
GRANT ALL ON public.gang_mission_rewards TO service_role;
GRANT SELECT ON public.gang_challenges TO authenticated;
GRANT ALL ON public.gang_challenges TO service_role;

ALTER TABLE public.gangs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.gang_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.gang_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.gang_mission_rewards ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.gang_challenges ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION public.my_gang_id()
RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT gang_id FROM public.gang_members WHERE user_id = auth.uid()
$$;

DROP POLICY IF EXISTS gangs_select ON public.gangs;
CREATE POLICY gangs_select ON public.gangs FOR SELECT TO authenticated USING (true);
DROP POLICY IF EXISTS gang_members_select ON public.gang_members;
CREATE POLICY gang_members_select ON public.gang_members FOR SELECT TO authenticated USING (true);
DROP POLICY IF EXISTS gang_mission_rewards_select ON public.gang_mission_rewards;
CREATE POLICY gang_mission_rewards_select ON public.gang_mission_rewards FOR SELECT TO authenticated
  USING (gang_id = public.my_gang_id());
DROP POLICY IF EXISTS gang_challenges_select ON public.gang_challenges;
CREATE POLICY gang_challenges_select ON public.gang_challenges FOR SELECT TO authenticated
  USING (public.my_gang_id() IN (challenger_gang, challenged_gang));

-- ---------------------------------------------------------------------------
-- Funzioni di supporto
-- ---------------------------------------------------------------------------
-- Fascia d'età confermata del giocatore (true = maggiorenne, null = non ancora confermata).
CREATE OR REPLACE FUNCTION public.age_group_of(_uid uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT adult FROM public.consents WHERE user_id = _uid
$$;

-- Può scrivere nella chat della sua gang?
CREATE OR REPLACE FUNCTION public.gang_chat_allowed()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT public.can_chat(auth.uid())
     AND (SELECT g.adult FROM public.gangs g WHERE g.id = public.my_gang_id())
         IS NOT DISTINCT FROM public.age_group_of(auth.uid())
$$;

-- Punti guadagnati da un giocatore in un intervallo (ritrovamenti, sassi nascosti, bonus).
CREATE OR REPLACE FUNCTION public.member_points_between(_uid uuid, _from timestamptz, _to timestamptz)
RETURNS integer LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT (
      coalesce((SELECT sum(coalesce(points_awarded, 10) * public.day_multiplier(found_at))
                FROM public.finds WHERE user_id = _uid AND found_at >= _from AND found_at < _to), 0)
    + coalesce((SELECT sum(15 * public.day_multiplier(created_at))
                FROM public.rocks WHERE creator_id = _uid AND created_at >= _from AND created_at < _to), 0)
    + coalesce((SELECT sum(amount) FROM public.points_ledger
                WHERE user_id = _uid AND amount > 0 AND created_at >= _from AND created_at < _to), 0)
  )::integer
$$;

CREATE OR REPLACE FUNCTION public.gang_member_count(_gang uuid)
RETURNS integer LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT count(*)::integer FROM public.gang_members WHERE gang_id = _gang
$$;

-- Chat di gang: solo membri, con età ed email confermate e non bannati (vedi can_chat).
-- Le gang sono di una sola fascia d'età, quindi minorenni e maggiorenni non si scrivono mai.
DROP POLICY IF EXISTS gang_messages_select ON public.gang_messages;
CREATE POLICY gang_messages_select ON public.gang_messages FOR SELECT TO authenticated
  USING (gang_id = public.my_gang_id());
DROP POLICY IF EXISTS gang_messages_insert ON public.gang_messages;
CREATE POLICY gang_messages_insert ON public.gang_messages FOR INSERT TO authenticated
  WITH CHECK (
    sender_id = auth.uid()
    AND gang_id = public.my_gang_id()
    AND public.gang_chat_allowed()
  );
DROP POLICY IF EXISTS gang_messages_delete ON public.gang_messages;
CREATE POLICY gang_messages_delete ON public.gang_messages FOR DELETE TO authenticated
  USING (sender_id = auth.uid());

DO $$ BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.gang_messages;
EXCEPTION WHEN duplicate_object OR undefined_object OR object_not_in_prerequisite_state THEN NULL;
END $$;

-- ---------------------------------------------------------------------------
-- Creare, entrare, uscire
-- ---------------------------------------------------------------------------
-- Creazione e modifica passano dal server (controllo AI di nome e descrizione).
CREATE OR REPLACE FUNCTION public.gang_create_for(_uid uuid, _name text, _description text, _emblem text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  grp boolean := public.age_group_of(_uid);
  gid uuid;
BEGIN
  IF grp IS NULL THEN RAISE EXCEPTION 'Per creare una gang conferma prima la tua età.'; END IF;
  IF EXISTS (SELECT 1 FROM public.gang_members WHERE user_id = _uid) THEN
    RAISE EXCEPTION 'Sei già in una gang: esci prima di crearne un''altra.';
  END IF;
  IF coalesce((SELECT banned FROM public.profiles WHERE id = _uid), true) THEN
    RAISE EXCEPTION 'Account non abilitato.';
  END IF;
  IF EXISTS (SELECT 1 FROM public.gangs WHERE lower(name) = lower(trim(_name))) THEN
    RAISE EXCEPTION 'Esiste già una gang con questo nome.';
  END IF;
  INSERT INTO public.gangs (name, description, emblem, adult, created_by)
  VALUES (trim(_name), trim(coalesce(_description, '')), coalesce(nullif(trim(_emblem), ''), '🏴'), grp, _uid)
  RETURNING id INTO gid;
  INSERT INTO public.gang_members (user_id, gang_id, role) VALUES (_uid, gid, 'leader');
  RETURN gid;
END $$;

CREATE OR REPLACE FUNCTION public.gang_update_for(_uid uuid, _name text, _description text, _emblem text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  gid uuid;
BEGIN
  SELECT gang_id INTO gid FROM public.gang_members WHERE user_id = _uid AND role = 'leader';
  IF gid IS NULL THEN RAISE EXCEPTION 'Solo il capo della gang può modificarla.'; END IF;
  IF EXISTS (SELECT 1 FROM public.gangs WHERE lower(name) = lower(trim(_name)) AND id <> gid) THEN
    RAISE EXCEPTION 'Esiste già una gang con questo nome.';
  END IF;
  UPDATE public.gangs
     SET name = trim(_name), description = trim(coalesce(_description, '')),
         emblem = coalesce(nullif(trim(_emblem), ''), emblem)
   WHERE id = gid;
END $$;

CREATE OR REPLACE FUNCTION public.gang_join(_gang uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  g public.gangs%ROWTYPE;
  grp boolean := public.age_group_of(auth.uid());
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Accedi per entrare in una gang.'; END IF;
  IF grp IS NULL THEN RAISE EXCEPTION 'Per entrare in una gang conferma prima la tua età.'; END IF;
  IF coalesce((SELECT banned FROM public.profiles WHERE id = auth.uid()), true) THEN
    RAISE EXCEPTION 'Account non abilitato.';
  END IF;
  IF EXISTS (SELECT 1 FROM public.gang_members WHERE user_id = auth.uid()) THEN
    RAISE EXCEPTION 'Sei già in una gang: esci prima di entrare in un''altra.';
  END IF;
  SELECT * INTO g FROM public.gangs WHERE id = _gang FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Questa gang non esiste più.'; END IF;
  -- stesso messaggio per tutti i casi: non riveliamo la fascia d'età della gang
  IF g.adult IS DISTINCT FROM grp THEN RAISE EXCEPTION 'Non puoi entrare in questa gang.'; END IF;
  IF public.gang_member_count(_gang) >= 20 THEN RAISE EXCEPTION 'La gang è al completo (20 membri).'; END IF;
  INSERT INTO public.gang_members (user_id, gang_id) VALUES (auth.uid(), _gang);
END $$;

CREATE OR REPLACE FUNCTION public.gang_leave()
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Accedi per continuare.'; END IF;
  DELETE FROM public.gang_members WHERE user_id = auth.uid();
END $$;

CREATE OR REPLACE FUNCTION public.gang_kick(_user uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  gid uuid;
BEGIN
  SELECT gang_id INTO gid FROM public.gang_members WHERE user_id = auth.uid() AND role = 'leader';
  IF gid IS NULL THEN RAISE EXCEPTION 'Solo il capo della gang può allontanare un membro.'; END IF;
  IF _user = auth.uid() THEN RAISE EXCEPTION 'Per uscire usa “Lascia la gang”.'; END IF;
  DELETE FROM public.gang_members WHERE user_id = _user AND gang_id = gid;
END $$;

-- Il capo passa il ruolo a un altro membro.
CREATE OR REPLACE FUNCTION public.gang_promote(_user uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  gid uuid;
BEGIN
  SELECT gang_id INTO gid FROM public.gang_members WHERE user_id = auth.uid() AND role = 'leader';
  IF gid IS NULL THEN RAISE EXCEPTION 'Solo il capo può passare il ruolo.'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.gang_members WHERE user_id = _user AND gang_id = gid) THEN
    RAISE EXCEPTION 'Non è un membro della tua gang.';
  END IF;
  UPDATE public.gang_members SET role = 'member' WHERE user_id = auth.uid();
  UPDATE public.gang_members SET role = 'leader' WHERE user_id = _user;
END $$;

-- Esce il capo (o il suo account viene eliminato): passa il ruolo al membro più anziano;
-- se non resta nessuno la gang si scioglie.
CREATE OR REPLACE FUNCTION public.gang_members_after_delete()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  heir uuid;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.gangs WHERE id = OLD.gang_id) THEN RETURN OLD; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.gang_members WHERE gang_id = OLD.gang_id) THEN
    DELETE FROM public.gangs WHERE id = OLD.gang_id;
  ELSIF OLD.role = 'leader'
        AND NOT EXISTS (SELECT 1 FROM public.gang_members WHERE gang_id = OLD.gang_id AND role = 'leader') THEN
    SELECT user_id INTO heir FROM public.gang_members
    WHERE gang_id = OLD.gang_id ORDER BY joined_at LIMIT 1;
    UPDATE public.gang_members SET role = 'leader' WHERE user_id = heir;
  END IF;
  RETURN OLD;
END $$;
DROP TRIGGER IF EXISTS gang_members_after_delete ON public.gang_members;
CREATE TRIGGER gang_members_after_delete AFTER DELETE ON public.gang_members
FOR EACH ROW EXECUTE FUNCTION public.gang_members_after_delete();

-- ---------------------------------------------------------------------------
-- Missione settimanale (a rotazione, da lunedì a domenica, ora italiana)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.gang_week_start(_at timestamptz DEFAULT now())
RETURNS date LANGUAGE sql STABLE AS $$
  SELECT date_trunc('week', (_at AT TIME ZONE 'Europe/Rome'))::date
$$;

CREATE OR REPLACE FUNCTION public.gang_weekly(_gang uuid)
RETURNS TABLE (kind text, title text, target integer, progress integer, week_start date,
               week_end date, completed boolean)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE
  ws date := public.gang_week_start();
  lo timestamptz := (ws::timestamp AT TIME ZONE 'Europe/Rome');
  hi timestamptz := ((ws + 7)::timestamp AT TIME ZONE 'Europe/Rome');
  n integer := greatest(1, public.gang_member_count(_gang));
  k integer := (extract(week FROM ws)::integer) % 5;
  members uuid[] := ARRAY(SELECT user_id FROM public.gang_members WHERE gang_id = _gang);
BEGIN
  week_start := ws;
  week_end := ws + 6;
  completed := EXISTS (SELECT 1 FROM public.gang_mission_rewards r
                       WHERE r.gang_id = _gang AND r.week_start = ws);
  IF k = 0 THEN
    kind := 'finds'; target := greatest(5, 3 * n);
    title := format('Trovate insieme %s sassi', target);
    SELECT count(*) INTO progress FROM public.finds
    WHERE user_id = ANY (members) AND found_at >= lo AND found_at < hi;
  ELSIF k = 1 THEN
    kind := 'creates'; target := greatest(3, 2 * n);
    title := format('Nascondete %s sassi', target);
    SELECT count(*) INTO progress FROM public.rocks
    WHERE creator_id = ANY (members) AND created_at >= lo AND created_at < hi;
  ELSIF k = 2 THEN
    kind := 'points'; target := greatest(2000, 800 * n);
    title := format('Guadagnate insieme %s punti', target);
    SELECT coalesce(sum(public.member_points_between(m, lo, hi)), 0) INTO progress
    FROM unnest(members) AS m;
  ELSIF k = 3 THEN
    kind := 'gang_rocks'; target := greatest(2, n);
    title := format('Nascondete %s sassi di gang', target);
    SELECT count(*) INTO progress FROM public.rocks
    WHERE gang_id = _gang AND creator_id = ANY (members) AND created_at >= lo AND created_at < hi;
  ELSE
    kind := 'cities'; target := least(8, 3 + n / 3);
    title := format('Trovate sassi in %s città diverse', target);
    SELECT count(DISTINCT lower(city)) INTO progress FROM public.finds
    WHERE user_id = ANY (members) AND city IS NOT NULL AND found_at >= lo AND found_at < hi;
  END IF;
  progress := coalesce(progress, 0);
  RETURN NEXT;
END $$;

-- Se la missione è completata e non ancora premiata: punti ×2 per 24 ore a tutta la gang.
CREATE OR REPLACE FUNCTION public.gang_check_weekly(_gang uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  w record;
BEGIN
  IF _gang IS NULL THEN RETURN false; END IF;
  SELECT * INTO w FROM public.gang_weekly(_gang);
  IF w.completed OR w.progress < w.target THEN RETURN false; END IF;
  INSERT INTO public.gang_mission_rewards (gang_id, week_start) VALUES (_gang, w.week_start)
  ON CONFLICT DO NOTHING;
  IF NOT FOUND THEN RETURN false; END IF;
  UPDATE public.gangs SET boost_until = greatest(coalesce(boost_until, now()), now()) + interval '24 hours'
  WHERE id = _gang;
  RETURN true;
END $$;

-- ---------------------------------------------------------------------------
-- Punti di gang (sassi di gang e moltiplicatore ×2)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.gang_points_after_rock()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  pts integer := round(15 * public.day_multiplier(NEW.created_at));
  my_gang uuid;
BEGIN
  IF coalesce(current_setting('ciaorock.importing', true), '') = 'on' THEN RETURN NEW; END IF;
  BEGIN
    -- sasso di gang: i punti della creazione vanno anche agli altri membri
    IF NEW.gang_id IS NOT NULL THEN
      INSERT INTO public.points_ledger (user_id, amount, reason, ref, created_at)
      SELECT m.user_id, pts, 'gang', 'r:' || NEW.id, NEW.created_at
      FROM public.gang_members m
      WHERE m.gang_id = NEW.gang_id AND m.user_id <> NEW.creator_id
      ON CONFLICT DO NOTHING;
    END IF;
    -- gang con il ×2 attivo: raddoppia i punti di chi nasconde
    SELECT m.gang_id INTO my_gang FROM public.gang_members m
    JOIN public.gangs g ON g.id = m.gang_id
    WHERE m.user_id = NEW.creator_id AND g.boost_until > NEW.created_at;
    IF my_gang IS NOT NULL THEN
      INSERT INTO public.points_ledger (user_id, amount, reason, ref, created_at)
      VALUES (NEW.creator_id, pts, 'gang_boost', 'r:' || NEW.id, NEW.created_at)
      ON CONFLICT DO NOTHING;
    END IF;
    PERFORM public.gang_check_weekly((SELECT gang_id FROM public.gang_members WHERE user_id = NEW.creator_id));
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'gang_points_after_rock: %', SQLERRM;
  END;
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS rocks_gang_points ON public.rocks;
CREATE TRIGGER rocks_gang_points AFTER INSERT ON public.rocks
FOR EACH ROW EXECUTE FUNCTION public.gang_points_after_rock();

CREATE OR REPLACE FUNCTION public.gang_points_after_find()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  pts integer := round(coalesce(NEW.points_awarded, 10) * public.day_multiplier(NEW.found_at));
  rock_gang uuid;
  rock_creator uuid;
  finder_gang uuid;
  boosted boolean;
BEGIN
  IF coalesce(current_setting('ciaorock.importing', true), '') = 'on' THEN RETURN NEW; END IF;
  BEGIN
    SELECT gang_id, creator_id INTO rock_gang, rock_creator FROM public.rocks WHERE id = NEW.rock_id;
    SELECT gang_id INTO finder_gang FROM public.gang_members WHERE user_id = NEW.user_id;
    -- sasso di gang trovato da fuori: i punti del ritrovamento vanno a tutta quella gang
    -- (non ai membri che si trovano i sassi tra loro, per evitare di gonfiare i punti)
    IF rock_gang IS NOT NULL AND finder_gang IS DISTINCT FROM rock_gang THEN
      INSERT INTO public.points_ledger (user_id, amount, reason, ref, created_at)
      SELECT m.user_id, pts, 'gang', 'f:' || NEW.id, NEW.found_at
      FROM public.gang_members m
      WHERE m.gang_id = rock_gang AND m.user_id <> rock_creator
      ON CONFLICT DO NOTHING;
    END IF;
    -- gang di chi trova con il ×2 attivo
    SELECT g.boost_until > NEW.found_at INTO boosted FROM public.gangs g WHERE g.id = finder_gang;
    IF coalesce(boosted, false) THEN
      INSERT INTO public.points_ledger (user_id, amount, reason, ref, created_at)
      VALUES (NEW.user_id, pts, 'gang_boost', 'f:' || NEW.id, NEW.found_at)
      ON CONFLICT DO NOTHING;
    END IF;
    PERFORM public.gang_check_weekly(finder_gang);
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'gang_points_after_find: %', SQLERRM;
  END;
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS finds_gang_points ON public.finds;
CREATE TRIGGER finds_gang_points AFTER INSERT ON public.finds
FOR EACH ROW EXECUTE FUNCTION public.gang_points_after_find();

-- ---------------------------------------------------------------------------
-- Classifica delle gang (punti fatti dai membri da quando sono nella gang)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.gang_leaderboard()
RETURNS TABLE (id uuid, name text, emblem text, members integer, total integer, average integer,
               boost_until timestamptz)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  WITH pts AS (
    SELECT m.gang_id, count(*)::integer AS members,
           sum(public.member_points_between(m.user_id, m.joined_at, 'infinity'))::integer AS total
    FROM public.gang_members m
    GROUP BY m.gang_id
  )
  SELECT g.id, g.name, g.emblem, coalesce(p.members, 0), coalesce(p.total, 0),
         CASE WHEN coalesce(p.members, 0) = 0 THEN 0 ELSE (p.total / p.members) END,
         g.boost_until
  FROM public.gangs g
  LEFT JOIN pts p ON p.gang_id = g.id
$$;

-- ---------------------------------------------------------------------------
-- Sfide tra gang
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.gang_score_between(_gang uuid, _metric text, _from timestamptz, _to timestamptz)
RETURNS integer LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT CASE _metric
    WHEN 'finds' THEN (SELECT count(*)::integer FROM public.finds f
                       JOIN public.gang_members m ON m.user_id = f.user_id AND m.gang_id = _gang
                       WHERE f.found_at >= _from AND f.found_at < _to)
    ELSE (SELECT coalesce(sum(public.member_points_between(m.user_id, _from, _to)), 0)::integer
          FROM public.gang_members m WHERE m.gang_id = _gang)
  END
$$;

-- Chiude le sfide finite (premiando chi vince) e annulla gli inviti scaduti (48 ore).
CREATE OR REPLACE FUNCTION public.gang_challenges_resolve()
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  c public.gang_challenges%ROWTYPE;
  a integer;
  b integer;
  win uuid;
BEGIN
  UPDATE public.gang_challenges SET status = 'cancelled'
  WHERE status = 'pending' AND created_at < now() - interval '48 hours';
  FOR c IN SELECT * FROM public.gang_challenges
           WHERE status = 'active' AND ends_at <= now() FOR UPDATE SKIP LOCKED LOOP
    a := public.gang_score_between(c.challenger_gang, c.metric, c.starts_at, c.ends_at);
    b := public.gang_score_between(c.challenged_gang, c.metric, c.starts_at, c.ends_at);
    win := CASE WHEN a > b THEN c.challenger_gang WHEN b > a THEN c.challenged_gang END;
    UPDATE public.gang_challenges
       SET status = 'finished', challenger_score = a, challenged_score = b, winner_gang = win
     WHERE id = c.id;
    IF win IS NOT NULL THEN
      INSERT INTO public.purchases (user_id, item_id, price, source, seen)
      SELECT m.user_id, 'gang-campioni', 0, 'reward', false
      FROM public.gang_members m WHERE m.gang_id = win
      ON CONFLICT DO NOTHING;
    END IF;
  END LOOP;
END $$;

CREATE OR REPLACE FUNCTION public.gang_challenge(_target uuid, _metric text, _days integer)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  gid uuid;
  cid uuid;
BEGIN
  SELECT gang_id INTO gid FROM public.gang_members WHERE user_id = auth.uid() AND role = 'leader';
  IF gid IS NULL THEN RAISE EXCEPTION 'Solo il capo della gang può lanciare una sfida.'; END IF;
  IF _target = gid THEN RAISE EXCEPTION 'Non puoi sfidare la tua gang.'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.gangs WHERE id = _target) THEN
    RAISE EXCEPTION 'Questa gang non esiste più.';
  END IF;
  IF _metric NOT IN ('finds', 'points') OR _days NOT IN (3, 7) THEN
    RAISE EXCEPTION 'Sfida non valida.';
  END IF;
  PERFORM public.gang_challenges_resolve();
  IF EXISTS (SELECT 1 FROM public.gang_challenges
             WHERE status IN ('pending', 'active')
               AND ((challenger_gang = gid AND challenged_gang = _target)
                 OR (challenger_gang = _target AND challenged_gang = gid))) THEN
    RAISE EXCEPTION 'C''è già una sfida aperta con questa gang.';
  END IF;
  IF (SELECT count(*) FROM public.gang_challenges
      WHERE status IN ('pending', 'active') AND gid IN (challenger_gang, challenged_gang)) >= 3 THEN
    RAISE EXCEPTION 'La tua gang ha già 3 sfide aperte.';
  END IF;
  INSERT INTO public.gang_challenges (challenger_gang, challenged_gang, metric, days, created_by)
  VALUES (gid, _target, _metric, _days, auth.uid())
  RETURNING id INTO cid;
  RETURN cid;
END $$;

CREATE OR REPLACE FUNCTION public.gang_challenge_respond(_challenge uuid, _accept boolean)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  c public.gang_challenges%ROWTYPE;
BEGIN
  PERFORM public.gang_challenges_resolve();
  SELECT * INTO c FROM public.gang_challenges WHERE id = _challenge FOR UPDATE;
  IF NOT FOUND OR c.status <> 'pending' THEN RAISE EXCEPTION 'Questa sfida non è più in attesa.'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.gang_members
                 WHERE user_id = auth.uid() AND gang_id = c.challenged_gang AND role = 'leader') THEN
    RAISE EXCEPTION 'Solo il capo della gang sfidata può rispondere.';
  END IF;
  IF _accept THEN
    UPDATE public.gang_challenges
       SET status = 'active', starts_at = now(), ends_at = now() + make_interval(days => c.days)
     WHERE id = _challenge;
  ELSE
    UPDATE public.gang_challenges SET status = 'declined' WHERE id = _challenge;
  END IF;
END $$;

CREATE OR REPLACE FUNCTION public.gang_challenge_cancel(_challenge uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  UPDATE public.gang_challenges SET status = 'cancelled'
  WHERE id = _challenge AND status = 'pending'
    AND challenger_gang IN (SELECT gang_id FROM public.gang_members
                            WHERE user_id = auth.uid() AND role = 'leader');
  IF NOT FOUND THEN RAISE EXCEPTION 'Non puoi annullare questa sfida.'; END IF;
END $$;

-- Le sfide della mia gang, con il punteggio aggiornato di quelle in corso.
CREATE OR REPLACE FUNCTION public.my_gang_challenges()
RETURNS TABLE (id uuid, status text, metric text, days integer, created_at timestamptz,
               starts_at timestamptz, ends_at timestamptz, mine_is_challenger boolean,
               other_gang uuid, other_name text, other_emblem text,
               my_score integer, other_score integer, won boolean)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  gid uuid := public.my_gang_id();
BEGIN
  IF gid IS NULL THEN RETURN; END IF;
  PERFORM public.gang_challenges_resolve();
  RETURN QUERY
  SELECT c.id, c.status, c.metric, c.days, c.created_at, c.starts_at, c.ends_at,
         c.challenger_gang = gid,
         o.id, o.name, o.emblem,
         CASE WHEN c.status = 'finished'
              THEN CASE WHEN c.challenger_gang = gid THEN c.challenger_score ELSE c.challenged_score END
              WHEN c.status = 'active' THEN public.gang_score_between(gid, c.metric, c.starts_at, least(c.ends_at, now()))
         END,
         CASE WHEN c.status = 'finished'
              THEN CASE WHEN c.challenger_gang = gid THEN c.challenged_score ELSE c.challenger_score END
              WHEN c.status = 'active' THEN public.gang_score_between(o.id, c.metric, c.starts_at, least(c.ends_at, now()))
         END,
         CASE WHEN c.status = 'finished' THEN c.winner_gang = gid END
  FROM public.gang_challenges c
  JOIN public.gangs o ON o.id = CASE WHEN c.challenger_gang = gid THEN c.challenged_gang ELSE c.challenger_gang END
  WHERE gid IN (c.challenger_gang, c.challenged_gang)
    AND (c.status IN ('pending', 'active') OR c.created_at > now() - interval '30 days')
  ORDER BY c.created_at DESC;
END $$;

-- Stato della mia gang in una chiamata: missione (con eventuale premio appena ottenuto).
CREATE OR REPLACE FUNCTION public.my_gang_weekly()
RETURNS TABLE (kind text, title text, target integer, progress integer, week_start date,
               week_end date, completed boolean, boost_until timestamptz)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  gid uuid := public.my_gang_id();
BEGIN
  IF gid IS NULL THEN RETURN; END IF;
  PERFORM public.gang_check_weekly(gid);
  RETURN QUERY
  SELECT w.kind, w.title, w.target, w.progress, w.week_start, w.week_end, w.completed, g.boost_until
  FROM public.gang_weekly(gid) w, public.gangs g WHERE g.id = gid;
END $$;

-- ---------------------------------------------------------------------------
-- Permessi sulle funzioni
-- ---------------------------------------------------------------------------
DO $$
DECLARE fn text;
BEGIN
  FOREACH fn IN ARRAY ARRAY[
    'public.my_gang_id()', 'public.gang_join(uuid)', 'public.gang_leave()', 'public.gang_kick(uuid)',
    'public.gang_promote(uuid)', 'public.gang_leaderboard()', 'public.gang_challenge(uuid, text, integer)',
    'public.gang_challenge_respond(uuid, boolean)', 'public.gang_challenge_cancel(uuid)',
    'public.my_gang_challenges()', 'public.my_gang_weekly()', 'public.gang_chat_allowed()'
  ] LOOP
    EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM public, anon', fn);
    EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated, service_role', fn);
  END LOOP;
  FOREACH fn IN ARRAY ARRAY[
    'public.gang_create_for(uuid, text, text, text)', 'public.gang_update_for(uuid, text, text, text)',
    'public.age_group_of(uuid)', 'public.member_points_between(uuid, timestamptz, timestamptz)',
    'public.gang_member_count(uuid)', 'public.gang_weekly(uuid)', 'public.gang_check_weekly(uuid)',
    'public.gang_score_between(uuid, text, timestamptz, timestamptz)', 'public.gang_challenges_resolve()'
  ] LOOP
    EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM public, anon, authenticated', fn);
    EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role', fn);
  END LOOP;
END $$;

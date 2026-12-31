-- Gang: missioni a catena e premi variabili.
--
--  * Missioni: quando la gang completa la missione della settimana ne parte subito un'altra
--    (diversa e un po' più impegnativa), fino a domenica. Ogni missione conta solo ciò che si fa
--    dopo la precedente.
--  * Premi delle missioni (si vedono prima di iniziare): punti ×2 per 24 ore, punti di gang
--    oppure una targhetta di gang per tutti i membri.
--  * Premi delle sfide (decisi quando la sfida viene lanciata): una targhetta di gang, punti ×3
--    per 24 ore a tutta la gang, oppure punti di gang (al massimo 3000).
--  * Punti di gang: si sommano al punteggio della gang nella classifica delle gang (non ai
--    punti dei singoli giocatori).

-- ---------------------------------------------------------------------------
-- Tabelle
-- ---------------------------------------------------------------------------
ALTER TABLE public.gangs ADD COLUMN IF NOT EXISTS boost_multiplier integer NOT NULL DEFAULT 2;
ALTER TABLE public.gangs DROP CONSTRAINT IF EXISTS gangs_boost_multiplier;
ALTER TABLE public.gangs ADD CONSTRAINT gangs_boost_multiplier CHECK (boost_multiplier IN (2, 3));
GRANT SELECT (boost_multiplier) ON public.gangs TO authenticated;

ALTER TABLE public.gang_mission_rewards
  ADD COLUMN IF NOT EXISTS seq integer NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS reward_kind text,
  ADD COLUMN IF NOT EXISTS reward_value text;
ALTER TABLE public.gang_mission_rewards DROP CONSTRAINT IF EXISTS gang_mission_rewards_pkey;
ALTER TABLE public.gang_mission_rewards ADD PRIMARY KEY (gang_id, week_start, seq);

CREATE TABLE IF NOT EXISTS public.gang_points (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  gang_id uuid NOT NULL REFERENCES public.gangs(id) ON DELETE CASCADE,
  amount integer NOT NULL CHECK (amount > 0),
  reason text NOT NULL CHECK (reason IN ('mission', 'challenge')),
  ref text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (gang_id, reason, ref)
);
GRANT SELECT ON public.gang_points TO authenticated;
GRANT ALL ON public.gang_points TO service_role;
ALTER TABLE public.gang_points ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS gang_points_select ON public.gang_points;
CREATE POLICY gang_points_select ON public.gang_points FOR SELECT TO authenticated USING (true);

ALTER TABLE public.gang_challenges
  ADD COLUMN IF NOT EXISTS reward_kind text,
  ADD COLUMN IF NOT EXISTS reward_value text;
ALTER TABLE public.gang_challenges DROP CONSTRAINT IF EXISTS gang_challenges_reward_kind;
ALTER TABLE public.gang_challenges ADD CONSTRAINT gang_challenges_reward_kind
  CHECK (reward_kind IS NULL OR reward_kind IN ('plate', 'gang_points', 'boost3'));

-- Targhette che si vincono con missioni e sfide di gang (non si comprano)
INSERT INTO public.shop_items (id, kind, label, description, icon, price, style, sort, reward_only) VALUES
  ('gang-settimana', 'plate', 'Gang della settimana', 'Missione di gang completata', '📅', NULL, 'gold-shine', 910, true),
  ('gang-esploratori', 'plate', 'Esploratori di gang', 'Missione di gang completata', '🧭', NULL, 'gold', 920, true),
  ('gang-acciaio', 'plate', 'Squadra d''acciaio', 'Missione di gang completata', '🛡️', NULL, 'silver-shine', 930, true),
  ('gang-leggende', 'plate', 'Leggende di gang', 'Per chi ha vinto una sfida tra gang', '👑', NULL, 'violet-shine', 940, true)
ON CONFLICT (id) DO NOTHING;

-- ---------------------------------------------------------------------------
-- Premi
-- ---------------------------------------------------------------------------
-- Numero "a caso" ma ripetibile da un testo (per scegliere premi e targhette).
CREATE OR REPLACE FUNCTION public.gang_dice(_seed text, _sides integer)
RETURNS integer LANGUAGE sql IMMUTABLE AS $$
  SELECT (('x' || substr(md5(_seed), 1, 7))::bit(28)::integer % _sides)
$$;

CREATE OR REPLACE FUNCTION public.gang_reward_label(_kind text, _value text)
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT CASE _kind
    WHEN 'boost2' THEN 'Punti ×2 per 24 ore a tutta la gang'
    WHEN 'boost3' THEN 'Punti ×3 per 24 ore a tutta la gang'
    WHEN 'gang_points' THEN _value || ' punti di gang'
    WHEN 'plate' THEN 'Targhetta “' || coalesce((SELECT label FROM public.shop_items WHERE id = _value), _value) || '” per tutti i membri'
    ELSE 'Premio'
  END
$$;

-- Premio della missione numero _seq della settimana (ripetibile: si vede prima di iniziare).
CREATE OR REPLACE FUNCTION public.gang_mission_reward(_gang uuid, _week date, _seq integer)
RETURNS TABLE (kind text, value text)
LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE public.gang_dice(_gang::text || _week::text || _seq, 3)
           WHEN 0 THEN 'boost2' WHEN 1 THEN 'gang_points' ELSE 'plate' END,
         CASE public.gang_dice(_gang::text || _week::text || _seq, 3)
           WHEN 0 THEN NULL
           WHEN 1 THEN least(2000, 500 + 250 * _seq)::text
           ELSE (ARRAY['gang-settimana', 'gang-esploratori', 'gang-acciaio'])
                [1 + public.gang_dice(_gang::text || _week::text || _seq || 'p', 3)]
         END
$$;

-- Applica un premio a una gang.
CREATE OR REPLACE FUNCTION public.gang_apply_reward(_gang uuid, _kind text, _value text, _reason text, _ref text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  mult integer := CASE _kind WHEN 'boost3' THEN 3 ELSE 2 END;
BEGIN
  IF _kind IN ('boost2', 'boost3') THEN
    -- un ×3 in corso non si abbassa a ×2: si allunga
    UPDATE public.gangs
       SET boost_multiplier = CASE WHEN boost_until > now() THEN greatest(boost_multiplier, mult) ELSE mult END,
           boost_until = greatest(coalesce(boost_until, now()), now()) + interval '24 hours'
     WHERE id = _gang;
  ELSIF _kind = 'gang_points' THEN
    INSERT INTO public.gang_points (gang_id, amount, reason, ref)
    VALUES (_gang, least(3000, greatest(1, _value::integer)), _reason, _ref)
    ON CONFLICT DO NOTHING;
  ELSIF _kind = 'plate' THEN
    INSERT INTO public.purchases (user_id, item_id, price, source, seen)
    SELECT m.user_id, _value, 0, 'reward', false
    FROM public.gang_members m WHERE m.gang_id = _gang
    ON CONFLICT DO NOTHING;
  END IF;
END $$;

-- ---------------------------------------------------------------------------
-- Missioni a catena
-- ---------------------------------------------------------------------------
DROP FUNCTION IF EXISTS public.my_gang_weekly();
DROP FUNCTION IF EXISTS public.gang_weekly(uuid);
CREATE FUNCTION public.gang_weekly(_gang uuid)
RETURNS TABLE (kind text, title text, target integer, progress integer, week_start date,
               week_end date, seq integer, reward_kind text, reward_value text, reward_label text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE
  ws date := public.gang_week_start();
  week_lo timestamptz := (ws::timestamp AT TIME ZONE 'Europe/Rome');
  hi timestamptz := ((ws + 7)::timestamp AT TIME ZONE 'Europe/Rome');
  lo timestamptz;
  n integer := greatest(1, public.gang_member_count(_gang));
  k integer;
  scale numeric;
  members uuid[] := ARRAY(SELECT user_id FROM public.gang_members WHERE gang_id = _gang);
BEGIN
  week_start := ws;
  week_end := ws + 6;
  SELECT count(*), max(r.completed_at) INTO seq, lo
  FROM public.gang_mission_rewards r WHERE r.gang_id = _gang AND r.week_start = ws;
  -- la missione nuova conta solo ciò che si fa dopo la precedente
  lo := greatest(week_lo, coalesce(lo, week_lo));
  k := (extract(week FROM ws)::integer + seq) % 5;
  scale := 1 + 0.5 * seq;
  IF k = 0 THEN
    kind := 'finds'; target := ceil(greatest(5, 3 * n) * scale);
    title := format('Trovate insieme %s sassi', target);
    SELECT count(*) INTO progress FROM public.finds
    WHERE user_id = ANY (members) AND found_at >= lo AND found_at < hi;
  ELSIF k = 1 THEN
    kind := 'creates'; target := ceil(greatest(3, 2 * n) * scale);
    title := format('Nascondete %s sassi', target);
    SELECT count(*) INTO progress FROM public.rocks
    WHERE creator_id = ANY (members) AND created_at >= lo AND created_at < hi;
  ELSIF k = 2 THEN
    kind := 'points'; target := ceil(greatest(2000, 800 * n) * scale);
    title := format('Guadagnate insieme %s punti', target);
    SELECT coalesce(sum(public.member_points_between(m, lo, hi)), 0) INTO progress
    FROM unnest(members) AS m;
  ELSIF k = 3 THEN
    kind := 'gang_rocks'; target := ceil(greatest(2, n) * scale);
    title := format('Nascondete %s sassi di gang', target);
    SELECT count(*) INTO progress FROM public.rocks
    WHERE gang_id = _gang AND creator_id = ANY (members) AND created_at >= lo AND created_at < hi;
  ELSE
    kind := 'cities'; target := least(10, ceil((3 + n / 3) * scale));
    title := format('Trovate sassi in %s città diverse', target);
    SELECT count(DISTINCT lower(city)) INTO progress FROM public.finds
    WHERE user_id = ANY (members) AND city IS NOT NULL AND found_at >= lo AND found_at < hi;
  END IF;
  progress := coalesce(progress, 0);
  SELECT r.kind, r.value INTO reward_kind, reward_value FROM public.gang_mission_reward(_gang, ws, seq) r;
  reward_label := public.gang_reward_label(reward_kind, reward_value);
  RETURN NEXT;
END $$;

-- Missione completata: premio e via con la prossima (si ripete se anche quella è già fatta).
CREATE OR REPLACE FUNCTION public.gang_check_weekly(_gang uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  w record;
  done boolean := false;
  i integer := 0;
BEGIN
  IF _gang IS NULL THEN RETURN false; END IF;
  LOOP
    i := i + 1;
    EXIT WHEN i > 5;
    SELECT * INTO w FROM public.gang_weekly(_gang);
    EXIT WHEN w.progress < w.target;
    INSERT INTO public.gang_mission_rewards (gang_id, week_start, seq, reward_kind, reward_value, completed_at)
    VALUES (_gang, w.week_start, w.seq, w.reward_kind, w.reward_value, clock_timestamp())
    ON CONFLICT DO NOTHING;
    EXIT WHEN NOT FOUND;
    PERFORM public.gang_apply_reward(_gang, w.reward_kind, w.reward_value, 'mission',
                                     w.week_start::text || ':' || w.seq);
    done := true;
  END LOOP;
  RETURN done;
END $$;

CREATE FUNCTION public.my_gang_weekly()
RETURNS TABLE (kind text, title text, target integer, progress integer, week_start date,
               week_end date, seq integer, reward_kind text, reward_value text, reward_label text,
               boost_until timestamptz, boost_multiplier integer)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  gid uuid := public.my_gang_id();
BEGIN
  IF gid IS NULL THEN RETURN; END IF;
  PERFORM public.gang_check_weekly(gid);
  RETURN QUERY
  SELECT w.kind, w.title, w.target, w.progress, w.week_start, w.week_end, w.seq,
         w.reward_kind, w.reward_value, w.reward_label, g.boost_until, g.boost_multiplier
  FROM public.gang_weekly(gid) w, public.gangs g WHERE g.id = gid;
END $$;

-- ---------------------------------------------------------------------------
-- Moltiplicatore ×2 o ×3 sui punti dei membri
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.gang_points_after_rock()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  pts integer := round(15 * public.day_multiplier(NEW.created_at));
  mult integer;
BEGIN
  IF coalesce(current_setting('ciaorock.importing', true), '') = 'on' THEN RETURN NEW; END IF;
  BEGIN
    IF NEW.gang_id IS NOT NULL THEN
      INSERT INTO public.points_ledger (user_id, amount, reason, ref, created_at)
      SELECT m.user_id, pts, 'gang', 'r:' || NEW.id, NEW.created_at
      FROM public.gang_members m
      WHERE m.gang_id = NEW.gang_id AND m.user_id <> NEW.creator_id
      ON CONFLICT DO NOTHING;
    END IF;
    SELECT g.boost_multiplier INTO mult FROM public.gang_members m
    JOIN public.gangs g ON g.id = m.gang_id
    WHERE m.user_id = NEW.creator_id AND g.boost_until > NEW.created_at;
    IF mult IS NOT NULL THEN
      INSERT INTO public.points_ledger (user_id, amount, reason, ref, created_at)
      VALUES (NEW.creator_id, pts * (mult - 1), 'gang_boost', 'r:' || NEW.id, NEW.created_at)
      ON CONFLICT DO NOTHING;
    END IF;
    PERFORM public.gang_check_weekly((SELECT gang_id FROM public.gang_members WHERE user_id = NEW.creator_id));
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'gang_points_after_rock: %', SQLERRM;
  END;
  RETURN NEW;
END $$;

CREATE OR REPLACE FUNCTION public.gang_points_after_find()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  pts integer := round(coalesce(NEW.points_awarded, 10) * public.day_multiplier(NEW.found_at));
  rock_gang uuid;
  rock_creator uuid;
  finder_gang uuid;
  mult integer;
BEGIN
  IF coalesce(current_setting('ciaorock.importing', true), '') = 'on' THEN RETURN NEW; END IF;
  BEGIN
    SELECT gang_id, creator_id INTO rock_gang, rock_creator FROM public.rocks WHERE id = NEW.rock_id;
    SELECT gang_id INTO finder_gang FROM public.gang_members WHERE user_id = NEW.user_id;
    IF rock_gang IS NOT NULL AND finder_gang IS DISTINCT FROM rock_gang THEN
      INSERT INTO public.points_ledger (user_id, amount, reason, ref, created_at)
      SELECT m.user_id, pts, 'gang', 'f:' || NEW.id, NEW.found_at
      FROM public.gang_members m
      WHERE m.gang_id = rock_gang AND m.user_id <> rock_creator
      ON CONFLICT DO NOTHING;
    END IF;
    SELECT g.boost_multiplier INTO mult FROM public.gangs g
    WHERE g.id = finder_gang AND g.boost_until > NEW.found_at;
    IF mult IS NOT NULL THEN
      INSERT INTO public.points_ledger (user_id, amount, reason, ref, created_at)
      VALUES (NEW.user_id, pts * (mult - 1), 'gang_boost', 'f:' || NEW.id, NEW.found_at)
      ON CONFLICT DO NOTHING;
    END IF;
    PERFORM public.gang_check_weekly(finder_gang);
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'gang_points_after_find: %', SQLERRM;
  END;
  RETURN NEW;
END $$;

-- ---------------------------------------------------------------------------
-- Classifica: ai punti dei membri si sommano i punti di gang vinti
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
  ), bonus AS (
    SELECT gang_id, sum(amount)::integer AS total FROM public.gang_points GROUP BY gang_id
  )
  SELECT g.id, g.name, g.emblem, coalesce(p.members, 0),
         coalesce(p.total, 0) + coalesce(b.total, 0),
         CASE WHEN coalesce(p.members, 0) = 0 THEN 0
              ELSE (coalesce(p.total, 0) + coalesce(b.total, 0)) / p.members END,
         g.boost_until
  FROM public.gangs g
  LEFT JOIN pts p ON p.gang_id = g.id
  LEFT JOIN bonus b ON b.gang_id = g.id
$$;

-- ---------------------------------------------------------------------------
-- Sfide: premio deciso al lancio, assegnato a chi vince
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.gang_challenge(_target uuid, _metric text, _days integer)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  gid uuid;
  cid uuid := gen_random_uuid();
  dice integer := public.gang_dice(cid::text, 3);
  rkind text;
  rvalue text;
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
  IF dice = 0 THEN
    rkind := 'plate';
    rvalue := (ARRAY['gang-campioni', 'gang-leggende'])[1 + public.gang_dice(cid::text || 'p', 2)];
  ELSIF dice = 1 THEN
    rkind := 'gang_points';
    -- 3 giorni: da 500 a 1500; 7 giorni: da 1000 a 3000 (mai più di 3000)
    rvalue := (CASE WHEN _days = 7 THEN 1000 + 100 * public.gang_dice(cid::text || 'n', 21)
                    ELSE 500 + 100 * public.gang_dice(cid::text || 'n', 11) END)::text;
  ELSE
    rkind := 'boost3';
  END IF;
  INSERT INTO public.gang_challenges (id, challenger_gang, challenged_gang, metric, days, created_by,
                                      reward_kind, reward_value)
  VALUES (cid, gid, _target, _metric, _days, auth.uid(), rkind, rvalue);
  RETURN cid;
END $$;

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
      -- sfide lanciate prima dei premi variabili: la targhetta Campioni di gang
      PERFORM public.gang_apply_reward(win, coalesce(c.reward_kind, 'plate'),
                                       coalesce(c.reward_value, 'gang-campioni'), 'challenge', c.id::text);
    END IF;
  END LOOP;
END $$;

DROP FUNCTION IF EXISTS public.my_gang_challenges();
CREATE FUNCTION public.my_gang_challenges()
RETURNS TABLE (id uuid, status text, metric text, days integer, created_at timestamptz,
               starts_at timestamptz, ends_at timestamptz, mine_is_challenger boolean,
               other_gang uuid, other_name text, other_emblem text,
               my_score integer, other_score integer, won boolean, reward_label text)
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
         CASE WHEN c.status = 'finished' THEN c.winner_gang = gid END,
         public.gang_reward_label(coalesce(c.reward_kind, 'plate'), coalesce(c.reward_value, 'gang-campioni'))
  FROM public.gang_challenges c
  JOIN public.gangs o ON o.id = CASE WHEN c.challenger_gang = gid THEN c.challenged_gang ELSE c.challenger_gang END
  WHERE gid IN (c.challenger_gang, c.challenged_gang)
    AND (c.status IN ('pending', 'active') OR c.created_at > now() - interval '30 days')
  ORDER BY c.created_at DESC;
END $$;

-- ---------------------------------------------------------------------------
-- Permessi
-- ---------------------------------------------------------------------------
DO $$
DECLARE fn text;
BEGIN
  FOREACH fn IN ARRAY ARRAY[
    'public.my_gang_weekly()', 'public.my_gang_challenges()', 'public.gang_challenge(uuid, text, integer)',
    'public.gang_leaderboard()'
  ] LOOP
    EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM public, anon', fn);
    EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated, service_role', fn);
  END LOOP;
  FOREACH fn IN ARRAY ARRAY[
    'public.gang_weekly(uuid)', 'public.gang_check_weekly(uuid)', 'public.gang_challenges_resolve()',
    'public.gang_apply_reward(uuid, text, text, text, text)', 'public.gang_reward_label(text, text)',
    'public.gang_mission_reward(uuid, date, integer)', 'public.gang_dice(text, integer)'
  ] LOOP
    EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM public, anon, authenticated', fn);
    EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role', fn);
  END LOOP;
END $$;

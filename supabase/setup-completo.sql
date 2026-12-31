-- Schema completo di Ciao Rock per un progetto Supabase NUOVO.
-- Incollalo una volta sola nel SQL Editor e premi Run.
-- Generato concatenando, in ordine, le migrazioni di supabase/migrations e drizzle/migrations.


-- ============================================================
-- supabase/migrations/20260815063116_e8dc89b2-d911-48ea-a2cd-f71b5fa207e1.sql
-- ============================================================
CREATE TABLE public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  nickname text NOT NULL UNIQUE,
  bio text NOT NULL DEFAULT '',
  streak_current integer NOT NULL DEFAULT 1,
  streak_best integer NOT NULL DEFAULT 1,
  last_login_date date,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX profiles_nickname_lower_idx ON public.profiles (lower(nickname));

CREATE TABLE public.rocks (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL,
  clue text NOT NULL,
  photo text NOT NULL,
  lat double precision NOT NULL,
  lng double precision NOT NULL,
  difficulty text NOT NULL DEFAULT 'Facile',
  creator_id uuid NOT NULL DEFAULT auth.uid() REFERENCES public.profiles(id) ON DELETE CASCADE,
  hidden_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  move_count integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX rocks_created_at_idx ON public.rocks (created_at DESC);

CREATE TABLE public.finds (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  rock_id uuid NOT NULL REFERENCES public.rocks(id) ON DELETE CASCADE,
  user_id uuid NOT NULL DEFAULT auth.uid() REFERENCES public.profiles(id) ON DELETE CASCADE,
  photo text NOT NULL,
  lat double precision,
  lng double precision,
  city text,
  region text,
  country text,
  continent text,
  found_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (rock_id, user_id)
);
CREATE INDEX finds_user_idx ON public.finds (user_id);

CREATE TABLE public.friendships (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL DEFAULT auth.uid() REFERENCES public.profiles(id) ON DELETE CASCADE,
  friend_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, friend_id)
);

GRANT SELECT, INSERT, UPDATE, DELETE ON public.profiles TO authenticated;
GRANT ALL ON public.profiles TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.rocks TO authenticated;
GRANT ALL ON public.rocks TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.finds TO authenticated;
GRANT ALL ON public.finds TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.friendships TO authenticated;
GRANT ALL ON public.friendships TO service_role;

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.rocks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.finds ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.friendships ENABLE ROW LEVEL SECURITY;

CREATE POLICY "profiles_select_authenticated" ON public.profiles FOR SELECT TO authenticated USING (true);
CREATE POLICY "profiles_insert_own" ON public.profiles FOR INSERT TO authenticated WITH CHECK (id = auth.uid());
CREATE POLICY "profiles_update_own" ON public.profiles FOR UPDATE TO authenticated USING (id = auth.uid()) WITH CHECK (id = auth.uid());

CREATE POLICY "rocks_select_authenticated" ON public.rocks FOR SELECT TO authenticated USING (true);
CREATE POLICY "rocks_insert_own" ON public.rocks FOR INSERT TO authenticated WITH CHECK (creator_id = auth.uid());
CREATE POLICY "rocks_update_authenticated" ON public.rocks FOR UPDATE TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "rocks_delete_own" ON public.rocks FOR DELETE TO authenticated USING (creator_id = auth.uid());

CREATE POLICY "finds_select_authenticated" ON public.finds FOR SELECT TO authenticated USING (true);
CREATE POLICY "finds_insert_own" ON public.finds FOR INSERT TO authenticated WITH CHECK (user_id = auth.uid());
CREATE POLICY "finds_delete_own" ON public.finds FOR DELETE TO authenticated USING (user_id = auth.uid());

CREATE POLICY "friendships_select_own" ON public.friendships FOR SELECT TO authenticated USING (user_id = auth.uid() OR friend_id = auth.uid());
CREATE POLICY "friendships_insert_own" ON public.friendships FOR INSERT TO authenticated WITH CHECK (user_id = auth.uid());
CREATE POLICY "friendships_delete_own" ON public.friendships FOR DELETE TO authenticated USING (user_id = auth.uid());

CREATE OR REPLACE FUNCTION public.set_updated_at() RETURNS trigger AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SET search_path = public;

CREATE TRIGGER rocks_set_updated_at BEFORE UPDATE ON public.rocks
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

ALTER PUBLICATION supabase_realtime ADD TABLE public.rocks;
ALTER PUBLICATION supabase_realtime ADD TABLE public.finds;;

-- ============================================================
-- supabase/migrations/20260908054004_d4a4b841-13bb-4a6a-afbb-74d564716177.sql
-- ============================================================
create type public.app_role as enum ('admin');

create table public.user_roles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null,
  role public.app_role not null,
  created_at timestamptz not null default now(),
  unique (user_id, role)
);
grant select on public.user_roles to authenticated;
grant all on public.user_roles to service_role;
alter table public.user_roles enable row level security;
create policy user_roles_select_authenticated on public.user_roles for select to authenticated using (true);

create or replace function public.has_role(_user_id uuid, _role public.app_role)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.user_roles where user_id = _user_id and role = _role)
$$;

insert into public.user_roles (user_id, role) values ('764c9bcc-3de9-41e9-9ffc-7bc5ce234feb', 'admin');

alter table public.profiles add column points_adjust integer not null default 0;
alter table public.profiles add column banned boolean not null default false;

create policy profiles_update_admin on public.profiles for update to authenticated
  using (public.has_role(auth.uid(), 'admin')) with check (public.has_role(auth.uid(), 'admin'));

create table public.double_days (
  id uuid primary key default gen_random_uuid(),
  day date not null unique,
  multiplier integer not null default 2,
  created_at timestamptz not null default now()
);
grant select, insert, update, delete on public.double_days to authenticated;
grant all on public.double_days to service_role;
alter table public.double_days enable row level security;
create policy double_days_select_authenticated on public.double_days for select to authenticated using (true);
create policy double_days_admin_insert on public.double_days for insert to authenticated with check (public.has_role(auth.uid(), 'admin'));
create policy double_days_admin_update on public.double_days for update to authenticated using (public.has_role(auth.uid(), 'admin')) with check (public.has_role(auth.uid(), 'admin'));
create policy double_days_admin_delete on public.double_days for delete to authenticated using (public.has_role(auth.uid(), 'admin'));

create policy rocks_delete_admin on public.rocks for delete to authenticated using (public.has_role(auth.uid(), 'admin'));
;

-- ============================================================
-- supabase/migrations/20260908054016_acf0a4f2-13e2-4f45-937c-f7251c538f1d.sql
-- ============================================================
revoke execute on function public.has_role(uuid, public.app_role) from anon, public;
grant execute on function public.has_role(uuid, public.app_role) to authenticated, service_role;;

-- ============================================================
-- supabase/migrations/20260909053544_8842d8fe-60f5-43ae-85fd-7e0e4c52690c.sql
-- ============================================================
ALTER TABLE public.rocks ADD COLUMN IF NOT EXISTS deleted_at timestamptz;
CREATE INDEX IF NOT EXISTS rocks_deleted_at_idx ON public.rocks (deleted_at);;

-- ============================================================
-- supabase/migrations/20260912061137_7f8b35be-6511-4e38-baac-d9a3ca0598d3.sql
-- ============================================================
CREATE TABLE public.messages (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  sender_id uuid NOT NULL DEFAULT auth.uid() REFERENCES public.profiles(id) ON DELETE CASCADE,
  recipient_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  body text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

GRANT SELECT, INSERT, DELETE ON public.messages TO authenticated;
GRANT ALL ON public.messages TO service_role;

ALTER TABLE public.messages ENABLE ROW LEVEL SECURITY;

CREATE POLICY "messages_select_own" ON public.messages FOR SELECT TO authenticated
  USING (sender_id = auth.uid() OR recipient_id = auth.uid());
CREATE POLICY "messages_insert_own" ON public.messages FOR INSERT TO authenticated
  WITH CHECK (sender_id = auth.uid());
CREATE POLICY "messages_delete_own" ON public.messages FOR DELETE TO authenticated
  USING (sender_id = auth.uid());

CREATE INDEX messages_pair_idx ON public.messages (sender_id, recipient_id, created_at DESC);
CREATE INDEX messages_recipient_idx ON public.messages (recipient_id, created_at DESC);

CREATE TABLE public.announcements (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  title text NOT NULL,
  body text NOT NULL,
  created_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

GRANT SELECT, INSERT, DELETE ON public.announcements TO authenticated;
GRANT ALL ON public.announcements TO service_role;

ALTER TABLE public.announcements ENABLE ROW LEVEL SECURITY;

CREATE POLICY "announcements_select_authenticated" ON public.announcements FOR SELECT TO authenticated USING (true);
CREATE POLICY "announcements_insert_admin" ON public.announcements FOR INSERT TO authenticated
  WITH CHECK (public.has_role(auth.uid(), 'admin'));
CREATE POLICY "announcements_delete_admin" ON public.announcements FOR DELETE TO authenticated
  USING (public.has_role(auth.uid(), 'admin'));

CREATE INDEX announcements_created_idx ON public.announcements (created_at DESC);

ALTER PUBLICATION supabase_realtime ADD TABLE public.messages;
ALTER PUBLICATION supabase_realtime ADD TABLE public.announcements;;

-- ============================================================
-- drizzle/migrations/0000_rock_points_ratings.sql
-- ============================================================
ALTER TABLE public.rocks
  ADD COLUMN IF NOT EXISTS points integer NOT NULL DEFAULT 150,
  ADD COLUMN IF NOT EXISTS points_override integer,
  ADD COLUMN IF NOT EXISTS rating_avg numeric(3,2),
  ADD COLUMN IF NOT EXISTS rating_count integer NOT NULL DEFAULT 0;

ALTER TABLE public.finds ADD COLUMN IF NOT EXISTS points_awarded integer NOT NULL DEFAULT 10;

CREATE OR REPLACE FUNCTION public.tier_points(_tier text)
RETURNS integer LANGUAGE sql IMMUTABLE SET search_path = public AS $$
  SELECT CASE _tier
    WHEN 'Leggendario' THEN 1000
    WHEN 'Difficile' THEN 650
    WHEN 'Medio' THEN 350
    WHEN 'Media' THEN 350
    ELSE 150 END
$$;

CREATE OR REPLACE FUNCTION public.tier_from_avg(_avg numeric)
RETURNS text LANGUAGE sql IMMUTABLE SET search_path = public AS $$
  SELECT CASE WHEN _avg >= 4.25 THEN 'Leggendario'
              WHEN _avg >= 3.25 THEN 'Difficile'
              WHEN _avg >= 2.25 THEN 'Medio'
              ELSE 'Facile' END
$$;

CREATE OR REPLACE FUNCTION public.rocks_compute_points()
RETURNS trigger LANGUAGE plpgsql SET search_path = public AS $$
BEGIN
  IF NEW.points_override IS NOT NULL THEN
    NEW.points := NEW.points_override;
  ELSIF NEW.rating_count >= 2 AND NEW.rating_avg IS NOT NULL THEN
    NEW.points := public.tier_points(public.tier_from_avg(NEW.rating_avg));
  ELSE
    NEW.points := public.tier_points(NEW.difficulty);
  END IF;
  RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS rocks_compute_points ON public.rocks;
CREATE TRIGGER rocks_compute_points BEFORE INSERT OR UPDATE ON public.rocks
FOR EACH ROW EXECUTE FUNCTION public.rocks_compute_points();

UPDATE public.rocks SET points = public.tier_points(difficulty);

CREATE OR REPLACE FUNCTION public.finds_award_points()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  SELECT points INTO NEW.points_awarded FROM public.rocks WHERE id = NEW.rock_id;
  NEW.points_awarded := COALESCE(NEW.points_awarded, 150);
  RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS finds_award_points ON public.finds;
CREATE TRIGGER finds_award_points BEFORE INSERT ON public.finds
FOR EACH ROW EXECUTE FUNCTION public.finds_award_points();

CREATE TABLE public.rock_ratings (
  rock_id uuid NOT NULL REFERENCES public.rocks(id) ON DELETE CASCADE,
  user_id uuid NOT NULL,
  stars smallint NOT NULL CHECK (stars BETWEEN 1 AND 5),
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (rock_id, user_id)
);
GRANT SELECT, INSERT, UPDATE ON public.rock_ratings TO authenticated;
GRANT ALL ON public.rock_ratings TO service_role;
ALTER TABLE public.rock_ratings ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Ratings readable by players" ON public.rock_ratings FOR SELECT TO authenticated USING (true);
CREATE POLICY "Finders rate rocks" ON public.rock_ratings FOR INSERT TO authenticated
  WITH CHECK (auth.uid() = user_id AND EXISTS (SELECT 1 FROM public.finds f WHERE f.rock_id = rock_ratings.rock_id AND f.user_id = auth.uid()));
CREATE POLICY "Update own rating" ON public.rock_ratings FOR UPDATE TO authenticated
  USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

CREATE OR REPLACE FUNCTION public.rock_ratings_recalc()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  UPDATE public.rocks r SET
    rating_avg = s.avg, rating_count = s.cnt
  FROM (SELECT AVG(stars)::numeric(3,2) avg, COUNT(*)::int cnt FROM public.rock_ratings WHERE rock_id = NEW.rock_id) s
  WHERE r.id = NEW.rock_id;
  RETURN NEW;
END $$;

CREATE TRIGGER rock_ratings_recalc AFTER INSERT OR UPDATE ON public.rock_ratings
FOR EACH ROW EXECUTE FUNCTION public.rock_ratings_recalc();;

-- ============================================================
-- drizzle/migrations/0001_ai_points_feedback.sql
-- ============================================================
ALTER TABLE public.rocks ADD COLUMN IF NOT EXISTS ai_points integer, ADD COLUMN IF NOT EXISTS ai_reason text, ADD COLUMN IF NOT EXISTS sentiment_avg numeric(4,2);
ALTER TABLE public.rock_ratings ADD COLUMN IF NOT EXISTS feedback text, ADD COLUMN IF NOT EXISTS sentiment numeric(3,2);

DO $$ DECLARE c text; BEGIN
  FOR c IN SELECT conname FROM pg_constraint WHERE conrelid='public.rock_ratings'::regclass AND contype='c' LOOP
    EXECUTE format('ALTER TABLE public.rock_ratings DROP CONSTRAINT %I', c);
  END LOOP;
END $$;
ALTER TABLE public.rock_ratings ADD CONSTRAINT rock_ratings_stars_range CHECK (stars BETWEEN 0 AND 5);
ALTER TABLE public.rock_ratings ADD CONSTRAINT rock_ratings_feedback_len CHECK (feedback IS NULL OR char_length(feedback) <= 500);

CREATE OR REPLACE FUNCTION public.rocks_compute_points() RETURNS trigger LANGUAGE plpgsql SET search_path = public AS $$
DECLARE base numeric; f numeric;
BEGIN
  -- only the server (service role) may set the AI score
  IF auth.role() IS DISTINCT FROM 'service_role' THEN
    IF TG_OP = 'INSERT' THEN NEW.ai_points := NULL; NEW.ai_reason := NULL;
    ELSE NEW.ai_points := OLD.ai_points; NEW.ai_reason := OLD.ai_reason; END IF;
  END IF;
  IF NEW.points_override IS NOT NULL THEN
    NEW.points := NEW.points_override; RETURN NEW;
  END IF;
  base := COALESCE(NEW.ai_points, LEAST(public.tier_points(NEW.difficulty), 650) / 3.0);
  IF NEW.rating_count >= 3 AND NEW.rating_avg IS NOT NULL THEN
    f := power(2, ((NEW.rating_avg - 2.5) / 2.5) + 0.5 * COALESCE(NEW.sentiment_avg, 0));
    base := base * f;
  END IF;
  NEW.points := GREATEST(50, LEAST(2000, (round(base / 10) * 10)::int));
  RETURN NEW;
END $$;

CREATE OR REPLACE FUNCTION public.rock_ratings_guard() RETURNS trigger LANGUAGE plpgsql SET search_path = public AS $$
BEGIN
  IF auth.role() IS DISTINCT FROM 'service_role' THEN
    IF TG_OP = 'INSERT' THEN NEW.sentiment := NULL; ELSE NEW.sentiment := OLD.sentiment; END IF;
  END IF;
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS rock_ratings_guard ON public.rock_ratings;
CREATE TRIGGER rock_ratings_guard BEFORE INSERT OR UPDATE ON public.rock_ratings FOR EACH ROW EXECUTE FUNCTION public.rock_ratings_guard();

CREATE OR REPLACE FUNCTION public.rock_ratings_recalc() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  UPDATE public.rocks r SET rating_avg = s.avg, rating_count = s.cnt, sentiment_avg = s.sent
  FROM (SELECT AVG(stars)::numeric(3,2) avg, COUNT(*)::int cnt, AVG(sentiment)::numeric(4,2) sent
        FROM public.rock_ratings WHERE rock_id = NEW.rock_id) s
  WHERE r.id = NEW.rock_id;
  RETURN NEW;
END $$;

UPDATE public.rocks SET points = points;;

-- ============================================================
-- drizzle/migrations/0002_profiles_live_location.sql
-- ============================================================
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS latitude double precision, ADD COLUMN IF NOT EXISTS longitude double precision, ADD COLUMN IF NOT EXISTS updated_at timestamptz;;

-- ============================================================
-- drizzle/migrations/0003_friend_requests.sql
-- ============================================================
ALTER TABLE public.friendships ADD COLUMN IF NOT EXISTS status text NOT NULL DEFAULT 'accepted';
ALTER TABLE public.friendships ALTER COLUMN status SET DEFAULT 'pending';
GRANT UPDATE ON public.friendships TO authenticated;
DROP POLICY IF EXISTS friendships_insert_own ON public.friendships;
CREATE POLICY friendships_insert_own ON public.friendships FOR INSERT TO authenticated WITH CHECK (user_id = auth.uid() AND status = 'pending' AND friend_id <> auth.uid());
CREATE POLICY friendships_accept_received ON public.friendships FOR UPDATE TO authenticated USING (friend_id = auth.uid()) WITH CHECK (friend_id = auth.uid() AND status = 'accepted');
DROP POLICY IF EXISTS friendships_delete_own ON public.friendships;
CREATE POLICY friendships_delete_own ON public.friendships FOR DELETE TO authenticated USING (user_id = auth.uid() OR friend_id = auth.uid());;

-- ============================================================
-- supabase/migrations/20261015090000_regole_lato_server.sql
-- ============================================================
-- Regole di gioco controllate dal server (non più solo dall'app).
--
-- Dopo questa migrazione:
--  * ritrovamenti, nuovi sassi e spostamenti si scrivono SOLO dal server (service role),
--    che controlla distanza, foto (AI) e permessi: src/lib/game.functions.ts;
--  * gli utenti non possono più modificare sassi altrui né i campi "di gioco" del proprio
--    profilo (punti, ban, serie);
--  * la posizione dal vivo sta in player_locations ed è leggibile solo dagli amici.
--
-- Va applicata insieme alla versione dell'app che la usa: la versione precedente (Lovable)
-- non riuscirebbe più a registrare ritrovamenti o sassi.

-- ---------------------------------------------------------------------------
-- 1. Ritrovamenti: solo dal server
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "finds_insert_own" ON public.finds;
DROP POLICY IF EXISTS "finds_delete_own" ON public.finds;
REVOKE INSERT, UPDATE, DELETE ON public.finds FROM authenticated;

-- Le coordinate esatte di dove un ragazzo ha trovato un sasso erano leggibili da tutti:
-- non servono al gioco (la città basta per i badge), quindi non le teniamo.
UPDATE public.finds SET lat = NULL, lng = NULL WHERE lat IS NOT NULL OR lng IS NOT NULL;

-- ---------------------------------------------------------------------------
-- 2-3. Sassi: creazione e spostamento solo dal server, modifiche solo admin
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "rocks_insert_own" ON public.rocks;
DROP POLICY IF EXISTS "rocks_update_authenticated" ON public.rocks;
REVOKE INSERT ON public.rocks FROM authenticated;

-- Il pannello admin modifica i sassi con il proprio account (punti manuali, cestino, posizione).
DROP POLICY IF EXISTS rocks_update_admin ON public.rocks;
CREATE POLICY rocks_update_admin ON public.rocks FOR UPDATE TO authenticated
  USING (public.has_role(auth.uid(), 'admin'))
  WITH CHECK (public.has_role(auth.uid(), 'admin'));

-- ---------------------------------------------------------------------------
-- 4. Profilo: campi di gioco protetti
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.profiles_guard()
RETURNS trigger LANGUAGE plpgsql SET search_path = public AS $$
DECLARE
  -- senza JWT (auth.role() nullo) è un accesso diretto al database, es. SQL editor della dashboard
  trusted boolean := coalesce(auth.role(), 'service_role') = 'service_role'
    OR coalesce(public.has_role(auth.uid(), 'admin'), false);
  streak_call boolean := coalesce(current_setting('ciaorock.touch_streak', true), '') = 'on';
BEGIN
  -- la posizione dal vivo ora sta in player_locations
  NEW.latitude := NULL;
  NEW.longitude := NULL;

  IF trusted THEN
    RETURN NEW;
  END IF;

  IF TG_OP = 'INSERT' THEN
    NEW.points_adjust := 0;
    NEW.banned := false;
    NEW.streak_current := 1;
    NEW.streak_best := 1;
    NEW.last_login_date := NULL;
    RETURN NEW;
  END IF;

  NEW.points_adjust := OLD.points_adjust;
  NEW.banned := OLD.banned;
  NEW.created_at := OLD.created_at;
  IF NOT streak_call THEN
    NEW.streak_current := OLD.streak_current;
    NEW.streak_best := OLD.streak_best;
    NEW.last_login_date := OLD.last_login_date;
  END IF;
  RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS profiles_guard ON public.profiles;
CREATE TRIGGER profiles_guard BEFORE INSERT OR UPDATE ON public.profiles
FOR EACH ROW EXECUTE FUNCTION public.profiles_guard();

-- Serie di giorni consecutivi: calcolata dal database con l'ora italiana, non dal telefono.
CREATE OR REPLACE FUNCTION public.touch_streak()
RETURNS TABLE (streak_current integer, streak_best integer, last_login_date date)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  today date := (now() AT TIME ZONE 'Europe/Rome')::date;
  p public.profiles%ROWTYPE;
  cur integer;
BEGIN
  SELECT * INTO p FROM public.profiles WHERE id = auth.uid();
  IF NOT FOUND THEN
    RETURN;
  END IF;
  IF p.last_login_date IS DISTINCT FROM today THEN
    cur := CASE WHEN p.last_login_date = today - 1 THEN p.streak_current + 1 ELSE 1 END;
    PERFORM set_config('ciaorock.touch_streak', 'on', true);
    UPDATE public.profiles
      SET streak_current = cur,
          streak_best = GREATEST(p.streak_best, cur),
          last_login_date = today
      WHERE id = p.id
      RETURNING profiles.streak_current, profiles.streak_best, profiles.last_login_date
      INTO p.streak_current, p.streak_best, p.last_login_date;
    PERFORM set_config('ciaorock.touch_streak', 'off', true);
  END IF;
  RETURN QUERY SELECT p.streak_current, p.streak_best, p.last_login_date;
END $$;

REVOKE EXECUTE ON FUNCTION public.touch_streak() FROM anon, public;
GRANT EXECUTE ON FUNCTION public.touch_streak() TO authenticated;

-- ---------------------------------------------------------------------------
-- 5. Posizione dal vivo: visibile solo agli amici
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.are_friends(_a uuid, _b uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.friendships
    WHERE status = 'accepted'
      AND ((user_id = _a AND friend_id = _b) OR (user_id = _b AND friend_id = _a))
  )
$$;
REVOKE EXECUTE ON FUNCTION public.are_friends(uuid, uuid) FROM anon, public;
GRANT EXECUTE ON FUNCTION public.are_friends(uuid, uuid) TO authenticated, service_role;

CREATE TABLE IF NOT EXISTS public.player_locations (
  user_id uuid PRIMARY KEY DEFAULT auth.uid() REFERENCES public.profiles(id) ON DELETE CASCADE,
  lat double precision NOT NULL CHECK (lat BETWEEN -90 AND 90),
  lng double precision NOT NULL CHECK (lng BETWEEN -180 AND 180),
  updated_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.player_locations TO authenticated;
GRANT ALL ON public.player_locations TO service_role;
ALTER TABLE public.player_locations ENABLE ROW LEVEL SECURITY;

CREATE POLICY player_locations_select_friends ON public.player_locations FOR SELECT TO authenticated
  USING (user_id = auth.uid() OR public.are_friends(auth.uid(), user_id));
CREATE POLICY player_locations_insert_own ON public.player_locations FOR INSERT TO authenticated
  WITH CHECK (user_id = auth.uid());
CREATE POLICY player_locations_update_own ON public.player_locations FOR UPDATE TO authenticated
  USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());
CREATE POLICY player_locations_delete_own ON public.player_locations FOR DELETE TO authenticated
  USING (user_id = auth.uid());

CREATE OR REPLACE FUNCTION public.player_locations_touch()
RETURNS trigger LANGUAGE plpgsql SET search_path = public AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS player_locations_touch ON public.player_locations;
CREATE TRIGGER player_locations_touch BEFORE INSERT OR UPDATE ON public.player_locations
FOR EACH ROW EXECUTE FUNCTION public.player_locations_touch();

-- Le vecchie coordinate sul profilo erano pubbliche: le cancelliamo (il trigger sopra le
-- tiene vuote anche in futuro). Le colonne restano solo per compatibilità e si possono
-- eliminare quando la vecchia app non è più in uso.
UPDATE public.profiles SET latitude = NULL, longitude = NULL
  WHERE latitude IS NOT NULL OR longitude IS NOT NULL;
;

-- ============================================================
-- supabase/migrations/20261016090000_importazione.sql
-- ============================================================
-- Importazione dei dati dalla vecchia app (pagina /setup, src/lib/setup.functions.ts).

-- Durante l'importazione i ritrovamenti mantengono i punti assegnati all'epoca,
-- invece di ricalcolarli con i punti attuali del sasso.
CREATE OR REPLACE FUNCTION public.finds_award_points()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF coalesce(current_setting('ciaorock.importing', true), '') = 'on' THEN
    RETURN NEW;
  END IF;
  SELECT points INTO NEW.points_awarded FROM public.rocks WHERE id = NEW.rock_id;
  NEW.points_awarded := COALESCE(NEW.points_awarded, 150);
  RETURN NEW;
END $$;

-- Inserisce righe esportate (JSON) mantenendo ID e valori originali. Solo service role.
-- Le colonne usate sono quelle presenti sia nei dati sia nella tabella; le righe già presenti
-- vengono saltate, quindi l'importazione si può ripetere senza duplicati.
CREATE OR REPLACE FUNCTION public.admin_import(_table text, _rows jsonb)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  cols text;
  n integer;
BEGIN
  IF coalesce(auth.role(), '') <> 'service_role' THEN
    RAISE EXCEPTION 'admin_import: riservato al server';
  END IF;
  IF _table NOT IN ('profiles', 'rocks', 'finds', 'rock_ratings', 'double_days', 'announcements', 'user_roles') THEN
    RAISE EXCEPTION 'admin_import: tabella non ammessa (%)', _table;
  END IF;
  IF jsonb_typeof(_rows) <> 'array' OR jsonb_array_length(_rows) = 0 THEN
    RETURN 0;
  END IF;

  SELECT string_agg(quote_ident(c.column_name), ', ' ORDER BY c.ordinal_position) INTO cols
  FROM information_schema.columns c
  WHERE c.table_schema = 'public' AND c.table_name = _table
    AND c.column_name IN (SELECT jsonb_object_keys(_rows -> 0));

  PERFORM set_config('ciaorock.importing', 'on', true);
  EXECUTE format(
    'INSERT INTO public.%1$I (%2$s) SELECT %2$s FROM jsonb_populate_recordset(NULL::public.%1$I, $1) ON CONFLICT DO NOTHING',
    _table, cols
  ) USING _rows;
  GET DIAGNOSTICS n = ROW_COUNT;
  -- come per i nuovi ritrovamenti, non teniamo le coordinate esatte di dove sono stati trovati
  IF _table = 'finds' THEN
    UPDATE public.finds SET lat = NULL, lng = NULL WHERE lat IS NOT NULL OR lng IS NOT NULL;
  END IF;
  PERFORM set_config('ciaorock.importing', 'off', true);
  RETURN n;
END $$;

REVOKE EXECUTE ON FUNCTION public.admin_import(text, jsonb) FROM public, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_import(text, jsonb) TO service_role;
;

-- ============================================================
-- supabase/migrations/20261018090000_negozio_coop.sql
-- ============================================================
-- Nuove meccaniche: bonus creatore, bonus giornaliero, negozio con targhette, profilo con foto,
-- missioni co-op tra amici. Tutti i punti "extra" passano dal registro points_ledger, scritto
-- solo dal database; classifica e saldo vengono calcolati qui, non nel browser.

-- ---------------------------------------------------------------------------
-- Registro dei punti bonus
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.points_ledger (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  amount integer NOT NULL,
  reason text NOT NULL CHECK (reason IN ('daily', 'creator', 'coop')),
  ref text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, reason, ref)
);
CREATE INDEX IF NOT EXISTS points_ledger_user_idx ON public.points_ledger (user_id);
GRANT SELECT ON public.points_ledger TO authenticated;
GRANT ALL ON public.points_ledger TO service_role;
ALTER TABLE public.points_ledger ENABLE ROW LEVEL SECURITY;
CREATE POLICY points_ledger_select_own ON public.points_ledger FOR SELECT TO authenticated
  USING (user_id = auth.uid());

-- Moltiplicatore della giornata speciale (giorno in UTC, come la vecchia classifica).
CREATE OR REPLACE FUNCTION public.day_multiplier(_at timestamptz)
RETURNS integer LANGUAGE sql STABLE SET search_path = public AS $$
  SELECT coalesce((SELECT multiplier FROM public.double_days WHERE day = (_at AT TIME ZONE 'UTC')::date), 1)
$$;

-- ---------------------------------------------------------------------------
-- 1. Bonus creatore: metà dei punti a ogni ritrovamento del proprio sasso da parte di altri
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.finds_creator_bonus()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  creator uuid;
BEGIN
  IF coalesce(current_setting('ciaorock.importing', true), '') = 'on' THEN
    RETURN NEW;
  END IF;
  SELECT creator_id INTO creator FROM public.rocks WHERE id = NEW.rock_id;
  IF creator IS NOT NULL AND creator <> NEW.user_id THEN
    INSERT INTO public.points_ledger (user_id, amount, reason, ref, created_at)
    VALUES (creator,
            round(coalesce(NEW.points_awarded, 10) * public.day_multiplier(NEW.found_at) * 0.5),
            'creator', NEW.id::text, NEW.found_at)
    ON CONFLICT DO NOTHING;
  END IF;
  RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS finds_creator_bonus ON public.finds;
CREATE TRIGGER finds_creator_bonus AFTER INSERT ON public.finds
FOR EACH ROW EXECUTE FUNCTION public.finds_creator_bonus();

-- Bonus anche per i ritrovamenti già avvenuti (si può rieseguire: niente doppioni).
CREATE OR REPLACE FUNCTION public.backfill_creator_bonus()
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE n integer;
BEGIN
  INSERT INTO public.points_ledger (user_id, amount, reason, ref, created_at)
  SELECT r.creator_id,
         round(coalesce(f.points_awarded, 10) * public.day_multiplier(f.found_at) * 0.5),
         'creator', f.id::text, f.found_at
  FROM public.finds f
  JOIN public.rocks r ON r.id = f.rock_id
  JOIN public.profiles p ON p.id = r.creator_id
  WHERE r.creator_id <> f.user_id
  ON CONFLICT DO NOTHING;
  GET DIAGNOSTICS n = ROW_COUNT;
  RETURN n;
END $$;
REVOKE EXECUTE ON FUNCTION public.backfill_creator_bonus() FROM public, anon, authenticated;
SELECT public.backfill_creator_bonus();

-- ---------------------------------------------------------------------------
-- Punti guadagnati, spesi e classifica
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.user_points(_uid uuid)
RETURNS integer LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT greatest(0, (
      coalesce((SELECT sum(coalesce(points_awarded, 10) * public.day_multiplier(found_at))
                FROM public.finds WHERE user_id = _uid), 0)
    + coalesce((SELECT sum(15 * public.day_multiplier(created_at))
                FROM public.rocks WHERE creator_id = _uid), 0)
    + coalesce((SELECT sum(amount) FROM public.points_ledger WHERE user_id = _uid AND amount > 0), 0)
    + coalesce((SELECT points_adjust FROM public.profiles WHERE id = _uid), 0)
  ))::integer
$$;
REVOKE EXECUTE ON FUNCTION public.user_points(uuid) FROM public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 2. Negozio: targhette dorate
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.shop_items (
  id text PRIMARY KEY,
  kind text NOT NULL DEFAULT 'plate' CHECK (kind IN ('plate')),
  label text NOT NULL,
  description text NOT NULL DEFAULT '',
  price integer NOT NULL CHECK (price >= 0),
  style text NOT NULL DEFAULT 'gold',
  sort integer NOT NULL DEFAULT 0,
  active boolean NOT NULL DEFAULT true
);
GRANT SELECT ON public.shop_items TO authenticated;
GRANT ALL ON public.shop_items TO service_role;
ALTER TABLE public.shop_items ENABLE ROW LEVEL SECURITY;
CREATE POLICY shop_items_select ON public.shop_items FOR SELECT TO authenticated USING (true);

INSERT INTO public.shop_items (id, label, description, price, style, sort) VALUES
  ('esploratore', 'Esploratore', 'Per chi non si ferma mai', 300, 'gold', 10),
  ('cacciatore', 'Cacciatore di sassi', 'Nessun nascondiglio ti sfugge', 750, 'gold', 20),
  ('artista', 'Artista della pietra', 'I tuoi sassi sono opere d''arte', 1200, 'gold', 30),
  ('leggenda', 'Leggenda di Ciao Rock', 'Il gotha dei cercatori', 3000, 'gold-shine', 40),
  ('re-dei-sassi', 'Re dei sassi', 'Solo per i più grandi', 6000, 'gold-shine', 50)
ON CONFLICT (id) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.purchases (
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  item_id text NOT NULL REFERENCES public.shop_items(id),
  price integer NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, item_id)
);
GRANT SELECT ON public.purchases TO authenticated;
GRANT ALL ON public.purchases TO service_role;
ALTER TABLE public.purchases ENABLE ROW LEVEL SECURITY;
CREATE POLICY purchases_select_own ON public.purchases FOR SELECT TO authenticated
  USING (user_id = auth.uid());

-- Profilo: foto, targhetta indossata, biografia di massimo 500 caratteri
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS avatar_url text,
  ADD COLUMN IF NOT EXISTS plate_id text REFERENCES public.shop_items(id);
UPDATE public.profiles SET bio = left(bio, 500) WHERE char_length(bio) > 500;
ALTER TABLE public.profiles DROP CONSTRAINT IF EXISTS profiles_bio_len;
ALTER TABLE public.profiles ADD CONSTRAINT profiles_bio_len CHECK (char_length(bio) <= 500);

CREATE OR REPLACE FUNCTION public.my_wallet()
RETURNS TABLE (earned integer, spent integer, balance integer)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  WITH e AS (SELECT public.user_points(auth.uid()) AS v),
       s AS (SELECT coalesce(sum(price), 0)::integer AS v FROM public.purchases WHERE user_id = auth.uid())
  SELECT e.v, s.v, greatest(0, e.v - s.v) FROM e, s
$$;

CREATE OR REPLACE FUNCTION public.buy_item(_item text)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  item public.shop_items%ROWTYPE;
  saldo integer;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Accedi per usare il negozio.'; END IF;
  -- un acquisto alla volta per giocatore
  PERFORM 1 FROM public.profiles WHERE id = auth.uid() FOR UPDATE;
  SELECT * INTO item FROM public.shop_items WHERE id = _item AND active;
  IF NOT FOUND THEN RAISE EXCEPTION 'Articolo non disponibile.'; END IF;
  IF EXISTS (SELECT 1 FROM public.purchases WHERE user_id = auth.uid() AND item_id = _item) THEN
    RAISE EXCEPTION 'Ce l''hai già.';
  END IF;
  SELECT balance INTO saldo FROM public.my_wallet();
  IF saldo < item.price THEN
    RAISE EXCEPTION 'Saldo insufficiente: ti servono % punti, ne hai %.', item.price, saldo;
  END IF;
  INSERT INTO public.purchases (user_id, item_id, price) VALUES (auth.uid(), _item, item.price);
  RETURN saldo - item.price;
END $$;

CREATE OR REPLACE FUNCTION public.equip_plate(_item text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Accedi per scegliere la targhetta.'; END IF;
  IF _item IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.purchases WHERE user_id = auth.uid() AND item_id = _item
  ) THEN
    RAISE EXCEPTION 'Prima devi comprare questa targhetta.';
  END IF;
  PERFORM set_config('ciaorock.equip', 'on', true);
  UPDATE public.profiles SET plate_id = _item WHERE id = auth.uid();
  PERFORM set_config('ciaorock.equip', 'off', true);
END $$;

-- Protezione del profilo: ai campi già protetti si aggiungono foto e targhetta; la bio viene
-- ripulita da tag HTML e caratteri di controllo.
CREATE OR REPLACE FUNCTION public.profiles_guard()
RETURNS trigger LANGUAGE plpgsql SET search_path = public AS $$
DECLARE
  -- senza JWT (auth.role() nullo) è un accesso diretto al database, es. SQL editor della dashboard
  trusted boolean := coalesce(auth.role(), 'service_role') = 'service_role'
    OR coalesce(public.has_role(auth.uid(), 'admin'), false);
  streak_call boolean := coalesce(current_setting('ciaorock.touch_streak', true), '') = 'on';
  equip_call boolean := coalesce(current_setting('ciaorock.equip', true), '') = 'on';
BEGIN
  NEW.latitude := NULL;
  NEW.longitude := NULL;
  NEW.bio := left(
    regexp_replace(regexp_replace(coalesce(NEW.bio, ''), '<[^>]*>', '', 'g'),
                   '[\x01-\x08\x0B\x0C\x0E-\x1F\x7F]', '', 'g'),
    500);

  IF trusted THEN
    RETURN NEW;
  END IF;

  IF TG_OP = 'INSERT' THEN
    NEW.points_adjust := 0;
    NEW.banned := false;
    NEW.streak_current := 1;
    NEW.streak_best := 1;
    NEW.last_login_date := NULL;
    NEW.avatar_url := NULL;
    NEW.plate_id := NULL;
    RETURN NEW;
  END IF;

  NEW.points_adjust := OLD.points_adjust;
  NEW.banned := OLD.banned;
  NEW.created_at := OLD.created_at;
  NEW.avatar_url := OLD.avatar_url;
  IF NOT equip_call THEN
    NEW.plate_id := OLD.plate_id;
  END IF;
  IF NOT streak_call THEN
    NEW.streak_current := OLD.streak_current;
    NEW.streak_best := OLD.streak_best;
    NEW.last_login_date := OLD.last_login_date;
  END IF;
  RETURN NEW;
END $$;

-- ---------------------------------------------------------------------------
-- Bonus giornaliero: 15 punti al primo accesso di ogni giorno (ora italiana)
-- ---------------------------------------------------------------------------
DROP FUNCTION IF EXISTS public.touch_streak();
CREATE FUNCTION public.touch_streak()
RETURNS TABLE (streak_current integer, streak_best integer, last_login_date date, daily_bonus integer)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  today date := (now() AT TIME ZONE 'Europe/Rome')::date;
  p public.profiles%ROWTYPE;
  cur integer;
  bonus integer := 0;
BEGIN
  SELECT * INTO p FROM public.profiles WHERE id = auth.uid();
  IF NOT FOUND THEN
    RETURN;
  END IF;
  IF p.last_login_date IS DISTINCT FROM today THEN
    cur := CASE WHEN p.last_login_date = today - 1 THEN p.streak_current + 1 ELSE 1 END;
    PERFORM set_config('ciaorock.touch_streak', 'on', true);
    UPDATE public.profiles
      SET streak_current = cur,
          streak_best = GREATEST(p.streak_best, cur),
          last_login_date = today
      WHERE id = p.id
      RETURNING profiles.streak_current, profiles.streak_best, profiles.last_login_date
      INTO p.streak_current, p.streak_best, p.last_login_date;
    PERFORM set_config('ciaorock.touch_streak', 'off', true);
  END IF;
  INSERT INTO public.points_ledger (user_id, amount, reason, ref)
  VALUES (p.id, 15, 'daily', today::text)
  ON CONFLICT DO NOTHING;
  GET DIAGNOSTICS cur = ROW_COUNT;
  IF cur > 0 THEN bonus := 15; END IF;
  RETURN QUERY SELECT p.streak_current, p.streak_best, p.last_login_date, bonus;
END $$;
REVOKE EXECUTE ON FUNCTION public.touch_streak() FROM anon, public;
GRANT EXECUTE ON FUNCTION public.touch_streak() TO authenticated;

-- ---------------------------------------------------------------------------
-- 3. Missioni co-op: stesso sasso, 30 minuti, punti ×2
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.coop_missions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  creator_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  partner_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  rock_id uuid NOT NULL REFERENCES public.rocks(id) ON DELETE CASCADE,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'active', 'success', 'failed', 'declined', 'cancelled')),
  created_at timestamptz NOT NULL DEFAULT now(),
  accepted_at timestamptz,
  expires_at timestamptz NOT NULL,
  completed_at timestamptz,
  creator_found_at timestamptz,
  partner_found_at timestamptz,
  creator_bonus integer,
  partner_bonus integer,
  CHECK (creator_id <> partner_id)
);
CREATE INDEX IF NOT EXISTS coop_missions_creator_idx ON public.coop_missions (creator_id, status);
CREATE INDEX IF NOT EXISTS coop_missions_partner_idx ON public.coop_missions (partner_id, status);
GRANT SELECT ON public.coop_missions TO authenticated;
GRANT ALL ON public.coop_missions TO service_role;
ALTER TABLE public.coop_missions ENABLE ROW LEVEL SECURITY;
CREATE POLICY coop_missions_select_own ON public.coop_missions FOR SELECT TO authenticated
  USING (creator_id = auth.uid() OR partner_id = auth.uid());
ALTER PUBLICATION supabase_realtime ADD TABLE public.coop_missions;

-- Inviti non accettati entro 10 minuti e missioni oltre i 30 minuti si chiudono da sole.
CREATE OR REPLACE FUNCTION public.coop_expire()
RETURNS void LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  UPDATE public.coop_missions SET status = 'cancelled', completed_at = now()
   WHERE status = 'pending' AND expires_at < now();
  UPDATE public.coop_missions SET status = 'failed', completed_at = now()
   WHERE status = 'active' AND expires_at < now();
$$;

CREATE OR REPLACE FUNCTION public.coop_invite(_partner uuid, _rock uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  me uuid := auth.uid();
  rock_creator uuid;
  mission uuid;
BEGIN
  IF me IS NULL THEN RAISE EXCEPTION 'Accedi per giocare.'; END IF;
  PERFORM public.coop_expire();
  IF NOT public.are_friends(me, _partner) THEN
    RAISE EXCEPTION 'Puoi sfidare solo i tuoi amici.';
  END IF;
  SELECT creator_id INTO rock_creator FROM public.rocks WHERE id = _rock AND deleted_at IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'Questo sasso non esiste più.'; END IF;
  IF rock_creator IN (me, _partner) THEN
    RAISE EXCEPTION 'Scegli un sasso che non è stato creato da nessuno di voi due.';
  END IF;
  IF EXISTS (SELECT 1 FROM public.finds WHERE rock_id = _rock AND user_id IN (me, _partner)) THEN
    RAISE EXCEPTION 'Scegli un sasso che nessuno di voi due ha già trovato.';
  END IF;
  IF EXISTS (SELECT 1 FROM public.coop_missions
             WHERE status IN ('pending', 'active')
               AND (creator_id IN (me, _partner) OR partner_id IN (me, _partner))) THEN
    RAISE EXCEPTION 'Tu o il tuo amico avete già una missione in corso.';
  END IF;
  INSERT INTO public.coop_missions (creator_id, partner_id, rock_id, expires_at)
  VALUES (me, _partner, _rock, now() + interval '10 minutes')
  RETURNING id INTO mission;
  RETURN mission;
END $$;

CREATE OR REPLACE FUNCTION public.coop_respond(_mission uuid, _accept boolean)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  m public.coop_missions%ROWTYPE;
BEGIN
  PERFORM public.coop_expire();
  SELECT * INTO m FROM public.coop_missions WHERE id = _mission FOR UPDATE;
  IF NOT FOUND OR m.partner_id <> auth.uid() THEN RAISE EXCEPTION 'Invito non trovato.'; END IF;
  IF m.status <> 'pending' THEN RAISE EXCEPTION 'L''invito è scaduto o è già stato gestito.'; END IF;
  IF _accept AND EXISTS (
    SELECT 1 FROM public.finds WHERE rock_id = m.rock_id AND user_id IN (m.creator_id, m.partner_id)
  ) THEN
    -- (niente RAISE: annullerebbe anche questo aggiornamento)
    UPDATE public.coop_missions SET status = 'cancelled', completed_at = now() WHERE id = _mission;
    RETURN 'already_found';
  END IF;
  IF _accept THEN
    UPDATE public.coop_missions
       SET status = 'active', accepted_at = now(), expires_at = now() + interval '30 minutes'
     WHERE id = _mission;
    RETURN 'active';
  END IF;
  UPDATE public.coop_missions SET status = 'declined', completed_at = now() WHERE id = _mission;
  RETURN 'declined';
END $$;

CREATE OR REPLACE FUNCTION public.coop_cancel(_mission uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  UPDATE public.coop_missions SET status = 'cancelled', completed_at = now()
   WHERE id = _mission AND status IN ('pending', 'active')
     AND (creator_id = auth.uid() OR partner_id = auth.uid());
END $$;

-- Punti dei ritrovamenti di un giocatore tra due istanti (giornate speciali comprese).
CREATE OR REPLACE FUNCTION public.find_points_between(_uid uuid, _from timestamptz, _to timestamptz)
RETURNS integer LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT coalesce(sum(coalesce(points_awarded, 10) * public.day_multiplier(found_at)), 0)::integer
  FROM public.finds WHERE user_id = _uid AND found_at BETWEEN _from AND _to
$$;

-- A ogni ritrovamento: se fa parte di una missione attiva lo segniamo; quando entrambi hanno
-- trovato il sasso in tempo, i punti dei ritrovamenti fatti durante la missione raddoppiano.
CREATE OR REPLACE FUNCTION public.finds_coop()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  m public.coop_missions%ROWTYPE;
  b1 integer;
  b2 integer;
BEGIN
  IF coalesce(current_setting('ciaorock.importing', true), '') = 'on' THEN
    RETURN NEW;
  END IF;
  PERFORM public.coop_expire();
  FOR m IN
    SELECT * FROM public.coop_missions
     WHERE status = 'active' AND rock_id = NEW.rock_id AND now() <= expires_at
       AND (creator_id = NEW.user_id OR partner_id = NEW.user_id)
     FOR UPDATE
  LOOP
    IF NEW.user_id = m.creator_id THEN
      m.creator_found_at := NEW.found_at;
    ELSE
      m.partner_found_at := NEW.found_at;
    END IF;
    IF m.creator_found_at IS NOT NULL AND m.partner_found_at IS NOT NULL THEN
      b1 := public.find_points_between(m.creator_id, m.accepted_at, now());
      b2 := public.find_points_between(m.partner_id, m.accepted_at, now());
      INSERT INTO public.points_ledger (user_id, amount, reason, ref)
      VALUES (m.creator_id, b1, 'coop', m.id::text), (m.partner_id, b2, 'coop', m.id::text)
      ON CONFLICT DO NOTHING;
      UPDATE public.coop_missions
         SET creator_found_at = m.creator_found_at, partner_found_at = m.partner_found_at,
             status = 'success', completed_at = now(), creator_bonus = b1, partner_bonus = b2
       WHERE id = m.id;
    ELSE
      UPDATE public.coop_missions
         SET creator_found_at = m.creator_found_at, partner_found_at = m.partner_found_at
       WHERE id = m.id;
    END IF;
  END LOOP;
  RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS finds_coop ON public.finds;
CREATE TRIGGER finds_coop AFTER INSERT ON public.finds
FOR EACH ROW EXECUTE FUNCTION public.finds_coop();

-- ---------------------------------------------------------------------------
-- Classifica calcolata dal database
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.leaderboard()
RETURNS TABLE (
  id uuid, nickname text, found integer, created integer, streak_best integer, points integer,
  avatar_url text, plate_label text, plate_style text
)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  WITH f AS (
    SELECT user_id, count(*)::integer AS n,
           sum(coalesce(points_awarded, 10) * public.day_multiplier(found_at)) AS pts
    FROM public.finds GROUP BY user_id
  ), c AS (
    SELECT creator_id AS user_id, count(*)::integer AS n,
           sum(15 * public.day_multiplier(created_at)) AS pts
    FROM public.rocks GROUP BY creator_id
  ), l AS (
    SELECT user_id, sum(amount) AS pts FROM public.points_ledger WHERE amount > 0 GROUP BY user_id
  )
  SELECT p.id, p.nickname, coalesce(f.n, 0), coalesce(c.n, 0), p.streak_best,
         greatest(0, coalesce(f.pts, 0) + coalesce(c.pts, 0) + coalesce(l.pts, 0)
                     + coalesce(p.points_adjust, 0))::integer,
         p.avatar_url, s.label, s.style
  FROM public.profiles p
  LEFT JOIN f ON f.user_id = p.id
  LEFT JOIN c ON c.user_id = p.id
  LEFT JOIN l ON l.user_id = p.id
  LEFT JOIN public.shop_items s ON s.id = p.plate_id
  WHERE NOT p.banned
$$;

DO $$
DECLARE fn text;
BEGIN
  FOREACH fn IN ARRAY ARRAY[
    'public.leaderboard()', 'public.my_wallet()', 'public.buy_item(text)',
    'public.equip_plate(text)', 'public.coop_invite(uuid, uuid)',
    'public.coop_respond(uuid, boolean)', 'public.coop_cancel(uuid)'
  ] LOOP
    EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM public, anon', fn);
    EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated, service_role', fn);
  END LOOP;
  FOREACH fn IN ARRAY ARRAY[
    'public.coop_expire()', 'public.find_points_between(uuid, timestamptz, timestamptz)',
    'public.day_multiplier(timestamptz)'
  ] LOOP
    EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM public, anon, authenticated', fn);
  END LOOP;
END $$;

-- ---------------------------------------------------------------------------
-- Foto profilo: bucket pubblico in lettura; le scrive solo il server (dopo il controllo AI)
-- ---------------------------------------------------------------------------
DO $$
BEGIN
  IF to_regclass('storage.buckets') IS NOT NULL THEN
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES ('avatars', 'avatars', true, 524288, ARRAY['image/jpeg', 'image/webp', 'image/png'])
    ON CONFLICT (id) DO NOTHING;
  END IF;
END $$;
;

-- ============================================================
-- supabase/migrations/20261019090000_premi_admin.sql
-- ============================================================
-- Premi creati dall'admin: nuovi badge e nuove targhette, anche temporanei (disponibili solo in un
-- periodo), da comprare con il saldo oppure sbloccati quando il giocatore soddisfa una condizione.
-- Il catalogo resta shop_items (ora con kind 'plate' o 'badge'); il possesso resta purchases.

-- ---------------------------------------------------------------------------
-- Catalogo
-- ---------------------------------------------------------------------------
ALTER TABLE public.shop_items DROP CONSTRAINT IF EXISTS shop_items_kind_check;
ALTER TABLE public.shop_items ADD CONSTRAINT shop_items_kind_check CHECK (kind IN ('plate', 'badge'));
ALTER TABLE public.shop_items ALTER COLUMN price DROP NOT NULL;
ALTER TABLE public.shop_items
  ADD COLUMN IF NOT EXISTS icon text NOT NULL DEFAULT '🏅',
  -- condizione di sblocco: {"type": ..., "n": ..., "ref": ...}; NULL = solo acquisto
  ADD COLUMN IF NOT EXISTS unlock jsonb,
  ADD COLUMN IF NOT EXISTS starts_at timestamptz,
  ADD COLUMN IF NOT EXISTS ends_at timestamptz,
  ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now();

ALTER TABLE public.shop_items DROP CONSTRAINT IF EXISTS shop_items_how;
ALTER TABLE public.shop_items ADD CONSTRAINT shop_items_how
  CHECK (price IS NOT NULL OR unlock IS NOT NULL);
ALTER TABLE public.shop_items DROP CONSTRAINT IF EXISTS shop_items_period;
ALTER TABLE public.shop_items ADD CONSTRAINT shop_items_period
  CHECK (starts_at IS NULL OR ends_at IS NULL OR starts_at < ends_at);
ALTER TABLE public.shop_items DROP CONSTRAINT IF EXISTS shop_items_unlock_valid;
ALTER TABLE public.shop_items ADD CONSTRAINT shop_items_unlock_valid CHECK (
  unlock IS NULL OR (
    jsonb_typeof(unlock) = 'object'
    AND unlock->>'type' IN ('finds', 'creates', 'points', 'streak', 'coop', 'rock', 'city')
    AND jsonb_typeof(unlock->'n') = 'number' AND (unlock->>'n')::numeric BETWEEN 1 AND 1000000
    AND (unlock->>'type' NOT IN ('rock', 'city') OR length(coalesce(unlock->>'ref', '')) > 0)
  )
);
ALTER TABLE public.shop_items DROP CONSTRAINT IF EXISTS shop_items_text_len;
ALTER TABLE public.shop_items ADD CONSTRAINT shop_items_text_len CHECK (
  char_length(label) BETWEEN 1 AND 40 AND char_length(description) <= 200
  AND char_length(icon) BETWEEN 1 AND 16 AND id ~ '^[a-z0-9-]{1,60}$'
);

-- L'admin crea e modifica il catalogo; tutti lo leggono (servono anche i premi scaduti, per
-- mostrare quelli già posseduti).
GRANT INSERT, UPDATE, DELETE ON public.shop_items TO authenticated;
DROP POLICY IF EXISTS shop_items_admin_insert ON public.shop_items;
DROP POLICY IF EXISTS shop_items_admin_update ON public.shop_items;
DROP POLICY IF EXISTS shop_items_admin_delete ON public.shop_items;
CREATE POLICY shop_items_admin_insert ON public.shop_items FOR INSERT TO authenticated
  WITH CHECK (public.has_role(auth.uid(), 'admin'));
CREATE POLICY shop_items_admin_update ON public.shop_items FOR UPDATE TO authenticated
  USING (public.has_role(auth.uid(), 'admin')) WITH CHECK (public.has_role(auth.uid(), 'admin'));
CREATE POLICY shop_items_admin_delete ON public.shop_items FOR DELETE TO authenticated
  USING (public.has_role(auth.uid(), 'admin'));

-- È disponibile adesso (attivo e dentro il periodo, se ne ha uno)?
CREATE OR REPLACE FUNCTION public.item_available(_item public.shop_items)
RETURNS boolean LANGUAGE sql STABLE SET search_path = public AS $$
  SELECT _item.active
     AND (_item.starts_at IS NULL OR _item.starts_at <= now())
     AND (_item.ends_at IS NULL OR _item.ends_at > now())
$$;

-- ---------------------------------------------------------------------------
-- Possesso: acquisti e premi sbloccati
-- ---------------------------------------------------------------------------
ALTER TABLE public.purchases
  ADD COLUMN IF NOT EXISTS source text NOT NULL DEFAULT 'shop',
  -- false finché il giocatore non ha visto l'avviso "hai sbloccato…"
  ADD COLUMN IF NOT EXISTS seen boolean NOT NULL DEFAULT true;
ALTER TABLE public.purchases DROP CONSTRAINT IF EXISTS purchases_source_check;
ALTER TABLE public.purchases ADD CONSTRAINT purchases_source_check
  CHECK (source IN ('shop', 'unlock'));

-- Avanzamento verso la condizione di un premio. Conta solo ciò che è successo nel periodo del
-- premio (se ne ha uno): un badge "Halloween" vale per i sassi trovati ad Halloween.
CREATE OR REPLACE FUNCTION public.reward_progress(_uid uuid, _item public.shop_items)
RETURNS integer LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE
  lo timestamptz := coalesce(_item.starts_at, '-infinity');
  hi timestamptz := coalesce(_item.ends_at, 'infinity');
  kind text := _item.unlock->>'type';
  ref text := _item.unlock->>'ref';
  n integer;
BEGIN
  IF kind = 'finds' THEN
    SELECT count(*) INTO n FROM public.finds
    WHERE user_id = _uid AND found_at >= lo AND found_at < hi;
  ELSIF kind = 'creates' THEN
    SELECT count(*) INTO n FROM public.rocks
    WHERE creator_id = _uid AND created_at >= lo AND created_at < hi;
  ELSIF kind = 'points' THEN
    SELECT coalesce((SELECT sum(coalesce(points_awarded, 10) * public.day_multiplier(found_at))
                     FROM public.finds WHERE user_id = _uid AND found_at >= lo AND found_at < hi), 0)
         + coalesce((SELECT sum(15 * public.day_multiplier(created_at))
                     FROM public.rocks WHERE creator_id = _uid AND created_at >= lo AND created_at < hi), 0)
         + coalesce((SELECT sum(amount) FROM public.points_ledger
                     WHERE user_id = _uid AND amount > 0 AND created_at >= lo AND created_at < hi), 0)
    INTO n;
  ELSIF kind = 'streak' THEN
    SELECT streak_current INTO n FROM public.profiles WHERE id = _uid;
  ELSIF kind = 'coop' THEN
    SELECT count(*) INTO n FROM public.coop_missions
    WHERE status = 'success' AND _uid IN (creator_id, partner_id)
      AND completed_at >= lo AND completed_at < hi;
  ELSIF kind = 'rock' THEN
    SELECT count(*) INTO n FROM public.finds
    WHERE user_id = _uid AND rock_id::text = ref AND found_at >= lo AND found_at < hi;
  ELSIF kind = 'city' THEN
    SELECT count(*) INTO n FROM public.finds
    WHERE user_id = _uid AND lower(trim(city)) = lower(trim(ref)) AND found_at >= lo AND found_at < hi;
  END IF;
  RETURN coalesce(n, 0);
END $$;

-- Assegna i premi disponibili di cui il giocatore ha raggiunto la condizione.
CREATE OR REPLACE FUNCTION public.grant_rewards(_uid uuid)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  item public.shop_items%ROWTYPE;
  granted integer := 0;
BEGIN
  IF _uid IS NULL OR coalesce(current_setting('ciaorock.importing', true), '') = 'on' THEN
    RETURN 0;
  END IF;
  FOR item IN
    SELECT s.* FROM public.shop_items s
    WHERE s.unlock IS NOT NULL AND public.item_available(s)
      AND NOT EXISTS (SELECT 1 FROM public.purchases p WHERE p.user_id = _uid AND p.item_id = s.id)
  LOOP
    IF public.reward_progress(_uid, item) >= (item.unlock->>'n')::numeric THEN
      INSERT INTO public.purchases (user_id, item_id, price, source, seen)
      VALUES (_uid, item.id, 0, 'unlock', false)
      ON CONFLICT DO NOTHING;
      granted := granted + 1;
    END IF;
  END LOOP;
  RETURN granted;
END $$;

-- Dopo un ritrovamento o un sasso creato i premi arrivano subito. Un errore qui non deve mai
-- bloccare il gioco: in quel caso ci riprova claim_rewards() al prossimo accesso.
CREATE OR REPLACE FUNCTION public.rewards_after_activity()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  BEGIN
    IF TG_TABLE_NAME = 'rocks' THEN
      PERFORM public.grant_rewards(NEW.creator_id);
    ELSE
      PERFORM public.grant_rewards(NEW.user_id);
    END IF;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'grant_rewards: %', SQLERRM;
  END;
  RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS finds_rewards ON public.finds;
CREATE TRIGGER finds_rewards AFTER INSERT ON public.finds
FOR EACH ROW EXECUTE FUNCTION public.rewards_after_activity();
DROP TRIGGER IF EXISTS rocks_rewards ON public.rocks;
CREATE TRIGGER rocks_rewards AFTER INSERT ON public.rocks
FOR EACH ROW EXECUTE FUNCTION public.rewards_after_activity();

-- Chiamata dall'app all'accesso e dopo ogni azione: assegna ciò che manca e restituisce i premi
-- sbloccati non ancora annunciati (poi li segna come visti).
CREATE OR REPLACE FUNCTION public.claim_rewards()
RETURNS TABLE (id text, kind text, label text, icon text, style text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NULL THEN RETURN; END IF;
  PERFORM public.grant_rewards(auth.uid());
  RETURN QUERY
  WITH fresh AS (
    UPDATE public.purchases p SET seen = true
    WHERE p.user_id = auth.uid() AND NOT p.seen
    RETURNING p.item_id
  )
  SELECT s.id, s.kind, s.label, s.icon, s.style
  FROM fresh JOIN public.shop_items s ON s.id = fresh.item_id;
END $$;

-- Avanzamento del giocatore sui premi a condizione disponibili adesso.
CREATE OR REPLACE FUNCTION public.my_reward_progress()
RETURNS TABLE (item_id text, progress integer, goal integer)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT s.id, public.reward_progress(auth.uid(), s), (s.unlock->>'n')::integer
  FROM public.shop_items s
  WHERE auth.uid() IS NOT NULL AND s.unlock IS NOT NULL AND public.item_available(s)
$$;

-- Badge speciali posseduti da un giocatore (per la pagina profilo degli amici).
CREATE OR REPLACE FUNCTION public.user_special_badges(_uid uuid)
RETURNS TABLE (item_id text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT p.item_id FROM public.purchases p
  JOIN public.shop_items s ON s.id = p.item_id
  WHERE p.user_id = _uid AND s.kind = 'badge'
$$;

-- ---------------------------------------------------------------------------
-- Acquisto e targhetta indossata: rispettano periodo e tipo
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.buy_item(_item text)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  item public.shop_items%ROWTYPE;
  saldo integer;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Accedi per usare il negozio.'; END IF;
  -- un acquisto alla volta per giocatore
  PERFORM 1 FROM public.profiles WHERE id = auth.uid() FOR UPDATE;
  SELECT * INTO item FROM public.shop_items WHERE id = _item;
  IF NOT FOUND OR NOT public.item_available(item) THEN
    RAISE EXCEPTION 'Articolo non disponibile.';
  END IF;
  IF item.price IS NULL THEN
    RAISE EXCEPTION 'Questo premio non si compra: si sblocca giocando.';
  END IF;
  IF EXISTS (SELECT 1 FROM public.purchases WHERE user_id = auth.uid() AND item_id = _item) THEN
    RAISE EXCEPTION 'Ce l''hai già.';
  END IF;
  SELECT balance INTO saldo FROM public.my_wallet();
  IF saldo < item.price THEN
    RAISE EXCEPTION 'Saldo insufficiente: ti servono % punti, ne hai %.', item.price, saldo;
  END IF;
  INSERT INTO public.purchases (user_id, item_id, price) VALUES (auth.uid(), _item, item.price);
  RETURN saldo - item.price;
END $$;

CREATE OR REPLACE FUNCTION public.equip_plate(_item text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Accedi per scegliere la targhetta.'; END IF;
  IF _item IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.purchases p JOIN public.shop_items s ON s.id = p.item_id
    WHERE p.user_id = auth.uid() AND p.item_id = _item AND s.kind = 'plate'
  ) THEN
    RAISE EXCEPTION 'Prima devi ottenere questa targhetta.';
  END IF;
  PERFORM set_config('ciaorock.equip', 'on', true);
  UPDATE public.profiles SET plate_id = _item WHERE id = auth.uid();
  PERFORM set_config('ciaorock.equip', 'off', true);
END $$;

-- Un premio già ottenuto da qualcuno non si cancella (si disattiva): resta di chi ce l'ha.
CREATE OR REPLACE FUNCTION public.shop_items_keep_owned()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF EXISTS (SELECT 1 FROM public.purchases WHERE item_id = OLD.id) THEN
    RAISE EXCEPTION 'Qualcuno ha già questo premio: disattivalo invece di eliminarlo.';
  END IF;
  RETURN OLD;
END $$;
DROP TRIGGER IF EXISTS shop_items_keep_owned ON public.shop_items;
CREATE TRIGGER shop_items_keep_owned BEFORE DELETE ON public.shop_items
FOR EACH ROW EXECUTE FUNCTION public.shop_items_keep_owned();

DO $$
DECLARE fn text;
BEGIN
  FOREACH fn IN ARRAY ARRAY[
    'public.claim_rewards()', 'public.my_reward_progress()', 'public.user_special_badges(uuid)',
    'public.buy_item(text)', 'public.equip_plate(text)'
  ] LOOP
    EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM public, anon', fn);
    EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated, service_role', fn);
  END LOOP;
  FOREACH fn IN ARRAY ARRAY[
    'public.grant_rewards(uuid)', 'public.reward_progress(uuid, public.shop_items)'
  ] LOOP
    EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM public, anon, authenticated', fn);
  END LOOP;
END $$;

;

-- ============================================================
-- supabase/migrations/20261020090000_niente_posizioni.sql
-- ============================================================
-- La posizione dal vivo dei giocatori non viene più condivisa con nessuno (nemmeno con gli amici):
-- la tabella e tutte le posizioni salvate vengono cancellate. La posizione del telefono resta solo
-- sul dispositivo, per la mappa e per le distanze dai sassi.
DROP TABLE IF EXISTS public.player_locations CASCADE;
DROP FUNCTION IF EXISTS public.player_locations_touch() CASCADE;

-- Per sicurezza: nessuna coordinata nei profili (le colonne della vecchia app restano vuote).
UPDATE public.profiles SET latitude = NULL, longitude = NULL
WHERE latitude IS NOT NULL OR longitude IS NOT NULL;
;

-- ============================================================
-- supabase/migrations/20261021090000_tutela_minori.sql
-- ============================================================
-- Tutela dei minori e privacy: età minima 14 anni con accettazione di termini e informativa,
-- chat solo tra amici, foto-prova visibili solo a chi le scatta (e agli admin), cancellazione
-- dell'account.

-- ---------------------------------------------------------------------------
-- 1. Età minima e accettazione di termini e informativa
-- ---------------------------------------------------------------------------
-- Non salviamo la data di nascita (minimizzazione): solo che il giocatore ha dichiarato almeno
-- 14 anni, quando e quale versione dei documenti ha accettato.
CREATE TABLE IF NOT EXISTS public.consents (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  age_14_declared boolean NOT NULL,
  terms_version text NOT NULL,
  accepted_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT ON public.consents TO authenticated;
GRANT ALL ON public.consents TO service_role;
ALTER TABLE public.consents ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS consents_select_own ON public.consents;
CREATE POLICY consents_select_own ON public.consents FOR SELECT TO authenticated
  USING (user_id = auth.uid());

CREATE OR REPLACE FUNCTION public.accept_terms(_birth date, _version text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Accedi per continuare.'; END IF;
  IF _birth IS NULL OR _birth < date '1900-01-01' OR _birth > current_date THEN
    RAISE EXCEPTION 'Data di nascita non valida.';
  END IF;
  IF _birth > (current_date - interval '14 years')::date THEN
    RAISE EXCEPTION 'Ciao Rock è riservato a chi ha almeno 14 anni.';
  END IF;
  IF coalesce(length(_version), 0) NOT BETWEEN 1 AND 40 THEN
    RAISE EXCEPTION 'Versione dei documenti non valida.';
  END IF;
  INSERT INTO public.consents (user_id, age_14_declared, terms_version)
  VALUES (auth.uid(), true, _version)
  ON CONFLICT (user_id) DO UPDATE
    SET age_14_declared = true, terms_version = excluded.terms_version, accepted_at = now();
END $$;

-- I profili nuovi si creano solo dopo l'accettazione (l'importazione usa il service role).
DROP POLICY IF EXISTS "profiles_insert_own" ON public.profiles;
CREATE POLICY "profiles_insert_own" ON public.profiles FOR INSERT TO authenticated
  WITH CHECK (id = auth.uid() AND EXISTS (SELECT 1 FROM public.consents c WHERE c.user_id = auth.uid()));

-- ---------------------------------------------------------------------------
-- 2. Chat solo tra amici (e mai da un account bannato)
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "messages_insert_own" ON public.messages;
CREATE POLICY "messages_insert_own" ON public.messages FOR INSERT TO authenticated
  WITH CHECK (
    sender_id = auth.uid()
    AND char_length(body) BETWEEN 1 AND 1000
    AND public.are_friends(auth.uid(), recipient_id)
    AND NOT coalesce((SELECT banned FROM public.profiles WHERE id = auth.uid()), true)
  );

-- ---------------------------------------------------------------------------
-- 3. Foto-prova dei ritrovamenti: le vede solo chi le ha scattate (e gli admin)
-- ---------------------------------------------------------------------------
-- La tabella finds resta leggibile da tutti (classifica, badge, città) ma senza la foto, che
-- passa in find_photos. find_photos non è nel canale realtime, quindi la foto non viaggia mai
-- verso gli altri giocatori.
CREATE TABLE IF NOT EXISTS public.find_photos (
  find_id uuid PRIMARY KEY REFERENCES public.finds(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  photo text NOT NULL
);
GRANT SELECT ON public.find_photos TO authenticated;
GRANT ALL ON public.find_photos TO service_role;
ALTER TABLE public.find_photos ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS find_photos_select ON public.find_photos;
CREATE POLICY find_photos_select ON public.find_photos FOR SELECT TO authenticated
  USING (user_id = auth.uid() OR public.has_role(auth.uid(), 'admin'));

-- Ogni nuovo ritrovamento: la foto viene spostata prima che la riga venga scritta.
CREATE OR REPLACE FUNCTION public.finds_stash_photo()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF coalesce(NEW.photo, '') <> '' THEN
    INSERT INTO public.find_photos (find_id, user_id, photo)
    VALUES (NEW.id, NEW.user_id, NEW.photo)
    ON CONFLICT (find_id) DO UPDATE SET photo = excluded.photo;
  END IF;
  NEW.photo := '';
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS finds_stash_photo ON public.finds;
CREATE TRIGGER finds_stash_photo BEFORE INSERT OR UPDATE OF photo ON public.finds
FOR EACH ROW EXECUTE FUNCTION public.finds_stash_photo();

-- Foto già esistenti
INSERT INTO public.find_photos (find_id, user_id, photo)
SELECT id, user_id, photo FROM public.finds WHERE coalesce(photo, '') <> ''
ON CONFLICT (find_id) DO NOTHING;
UPDATE public.finds SET photo = '' WHERE coalesce(photo, '') <> '';

-- ---------------------------------------------------------------------------
-- 4. Cancellazione dell'account
-- ---------------------------------------------------------------------------
-- Chiamata dal server (service role) prima di eliminare l'utente da auth.users, che cancella a
-- cascata profilo, ritrovamenti, messaggi, amicizie, acquisti e il resto. I sassi che altri hanno
-- già trovato restano nel gioco ma in forma anonima (passano a un admin), per non togliere i
-- punti a chi li ha trovati; gli altri sassi vengono cancellati.
CREATE OR REPLACE FUNCTION public.prepare_account_deletion(_uid uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  heir uuid;
BEGIN
  SELECT r.user_id INTO heir FROM public.user_roles r
  JOIN public.profiles p ON p.id = r.user_id
  WHERE r.role = 'admin' AND r.user_id <> _uid
  ORDER BY p.created_at LIMIT 1;

  IF heir IS NOT NULL THEN
    UPDATE public.rocks r SET creator_id = heir
    WHERE r.creator_id = _uid
      AND EXISTS (SELECT 1 FROM public.finds f WHERE f.rock_id = r.id AND f.user_id <> _uid);
  END IF;
  UPDATE public.rocks SET hidden_by = NULL WHERE hidden_by = _uid;
  DELETE FROM public.rocks WHERE creator_id = _uid;
END $$;
REVOKE EXECUTE ON FUNCTION public.prepare_account_deletion(uuid) FROM public, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.prepare_account_deletion(uuid) TO service_role;

REVOKE EXECUTE ON FUNCTION public.accept_terms(date, text) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.accept_terms(date, text) TO authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 5. Nickname e bio passano dal controllo AI del server
-- ---------------------------------------------------------------------------
-- Il browser non può più creare il profilo né cambiare nickname e bio: lo fa il server (service
-- role) dopo il controllo del testo. Resta tutto il resto della protezione già esistente.
CREATE OR REPLACE FUNCTION public.profiles_guard()
RETURNS trigger LANGUAGE plpgsql SET search_path = public AS $$
DECLARE
  -- senza JWT (auth.role() nullo) è un accesso diretto al database, es. SQL editor della dashboard
  trusted boolean := coalesce(auth.role(), 'service_role') = 'service_role'
    OR coalesce(public.has_role(auth.uid(), 'admin'), false);
  streak_call boolean := coalesce(current_setting('ciaorock.touch_streak', true), '') = 'on';
  equip_call boolean := coalesce(current_setting('ciaorock.equip', true), '') = 'on';
BEGIN
  NEW.latitude := NULL;
  NEW.longitude := NULL;
  NEW.bio := left(
    regexp_replace(regexp_replace(coalesce(NEW.bio, ''), '<[^>]*>', '', 'g'),
                   '[\x01-\x08\x0B\x0C\x0E-\x1F\x7F]', '', 'g'),
    500);

  IF trusted THEN
    RETURN NEW;
  END IF;

  IF TG_OP = 'INSERT' THEN
    RAISE EXCEPTION 'Il profilo si crea dall''app.' USING ERRCODE = '42501';
  END IF;

  NEW.nickname := OLD.nickname;
  NEW.bio := OLD.bio;
  NEW.points_adjust := OLD.points_adjust;
  NEW.banned := OLD.banned;
  NEW.created_at := OLD.created_at;
  NEW.avatar_url := OLD.avatar_url;
  IF NOT equip_call THEN
    NEW.plate_id := OLD.plate_id;
  END IF;
  IF NOT streak_call THEN
    NEW.streak_current := OLD.streak_current;
    NEW.streak_best := OLD.streak_best;
    NEW.last_login_date := OLD.last_login_date;
  END IF;
  RETURN NEW;
END $$;
;

-- ============================================================
-- supabase/migrations/20261031090000_segnalazioni_lore.sql
-- ============================================================
-- Storia del sasso (facoltativa) e segnalazioni di sassi smarriti.
--
-- Chi non trova un sasso può segnalare che non c'è, con una foto di dove dovrebbe essere, se si
-- trova entro 75 m dal sasso (lo controlla il server). Alla terza segnalazione aperta gli admin
-- ricevono una notifica e decidono se toglierlo dalla mappa. Se qualcuno lo trova o lo sposta,
-- le segnalazioni aperte si chiudono da sole.

ALTER TABLE public.rocks ADD COLUMN IF NOT EXISTS lore text;
ALTER TABLE public.rocks DROP CONSTRAINT IF EXISTS rocks_lore_len;
ALTER TABLE public.rocks ADD CONSTRAINT rocks_lore_len CHECK (lore IS NULL OR char_length(lore) <= 1000);

-- ---------------------------------------------------------------------------
-- Segnalazioni
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.rock_reports (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  rock_id uuid NOT NULL REFERENCES public.rocks(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  photo text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  resolved_at timestamptz,
  resolution text CHECK (resolution IN ('found', 'moved', 'removed', 'dismissed'))
);
-- una segnalazione aperta per giocatore e sasso
CREATE UNIQUE INDEX IF NOT EXISTS rock_reports_open_once
  ON public.rock_reports (rock_id, user_id) WHERE resolved_at IS NULL;
CREATE INDEX IF NOT EXISTS rock_reports_rock_idx ON public.rock_reports (rock_id) WHERE resolved_at IS NULL;

GRANT SELECT ON public.rock_reports TO authenticated;
GRANT ALL ON public.rock_reports TO service_role;
ALTER TABLE public.rock_reports ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS rock_reports_select ON public.rock_reports;
-- il giocatore vede le sue, l'admin tutte (le foto non sono pubbliche)
CREATE POLICY rock_reports_select ON public.rock_reports FOR SELECT TO authenticated
  USING (user_id = auth.uid() OR public.has_role(auth.uid(), 'admin'));

-- ---------------------------------------------------------------------------
-- Notifiche per gli admin
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.admin_notifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  kind text NOT NULL CHECK (kind IN ('rock_missing')),
  rock_id uuid REFERENCES public.rocks(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  read_at timestamptz
);
GRANT SELECT, UPDATE ON public.admin_notifications TO authenticated;
GRANT ALL ON public.admin_notifications TO service_role;
ALTER TABLE public.admin_notifications ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS admin_notifications_select ON public.admin_notifications;
DROP POLICY IF EXISTS admin_notifications_update ON public.admin_notifications;
CREATE POLICY admin_notifications_select ON public.admin_notifications FOR SELECT TO authenticated
  USING (public.has_role(auth.uid(), 'admin'));
CREATE POLICY admin_notifications_update ON public.admin_notifications FOR UPDATE TO authenticated
  USING (public.has_role(auth.uid(), 'admin')) WITH CHECK (public.has_role(auth.uid(), 'admin'));

DO $$ BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.admin_notifications;
EXCEPTION WHEN duplicate_object OR undefined_object OR object_not_in_prerequisite_state THEN NULL;
END $$;

-- Terza segnalazione aperta: notifica agli admin (una sola volta per ciclo di segnalazioni).
CREATE OR REPLACE FUNCTION public.rock_reports_notify()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF (SELECT count(*) FROM public.rock_reports
      WHERE rock_id = NEW.rock_id AND resolved_at IS NULL) = 3 THEN
    INSERT INTO public.admin_notifications (kind, rock_id) VALUES ('rock_missing', NEW.rock_id);
  END IF;
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS rock_reports_notify ON public.rock_reports;
CREATE TRIGGER rock_reports_notify AFTER INSERT ON public.rock_reports
FOR EACH ROW EXECUTE FUNCTION public.rock_reports_notify();

-- Il sasso c'era (qualcuno l'ha trovato) o è stato spostato: le segnalazioni aperte si chiudono.
CREATE OR REPLACE FUNCTION public.rock_reports_close()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF TG_TABLE_NAME = 'finds' THEN
    UPDATE public.rock_reports SET resolved_at = now(), resolution = 'found'
    WHERE rock_id = NEW.rock_id AND resolved_at IS NULL;
  ELSIF NEW.lat IS DISTINCT FROM OLD.lat OR NEW.lng IS DISTINCT FROM OLD.lng THEN
    UPDATE public.rock_reports SET resolved_at = now(), resolution = 'moved'
    WHERE rock_id = NEW.id AND resolved_at IS NULL;
  END IF;
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS finds_close_reports ON public.finds;
CREATE TRIGGER finds_close_reports AFTER INSERT ON public.finds
FOR EACH ROW EXECUTE FUNCTION public.rock_reports_close();
DROP TRIGGER IF EXISTS rocks_close_reports ON public.rocks;
CREATE TRIGGER rocks_close_reports AFTER UPDATE OF lat, lng ON public.rocks
FOR EACH ROW EXECUTE FUNCTION public.rock_reports_close();

REVOKE EXECUTE ON FUNCTION public.rock_reports_notify() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.rock_reports_close() FROM public, anon, authenticated;
;

-- ============================================================
-- supabase/migrations/20261031100000_eta_dopo_5_e_chat.sql
-- ============================================================
-- Conferma dell'età non più all'iscrizione ma dopo i primi 5 sassi trovati o nascosti.
-- La chat richiede, a entrambi, età confermata, email confermata e amicizia, e non è mai
-- possibile tra un minorenne e un maggiorenne.

-- Fascia d'età: salviamo solo se è maggiorenne (non la data di nascita). I consensi dati prima
-- di questa colonna vanno riconfermati.
ALTER TABLE public.consents ADD COLUMN IF NOT EXISTS adult boolean;

CREATE OR REPLACE FUNCTION public.accept_terms(_birth date, _version text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  is_adult boolean;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Accedi per continuare.'; END IF;
  IF _birth IS NULL OR _birth < date '1900-01-01' OR _birth > current_date THEN
    RAISE EXCEPTION 'Data di nascita non valida.';
  END IF;
  IF _birth > (current_date - interval '14 years')::date THEN
    RAISE EXCEPTION 'Ciao Rock è riservato a chi ha almeno 14 anni.';
  END IF;
  IF coalesce(length(_version), 0) NOT BETWEEN 1 AND 40 THEN
    RAISE EXCEPTION 'Versione dei documenti non valida.';
  END IF;
  is_adult := _birth <= (current_date - interval '18 years')::date;
  INSERT INTO public.consents (user_id, age_14_declared, adult, terms_version)
  VALUES (auth.uid(), true, is_adult, _version)
  ON CONFLICT (user_id) DO UPDATE
    SET age_14_declared = true, adult = excluded.adult,
        terms_version = excluded.terms_version, accepted_at = now();
END $$;

-- Il profilo si crea senza consenso (lo crea comunque solo il server).
DROP POLICY IF EXISTS "profiles_insert_own" ON public.profiles;
CREATE POLICY "profiles_insert_own" ON public.profiles FOR INSERT TO authenticated
  WITH CHECK (id = auth.uid());

-- Sassi trovati + nascosti dal giocatore.
CREATE OR REPLACE FUNCTION public.activity_count(_uid uuid)
RETURNS integer LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT ((SELECT count(*) FROM public.finds WHERE user_id = _uid)
        + (SELECT count(*) FROM public.rocks WHERE creator_id = _uid))::integer
$$;

-- Deve confermare l'età prima di continuare? (dal 5° sasso in poi senza consenso)
CREATE OR REPLACE FUNCTION public.needs_age_check(_uid uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT NOT EXISTS (SELECT 1 FROM public.consents WHERE user_id = _uid AND adult IS NOT NULL)
     AND public.activity_count(_uid) >= 5
$$;

-- Può usare la chat: età confermata, email confermata, non bannato.
CREATE OR REPLACE FUNCTION public.can_chat(_uid uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public, auth AS $$
  SELECT EXISTS (SELECT 1 FROM public.consents WHERE user_id = _uid AND adult IS NOT NULL)
     AND EXISTS (SELECT 1 FROM auth.users WHERE id = _uid AND email_confirmed_at IS NOT NULL)
     AND NOT coalesce((SELECT banned FROM public.profiles WHERE id = _uid), true)
$$;

-- Stessa fascia d'età (entrambi minorenni o entrambi maggiorenni).
CREATE OR REPLACE FUNCTION public.same_age_group(_a uuid, _b uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT coalesce(
    (SELECT a.adult = b.adult FROM public.consents a, public.consents b
     WHERE a.user_id = _a AND b.user_id = _b), false)
$$;

-- chat possibile con un amico? (per mostrare il motivo nell'app, senza rivelare l'età)
CREATE OR REPLACE FUNCTION public.chat_allowed_with(_other uuid)
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT CASE
    WHEN NOT public.can_chat(auth.uid()) THEN 'me'
    WHEN NOT public.are_friends(auth.uid(), _other) THEN 'friend'
    WHEN NOT public.can_chat(_other) OR NOT public.same_age_group(auth.uid(), _other) THEN 'other'
    ELSE 'ok' END
$$;
DROP POLICY IF EXISTS "messages_insert_own" ON public.messages;
CREATE POLICY "messages_insert_own" ON public.messages FOR INSERT TO authenticated
  WITH CHECK (
    sender_id = auth.uid()
    AND char_length(body) BETWEEN 1 AND 1000
    AND public.chat_allowed_with(recipient_id) = 'ok'
  );

-- Stato del giocatore per l'app (una sola chiamata).
CREATE OR REPLACE FUNCTION public.my_status()
RETURNS TABLE (activity integer, consented boolean, email_confirmed boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public, auth AS $$
  SELECT public.activity_count(auth.uid()),
         EXISTS (SELECT 1 FROM public.consents WHERE user_id = auth.uid() AND adult IS NOT NULL),
         EXISTS (SELECT 1 FROM auth.users WHERE id = auth.uid() AND email_confirmed_at IS NOT NULL)
$$;

REVOKE EXECUTE ON FUNCTION public.activity_count(uuid) FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.needs_age_check(uuid) FROM public, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.needs_age_check(uuid) TO service_role;
REVOKE EXECUTE ON FUNCTION public.can_chat(uuid) FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.same_age_group(uuid, uuid) FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.chat_allowed_with(uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.chat_allowed_with(uuid) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.my_status() FROM public, anon;
GRANT EXECUTE ON FUNCTION public.my_status() TO authenticated, service_role;
;

-- ============================================================
-- supabase/migrations/20261129090000_gang.sql
-- ============================================================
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
;

-- ============================================================
-- supabase/migrations/20261228090000_negozio_rotazione.sql
-- ============================================================
-- Negozio a rotazione: delle targhette in vendita se ne vedono (e se ne possono comprare) solo 5,
-- scelte a caso e uguali per tutti, che cambiano ogni 3 giorni. I badge non ruotano. Le targhette
-- già comprate restano di chi le ha.

-- Periodo di 3 giorni in corso (numero progressivo) e quando finisce.
CREATE OR REPLACE FUNCTION public.shop_rotation_period(_at timestamptz DEFAULT now())
RETURNS bigint LANGUAGE sql STABLE AS $$
  SELECT floor(extract(epoch FROM _at) / (3 * 86400))::bigint
$$;

-- Le 5 targhette in vetrina adesso: ordine "a caso" ma deterministico (hash di id e periodo),
-- così tutti vedono le stesse e cambiano tutte insieme allo scadere dei 3 giorni.
CREATE OR REPLACE FUNCTION public.shop_rotation()
RETURNS TABLE (item_id text, ends_at timestamptz)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT s.id,
         to_timestamp((public.shop_rotation_period() + 1) * 3 * 86400)
  FROM public.shop_items s
  WHERE s.kind = 'plate' AND s.price IS NOT NULL AND NOT s.reward_only
    AND public.item_available(s)
  ORDER BY md5(s.id || ':' || public.shop_rotation_period())
  LIMIT 5
$$;

CREATE OR REPLACE FUNCTION public.buy_item(_item text)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  item public.shop_items%ROWTYPE;
  saldo integer;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Accedi per usare il negozio.'; END IF;
  -- un acquisto alla volta per giocatore
  PERFORM 1 FROM public.profiles WHERE id = auth.uid() FOR UPDATE;
  SELECT * INTO item FROM public.shop_items WHERE id = _item;
  IF NOT FOUND OR NOT public.item_available(item) THEN
    RAISE EXCEPTION 'Articolo non disponibile.';
  END IF;
  IF item.price IS NULL THEN
    RAISE EXCEPTION 'Questo premio non si compra: si sblocca giocando.';
  END IF;
  IF item.kind = 'plate' AND NOT EXISTS (SELECT 1 FROM public.shop_rotation() r WHERE r.item_id = _item) THEN
    RAISE EXCEPTION 'Questa targhetta non è in vetrina adesso: torna tra qualche giorno.';
  END IF;
  IF EXISTS (SELECT 1 FROM public.purchases WHERE user_id = auth.uid() AND item_id = _item) THEN
    RAISE EXCEPTION 'Ce l''hai già.';
  END IF;
  SELECT balance INTO saldo FROM public.my_wallet();
  IF saldo < item.price THEN
    RAISE EXCEPTION 'Saldo insufficiente: ti servono % punti, ne hai %.', item.price, saldo;
  END IF;
  INSERT INTO public.purchases (user_id, item_id, price) VALUES (auth.uid(), _item, item.price);
  RETURN saldo - item.price;
END $$;

REVOKE EXECUTE ON FUNCTION public.shop_rotation() FROM public, anon;
GRANT EXECUTE ON FUNCTION public.shop_rotation() TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.buy_item(text) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.buy_item(text) TO authenticated, service_role;
;

-- ============================================================
-- supabase/migrations/20261231090000_gang_premi.sql
-- ============================================================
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
;

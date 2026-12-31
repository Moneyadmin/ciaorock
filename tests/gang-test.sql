\set ON_ERROR_STOP 1
-- Test delle gang: creazione e ingresso, fasce d'età, chat, sassi di gang, ×2, missione
-- settimanale, sfide e classifica. Su un Postgres di prova (vedi tests/README.md).
create or replace function pg_temp.as_user(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, false) $$;
create or replace function pg_temp.as_service() returns void language sql as $$
  select set_config('request.jwt.claims', '{"role":"service_role"}', false) $$;
create or replace function pg_temp.check(ok boolean, label text) returns void language plpgsql as $$
begin if ok then raise notice 'OK   %', label; else raise exception 'FAIL %', label; end if; end $$;
create or replace function pg_temp.ledger(nick text, why text) returns int language sql as $$
  select coalesce(sum(l.amount), 0)::int from public.points_ledger l
  join public.profiles p on p.id = l.user_id where p.nickname = nick and l.reason = why $$;

-- A, B, C minorenni (A capo), D maggiorenne, E minorenne senza età confermata, F di un'altra gang
insert into auth.users (id) values
  ('aaaaaaaa-0000-4000-8000-000000000001'), ('bbbbbbbb-0000-4000-8000-000000000002'),
  ('cccccccc-0000-4000-8000-000000000003'), ('dddddddd-0000-4000-8000-000000000004'),
  ('eeeeeeee-0000-4000-8000-000000000005'), ('ffffffff-0000-4000-8000-000000000006');
set role service_role; select pg_temp.as_service();
insert into public.profiles (id, nickname) values
  ('aaaaaaaa-0000-4000-8000-000000000001', 'anna'), ('bbbbbbbb-0000-4000-8000-000000000002', 'bruno'),
  ('cccccccc-0000-4000-8000-000000000003', 'carla'), ('dddddddd-0000-4000-8000-000000000004', 'dario'),
  ('eeeeeeee-0000-4000-8000-000000000005', 'elia'), ('ffffffff-0000-4000-8000-000000000006', 'fede');
insert into public.consents (user_id, age_14_declared, adult, terms_version) values
  ('aaaaaaaa-0000-4000-8000-000000000001', true, false, 'v'), ('bbbbbbbb-0000-4000-8000-000000000002', true, false, 'v'),
  ('cccccccc-0000-4000-8000-000000000003', true, false, 'v'), ('dddddddd-0000-4000-8000-000000000004', true, true, 'v'),
  ('ffffffff-0000-4000-8000-000000000006', true, false, 'v');
select public.gang_create_for('aaaaaaaa-0000-4000-8000-000000000001', 'Le Volpi', 'Cacciatori del parco', '🦊');
select public.gang_create_for('ffffffff-0000-4000-8000-000000000006', 'I Gufi', '', '🦉');
do $$ begin
  perform public.gang_create_for('eeeeeeee-0000-4000-8000-000000000005', 'Senza età', '', '🏴');
  raise exception 'FAIL gang creata senza età confermata';
exception when raise_exception then
  if sqlerrm like 'FAIL%' then raise; end if;
  raise notice 'OK   per creare una gang serve l''età confermata';
end $$;
do $$ begin
  perform public.gang_create_for('dddddddd-0000-4000-8000-000000000004', 'le volpi', '', '🏴');
  raise exception 'FAIL nome doppio accettato';
exception when raise_exception then
  if sqlerrm like 'FAIL%' then raise; end if;
  raise notice 'OK   nome della gang unico (maiuscole comprese)';
end $$;
reset role;
select pg_temp.check((select role = 'leader' from public.gang_members m join public.profiles p on p.id = m.user_id where p.nickname = 'anna'), 'chi crea la gang ne è il capo');

-- Ingresso
set role authenticated; select pg_temp.as_user('bbbbbbbb-0000-4000-8000-000000000002');
select public.gang_join((select id from public.gangs where name = 'Le Volpi'));
select pg_temp.as_user('cccccccc-0000-4000-8000-000000000003');
select public.gang_join((select id from public.gangs where name = 'Le Volpi'));
select pg_temp.check((select count(*) = 3 from public.gang_members where gang_id = (select id from public.gangs where name = 'Le Volpi')), 'bruno e carla entrano');
select pg_temp.as_user('dddddddd-0000-4000-8000-000000000004');
do $$ begin
  perform public.gang_join((select id from public.gangs where name = 'Le Volpi'));
  raise exception 'FAIL maggiorenne entrato in una gang di minorenni';
exception when raise_exception then
  if sqlerrm like 'FAIL%' then raise; end if;
  raise notice 'OK   maggiorenni e minorenni non stanno nella stessa gang (%)', sqlerrm;
end $$;
select pg_temp.as_user('eeeeeeee-0000-4000-8000-000000000005');
do $$ begin
  perform public.gang_join((select id from public.gangs where name = 'Le Volpi'));
  raise exception 'FAIL ingresso senza età confermata';
exception when raise_exception then
  if sqlerrm like 'FAIL%' then raise; end if;
  raise notice 'OK   per entrare serve l''età confermata';
end $$;
select pg_temp.as_user('bbbbbbbb-0000-4000-8000-000000000002');
do $$ begin
  perform public.gang_join((select id from public.gangs where name = 'I Gufi'));
  raise exception 'FAIL due gang insieme';
exception when raise_exception then
  if sqlerrm like 'FAIL%' then raise; end if;
  raise notice 'OK   una gang alla volta';
end $$;
do $$ begin
  insert into public.gang_members (user_id, gang_id) values (auth.uid(), (select id from public.gangs where name = 'I Gufi'));
  raise exception 'FAIL scrittura diretta dei membri';
exception when insufficient_privilege then raise notice 'OK   i membri si cambiano solo con le funzioni';
end $$;
select pg_temp.check((select count(*) = 0 from information_schema.column_privileges where table_name = 'gangs' and column_name = 'adult' and grantee = 'authenticated'), 'la fascia d''età della gang non è leggibile dai giocatori');

-- Chat di gang
insert into public.gang_messages (gang_id, body) values (public.my_gang_id(), 'ci vediamo al parco?');
select pg_temp.check(true, 'un membro scrive nella chat della gang');
select pg_temp.as_user('ffffffff-0000-4000-8000-000000000006');
select pg_temp.check((select count(*) = 0 from public.gang_messages), 'chi è di un''altra gang non legge la chat');
do $$ begin
  insert into public.gang_messages (gang_id, body) values ((select id from public.gangs where name = 'Le Volpi'), 'intruso');
  raise exception 'FAIL scritto nella chat di un''altra gang';
exception when insufficient_privilege then raise notice 'OK   non si scrive nella chat di un''altra gang';
end $$;
reset role;
update auth.users set email_confirmed_at = null where id = 'cccccccc-0000-4000-8000-000000000003';
set role authenticated; select pg_temp.as_user('cccccccc-0000-4000-8000-000000000003');
do $$ begin
  insert into public.gang_messages (gang_id, body) values (public.my_gang_id(), 'ciao');
  raise exception 'FAIL chat di gang con email non confermata';
exception when insufficient_privilege then raise notice 'OK   chat di gang solo con email confermata';
end $$;
reset role;
update auth.users set email_confirmed_at = now() where id = 'cccccccc-0000-4000-8000-000000000003';

-- Sassi di gang
set role service_role; select pg_temp.as_service();
insert into public.rocks (id, name, clue, photo, lat, lng, creator_id, ai_points, gang_id) values
  ('11111111-0000-4000-8000-000000000001', 'Volpe', 'sotto la panchina', 'x', 45.46, 9.19,
   'aaaaaaaa-0000-4000-8000-000000000001', 200, (select id from public.gangs where name = 'Le Volpi'));
reset role;
select pg_temp.check(pg_temp.ledger('bruno', 'gang') = 15 and pg_temp.ledger('carla', 'gang') = 15 and pg_temp.ledger('anna', 'gang') = 0,
  'sasso di gang nascosto: gli altri membri ricevono i 15 punti della creazione');
set role service_role; select pg_temp.as_service();
insert into public.finds (rock_id, user_id, photo) values ('11111111-0000-4000-8000-000000000001', 'bbbbbbbb-0000-4000-8000-000000000002', 'p');
reset role;
select pg_temp.check(pg_temp.ledger('carla', 'gang') = 15, 'trovato da un membro della stessa gang: niente bonus di gang');
set role service_role; select pg_temp.as_service();
insert into public.finds (rock_id, user_id, photo) values ('11111111-0000-4000-8000-000000000001', 'ffffffff-0000-4000-8000-000000000006', 'p');
reset role;
select pg_temp.check(
  pg_temp.ledger('carla', 'gang') = 15 + (select points_awarded from public.finds where user_id = 'ffffffff-0000-4000-8000-000000000006')
  and pg_temp.ledger('bruno', 'gang') = 15 + (select points_awarded from public.finds where user_id = 'ffffffff-0000-4000-8000-000000000006')
  and pg_temp.ledger('anna', 'gang') = 0,
  'trovato da un''altra gang: i punti vanno a tutti i membri (il creatore ha già il bonus creatore)');

-- Classifica delle gang
select pg_temp.check((select total > 0 and members = 3 and average = total / 3 from public.gang_leaderboard() where name = 'Le Volpi'), 'classifica: totale e media della gang');

-- Missione settimanale e ×2
select pg_temp.check((select target > 0 and title <> '' from public.gang_weekly((select id from public.gangs where name = 'Le Volpi'))), 'missione della settimana con obiettivo');
set role service_role; select pg_temp.as_service();
update public.gangs set boost_until = now() + interval '1 day' where name = 'Le Volpi';
insert into public.rocks (id, name, clue, photo, lat, lng, creator_id, ai_points) values
  ('11111111-0000-4000-8000-000000000002', 'Gufo', 'dietro la fontana', 'x', 45.46, 9.19, 'ffffffff-0000-4000-8000-000000000006', 300);
insert into public.finds (rock_id, user_id, photo) values ('11111111-0000-4000-8000-000000000002', 'cccccccc-0000-4000-8000-000000000003', 'p');
reset role;
select pg_temp.check(pg_temp.ledger('carla', 'gang_boost') = (select points_awarded from public.finds where user_id = 'cccccccc-0000-4000-8000-000000000003'),
  '×2 attivo: i punti del ritrovamento raddoppiano');
-- missione completata: forziamo un obiettivo raggiunto con molti ritrovamenti in settimana
set role service_role; select pg_temp.as_service();
update public.gangs set boost_until = null where name = 'Le Volpi';
insert into public.rocks (name, clue, photo, lat, lng, creator_id, gang_id)
select 'Gang ' || g, 'indizio di prova', 'x', 45.4, 9.1, 'bbbbbbbb-0000-4000-8000-000000000002', (select id from public.gangs where name = 'Le Volpi')
from generate_series(1, 6) g;
insert into public.rocks (id, name, clue, photo, lat, lng, creator_id, ai_points)
select ('22222222-0000-4000-8000-00000000000' || g)::uuid, 'Extra ' || g, 'indizio di prova', 'x', 45.4, 9.1, 'ffffffff-0000-4000-8000-000000000006', 2000
from generate_series(1, 9) g;
insert into public.finds (rock_id, user_id, photo, city)
select ('22222222-0000-4000-8000-00000000000' || g)::uuid,
       (array['aaaaaaaa-0000-4000-8000-000000000001','bbbbbbbb-0000-4000-8000-000000000002','cccccccc-0000-4000-8000-000000000003'])[1 + g % 3]::uuid,
       'p', (array['Milano','Monza','Como','Lecco','Pavia','Lodi','Varese','Bergamo','Brescia'])[g]
from generate_series(1, 9) g;
select public.member_points_between('aaaaaaaa-0000-4000-8000-000000000001', '-infinity', 'infinity');
reset role;
set role authenticated; select pg_temp.as_user('aaaaaaaa-0000-4000-8000-000000000001');
select * from public.my_gang_weekly();
reset role;
-- la prima missione della settimana è completata e premiata, qualunque fosse il premio
do $$
declare r public.gang_mission_rewards%rowtype; gid uuid := (select id from public.gangs where name = 'Le Volpi');
begin
  select * into r from public.gang_mission_rewards where gang_id = gid and seq = 0;
  if not found then raise exception 'FAIL missione non premiata'; end if;
  if r.reward_kind = 'boost2' and (select boost_until > now() + interval '23 hours' and boost_multiplier = 2 from public.gangs where id = gid) then
    raise notice 'OK   missione completata: premio ×2 per 24 ore';
  elsif r.reward_kind = 'gang_points' and exists (select 1 from public.gang_points where gang_id = gid and amount = r.reward_value::int) then
    raise notice 'OK   missione completata: premio % punti di gang', r.reward_value;
  elsif r.reward_kind = 'plate' and (select count(*) = 3 from public.purchases where item_id = r.reward_value and source = 'reward') then
    raise notice 'OK   missione completata: targhetta % a tutti i membri', r.reward_value;
  else
    raise exception 'FAIL premio della missione non assegnato (% %)', r.reward_kind, r.reward_value;
  end if;
end $$;
set role authenticated; select pg_temp.as_user('aaaaaaaa-0000-4000-8000-000000000001');
select pg_temp.check((select seq >= 1 and seq = (select count(*) from public.gang_mission_rewards) and progress < target and reward_label <> '' from public.my_gang_weekly()),
  'finita una missione ne parte subito un''altra, più impegnativa e con il suo premio');
reset role;
select pg_temp.check((select count(distinct (k).kind) = 3 from (
  select public.gang_mission_reward(gen_random_uuid(), public.gang_week_start(), s) as k from generate_series(0, 40) s) q),
  'i premi delle missioni variano: ×2, punti di gang e targhette');

-- Sfide tra gang
set role authenticated; select pg_temp.as_user('bbbbbbbb-0000-4000-8000-000000000002');
do $$ begin
  perform public.gang_challenge((select id from public.gangs where name = 'I Gufi'), 'finds', 3);
  raise exception 'FAIL sfida lanciata da chi non è capo';
exception when raise_exception then
  if sqlerrm like 'FAIL%' then raise; end if;
  raise notice 'OK   solo il capo lancia le sfide';
end $$;
select pg_temp.as_user('aaaaaaaa-0000-4000-8000-000000000001');
select public.gang_challenge((select id from public.gangs where name = 'I Gufi'), 'finds', 3);
select pg_temp.check((select reward_label <> '' from public.my_gang_challenges()), 'il premio della sfida si vede già al lancio');
select pg_temp.as_user('ffffffff-0000-4000-8000-000000000006');
select public.gang_challenge_respond((select id from public.gang_challenges), true);
select pg_temp.check((select status = 'active' and ends_at > now() + interval '71 hours' from public.gang_challenges), 'la gang sfidata accetta: 3 giorni di sfida');
reset role;
-- la sfida finisce: le Volpi hanno trovato più sassi nel periodo (premio: la targhetta Campioni)
set role service_role; select pg_temp.as_service();
update public.gang_challenges set reward_kind = 'plate', reward_value = 'gang-campioni',
  starts_at = now() - interval '4 days', ends_at = now() - interval '1 minute';
update public.finds set found_at = now() - interval '2 days' where user_id <> 'ffffffff-0000-4000-8000-000000000006';
reset role;
set role authenticated; select pg_temp.as_user('aaaaaaaa-0000-4000-8000-000000000001');
select pg_temp.check((select status = 'finished' and won and my_score > other_score from public.my_gang_challenges()), 'sfida finita: vincono le Volpi');
reset role;
select pg_temp.check((select count(*) = 3 from public.purchases where item_id = 'gang-campioni' and source = 'reward'),
  'premio targhetta: tutti i membri della gang vincitrice la ricevono');
set role authenticated; select pg_temp.as_user('cccccccc-0000-4000-8000-000000000003');
select public.equip_plate('gang-campioni');
reset role;
select pg_temp.check((select plate_label = 'Campioni di gang' from public.leaderboard() where nickname = 'carla'), 'la targhetta di gang si indossa');

-- seconda sfida, premio punti di gang (al massimo 3000) e terza, premio ×3
set role authenticated; select pg_temp.as_user('aaaaaaaa-0000-4000-8000-000000000001');
select public.gang_challenge((select id from public.gangs where name = 'I Gufi'), 'finds', 7);
reset role;
set role service_role; select pg_temp.as_service();
select pg_temp.check((select reward_kind in ('plate', 'gang_points', 'boost3') and (reward_kind <> 'gang_points' or reward_value::int between 1000 and 3000)
  from public.gang_challenges where status = 'pending'), 'premio della sfida estratto: targhetta, ×3 o punti di gang entro 3000');
update public.gang_challenges set status = 'active', reward_kind = 'gang_points', reward_value = '9999',
  starts_at = now() - interval '8 days', ends_at = now() - interval '1 minute' where status = 'pending';
select public.gang_challenges_resolve();
select pg_temp.check((select sum(amount) = 3000 from public.gang_points where reason = 'challenge'), 'punti di gang della sfida: mai più di 3000');
select pg_temp.check((select l.total >= 3000 from public.gang_leaderboard() l where l.name = 'Le Volpi'), 'i punti di gang entrano nella classifica delle gang');
insert into public.gang_challenges (challenger_gang, challenged_gang, metric, days, status, starts_at, ends_at, reward_kind)
select (select id from public.gangs where name = 'Le Volpi'), (select id from public.gangs where name = 'I Gufi'), 'finds', 3, 'active',
       now() - interval '4 days', now() - interval '1 minute', 'boost3';
update public.gangs set boost_until = null, boost_multiplier = 2 where name = 'Le Volpi';
select public.gang_challenges_resolve();
reset role;
select pg_temp.check((select boost_multiplier = 3 and boost_until > now() + interval '23 hours' from public.gangs where name = 'Le Volpi'), 'premio ×3: punti tripli per 24 ore a tutta la gang');
set role service_role; select pg_temp.as_service();
insert into public.rocks (id, name, clue, photo, lat, lng, creator_id, ai_points) values
  ('33333333-0000-4000-8000-000000000001', 'Tripla', 'dietro il muro', 'x', 45.46, 9.19, 'ffffffff-0000-4000-8000-000000000006', 500);
insert into public.finds (rock_id, user_id, photo) values ('33333333-0000-4000-8000-000000000001', 'bbbbbbbb-0000-4000-8000-000000000002', 'p');
reset role;
select pg_temp.check((select amount = 2 * (select points_awarded from public.finds where rock_id = '33333333-0000-4000-8000-000000000001')
  from public.points_ledger where reason = 'gang_boost' and ref = 'f:' || (select id from public.finds where rock_id = '33333333-0000-4000-8000-000000000001')), '×3: al ritrovamento si aggiungono due volte i punti');

-- Uscite e passaggio del ruolo
set role authenticated; select pg_temp.as_user('aaaaaaaa-0000-4000-8000-000000000001');
select public.gang_kick('cccccccc-0000-4000-8000-000000000003');
select public.gang_leave();
reset role;
select pg_temp.check((select role = 'leader' from public.gang_members m join public.profiles p on p.id = m.user_id where p.nickname = 'bruno'),
  'esce il capo: il ruolo passa al membro più anziano');
set role authenticated; select pg_temp.as_user('bbbbbbbb-0000-4000-8000-000000000002');
select public.gang_leave();
reset role;
select pg_temp.check(not exists (select 1 from public.gangs where name = 'Le Volpi'), 'esce l''ultimo: la gang si scioglie');
select pg_temp.check((select gang_id is null from public.rocks where name = 'Volpe'), 'i sassi della gang sciolta restano sulla mappa');

\echo TEST GANG SUPERATI

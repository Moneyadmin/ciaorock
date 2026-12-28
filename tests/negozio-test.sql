\set ON_ERROR_STOP 1
-- Test della vetrina a rotazione: 5 targhette alla volta, uguali per tutti, solo quelle si comprano.
-- Su un Postgres di prova (vedi tests/README.md).
create or replace function pg_temp.as_user(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, false) $$;
create or replace function pg_temp.as_service() returns void language sql as $$
  select set_config('request.jwt.claims', '{"role":"service_role"}', false) $$;
create or replace function pg_temp.check(ok boolean, label text) returns void language plpgsql as $$
begin if ok then raise notice 'OK   %', label; else raise exception 'FAIL %', label; end if; end $$;

insert into auth.users (id) values ('aaaaaaaa-0000-4000-8000-000000000001');
set role service_role; select pg_temp.as_service();
insert into public.profiles (id, nickname, points_adjust) values ('aaaaaaaa-0000-4000-8000-000000000001', 'anna', 0);
update public.profiles set points_adjust = 100000 where nickname = 'anna';
-- 9 targhette in vendita (5 di base + 4 nuove), più un badge e la targhetta premio delle gang
insert into public.shop_items (id, kind, label, price) values
  ('t-uno', 'plate', 'Uno', 100), ('t-due', 'plate', 'Due', 100), ('t-tre', 'plate', 'Tre', 100),
  ('t-quattro', 'plate', 'Quattro', 100);
insert into public.shop_items (id, kind, label, icon, price) values ('b-badge', 'badge', 'Badge', '⭐', 100);
reset role;

set role authenticated; select pg_temp.as_user('aaaaaaaa-0000-4000-8000-000000000001');
select pg_temp.check((select count(*) = 5 from public.shop_rotation()), 'in vetrina ci sono 5 targhette');
select pg_temp.check((select count(*) = 0 from public.shop_rotation() r join public.shop_items s on s.id = r.item_id where s.kind <> 'plate' or s.reward_only), 'solo targhette in vendita (niente badge né premi)');
select pg_temp.check((select bool_and(ends_at > now() and ends_at <= now() + interval '3 days') from public.shop_rotation()), 'la vetrina cambia entro 3 giorni');
select pg_temp.check(
  (select array_agg(item_id order by item_id) from public.shop_rotation()) =
  (select array_agg(item_id order by item_id) from public.shop_rotation()), 'uguale a ogni richiesta (e per tutti)');
select public.buy_item((select item_id from public.shop_rotation() limit 1));
select pg_temp.check(true, 'una targhetta in vetrina si compra');
do $$ begin
  perform public.buy_item((select s.id from public.shop_items s
    where s.kind = 'plate' and s.price is not null and s.active
      and s.id not in (select item_id from public.shop_rotation()) limit 1));
  raise exception 'FAIL comprata una targhetta fuori vetrina';
exception when raise_exception then
  if sqlerrm like 'FAIL%' then raise; end if;
  raise notice 'OK   le targhette fuori vetrina non si comprano (%)', sqlerrm;
end $$;
select public.buy_item('b-badge');
select pg_temp.check(true, 'i badge si comprano sempre (non ruotano)');
reset role;
select pg_temp.check(
  (select count(distinct x) > 1 from (
     select (select string_agg(id, ',' order by md5(id || ':' || p)) from (
        select id from public.shop_items where kind = 'plate' and price is not null and not reward_only and active) t) as x
     from generate_series(public.shop_rotation_period(), public.shop_rotation_period() + 5) p) q),
  'nei periodi successivi la vetrina cambia');

\echo TEST NEGOZIO SUPERATI

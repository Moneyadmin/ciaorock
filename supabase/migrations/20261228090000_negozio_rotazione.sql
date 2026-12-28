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

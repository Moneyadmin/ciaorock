#!/bin/sh
# Rigenera supabase/setup-completo.sql: migrazioni della vecchia app (Lovable, prima del 15/10/2026),
# poi quelle drizzle, poi tutte le nostre in ordine di data.
cd "$(dirname "$0")/.." || exit 1
out=supabase/setup-completo.sql
old=$(ls supabase/migrations/*.sql | awk -F/ '$3 < "20261015"' | sort)
new=$(ls supabase/migrations/*.sql | awk -F/ '$3 >= "20261015"' | sort)
{
  echo "-- Schema completo di Ciao Rock per un progetto Supabase NUOVO."
  echo "-- Incollalo una volta sola nel SQL Editor e premi Run."
  echo "-- Generato concatenando, in ordine, le migrazioni di supabase/migrations e drizzle/migrations."
  echo
  for f in $old drizzle/migrations/0*.sql $new; do
    echo; echo "-- ============================================================"; echo "-- $f"
    echo "-- ============================================================"; cat "$f"; echo ";"
  done
} > $out

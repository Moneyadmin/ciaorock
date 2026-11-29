#!/bin/sh
# Test del database su un Postgres 16 di prova (mai su quello vero).
# Uso: sh tests/run.sh [file di test...]   (senza argomenti li esegue tutti)
# Ogni file parte da un database pulito: stub di Supabase + supabase/setup-completo.sql.
set -e
cd "$(dirname "$0")/.."
B=${PG_BIN:-/usr/lib/postgresql/16/bin}
D=${PG_DIR:-/var/tmp/ciaorock-pg}
PORT=${PG_PORT:-55432}
if [ ! -d "$D/data" ]; then
  mkdir -p "$D" && chown postgres "$D" 2>/dev/null || true
  su postgres -c "$B/initdb -D $D/data -A trust -U postgres" >/dev/null
fi
su postgres -c "$B/pg_ctl -D $D/data status" >/dev/null 2>&1 ||
  su postgres -c "$B/pg_ctl -D $D/data -o '-p $PORT -k $D' -l $D/log start" >/dev/null
sleep 1
P="psql -h $D -p $PORT -U postgres -q"
FILES=${*:-$(ls tests/*-test.sql)}
for t in $FILES; do
  $P -v ON_ERROR_STOP=1 -f tests/supabase-stub.sql >/dev/null 2>&1
  $P -v ON_ERROR_STOP=1 -f supabase/setup-completo.sql 2>&1 | grep -i "error" | head -5 || true
  echo "== $t"
  $P -f "$t" 2>&1 | grep "OK\|FAIL\|ERROR\|SUPERATI" | sed 's/psql:[^ ]* //' || true
done

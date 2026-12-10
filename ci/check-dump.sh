#!/bin/sh
set -eu

echo 'Database source: GitHub dump'
printf 'Git revision: %s\n' "${COIN_COMMIT:?Missing Git revision}"
echo 'Required minimum: 2'

sql() { mysql --protocol=socket --socket=/var/run/mysqld/mysqld.sock -uroot "$@"; }
trap 'printf "Database validation: FAILURE\n" >&2' EXIT

# The startup server uses a different socket. Wait for the final server (PID 1).
attempt=0
until [ "$(cat /proc/1/comm)" = mysqld ] && sql -Nse 'SELECT 1' >/dev/null 2>&1; do
    attempt=$((attempt + 1))
    if [ "$attempt" -ge 60 ]; then
        echo 'Isolated MySQL did not start' >&2
        exit 1
    fi
    sleep 2
done
echo 'Isolated MySQL ready'

sql coin_ci < db/dump.sql
echo 'Database restore: SUCCESS'
count=$(sql -Nse 'SELECT COUNT(id) FROM assets;' coin_ci)
printf 'Actual asset ID count: %s\n' "$count"
case "$count" in ''|*[!0-9]*) echo 'Unexpected SQL count' >&2; exit 1 ;; esac
[ "$count" -ge 2 ]

id_check=$(sql -Nse "SELECT COUNT(*) FROM information_schema.statistics WHERE table_schema=DATABASE() AND table_name='assets' AND index_name='PRIMARY'; SELECT COUNT(DISTINCT id) FROM assets;" coin_ci)
set -- $id_check
[ "$#" -eq 2 ] && [ "$1" -eq 1 ] && [ "$2" -eq "$count" ] || exit 1
sql -Nse "SELECT IF(COUNT(*)=1, 'OK', 'MISSING') FROM information_schema.statistics WHERE table_schema=DATABASE() AND table_name='assets' AND index_name='PRIMARY' AND column_name='id';" coin_ci | grep -qx OK
trap - EXIT
echo 'Database validation: SUCCESS'

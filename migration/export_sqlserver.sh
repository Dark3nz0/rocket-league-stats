#!/bin/sh
# Export the Tournament tables of the restored SQL Server backup to CSV (see legacy/README.md to restore it).
# usage: export_sqlserver.sh <docker context> <container> <sa password> [out dir] [database, default Tournament]
CTX=${1:-colima-mssql}; CT=${2:-rl_mssql}; PW=$3; OUT=${4:-../legacy/data/mssql}; DB=${5:-Tournament}
mkdir -p "$OUT"
for t in Champions Player PlayerCat Team TeamCat TeamMembers; do
  docker --context "$CTX" exec "$CT" /opt/mssql-tools18/bin/sqlcmd -C -S localhost -U sa -P "$PW" -d "$DB" \
    -W -s '|' -Q "SET NOCOUNT ON; SELECT * FROM $t" | grep -v '^[-|]*$' > "$OUT/$t.csv"
done

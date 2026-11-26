#!/bin/bash

# Runs ONCE, when the container starts with an empty data directory.
# The official MySQL entrypoint provides:
# docker_process_sql, mysql_note and mysql_error.

case "${MYSQL_ROLE}" in

  source)
    mysql_note "Role: source (write). Creating database '${APP_DB_NAME}', users and tables"

    docker_process_sql <<EOSQL
CREATE DATABASE IF NOT EXISTS \`${APP_DB_NAME}\`;

CREATE USER IF NOT EXISTS '${APP_DB_USER}'@'%'
IDENTIFIED BY '${APP_DB_PASSWORD}';

GRANT SELECT, INSERT, UPDATE, DELETE
ON \`${APP_DB_NAME}\`.*
TO '${APP_DB_USER}'@'%';

CREATE USER IF NOT EXISTS '${MYSQL_REPL_USER}'@'%'
IDENTIFIED BY '${MYSQL_REPL_PASSWORD}';

GRANT REPLICATION SLAVE ON *.*
TO '${MYSQL_REPL_USER}'@'%';
EOSQL

    docker_process_sql --database="${APP_DB_NAME}" < /opt/webapp/schema.sql
    ;;

  replica)
    if [ -z "${MYSQL_SOURCE_HOST}" ]; then
      mysql_error "MYSQL_SOURCE_HOST must be set when MYSQL_ROLE=replica"
    fi

    if [ -z "${MYSQL_REPL_USER}" ] || [ -z "${MYSQL_REPL_PASSWORD}" ]; then
      mysql_error "Replication username and password must be set"
    fi

    # Generate a unique server_id from the Pod IP.
    if [ -n "${POD_IP}" ]; then
      IFS=. read -r _ _ ip3 ip4 <<< "${POD_IP}"
      SERVER_ID=$(( 1000 + ip3 * 256 + ip4 ))
    else
      SERVER_ID=$(( 1000 + RANDOM ))
    fi

    mysql_note "Role: replica (read). server_id=${SERVER_ID}"

    # Wait until the source is reachable AND the replication user exists.
    mysql_note "Waiting for MySQL source: ${MYSQL_SOURCE_HOST}:3306"

    until MYSQL_PWD="${MYSQL_REPL_PASSWORD}" mysql \
      --protocol=TCP \
      --connect-timeout=5 \
      -h "${MYSQL_SOURCE_HOST}" \
      -P 3306 \
      -u "${MYSQL_REPL_USER}" \
      -e "SELECT 1" >/dev/null 2>&1
    do
      mysql_note "Source not ready yet. Retrying in 5 seconds..."
      sleep 5
    done

    mysql_note "Source is ready. Configuring replication."

    docker_process_sql <<EOSQL
SET PERSIST server_id = ${SERVER_ID};

CHANGE REPLICATION SOURCE TO
  SOURCE_HOST='${MYSQL_SOURCE_HOST}',
  SOURCE_PORT=3306,
  SOURCE_USER='${MYSQL_REPL_USER}',
  SOURCE_PASSWORD='${MYSQL_REPL_PASSWORD}',
  SOURCE_AUTO_POSITION=1,
  GET_SOURCE_PUBLIC_KEY=1,
  SOURCE_CONNECT_RETRY=10,
  SOURCE_RETRY_COUNT=8640;

START REPLICA;

SET PERSIST super_read_only = ON;
EOSQL

    mysql_note "Replica configuration completed."
    ;;

  *)
    mysql_error "Unknown MYSQL_ROLE '${MYSQL_ROLE}' (use 'source' or 'replica')"
    ;;
esac
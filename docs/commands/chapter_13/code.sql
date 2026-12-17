-- Remove it first, if it exists 
docker network rm rideshare-net

-- Create a new network
docker network create rideshare-net

-- cd into docker directory
cd docker

-- run this shell script
sh run_db_db01_primary.sh

-- Local mapped port 54321 to 5432
-- DB: postgres
-- Username/password: postgres/postgres
psql postgres://postgres:postgres@localhost:54321/postgres
postgres=# 
-- that worked

-- another way to connect to the database
docker exec --user postgres -it db01 psql

-- new day from page 289
-- connect to db01
docker exec --user postgres -it db01 psql
-- Error response from daemon: container fbfca0684fdac1a4371cf078634985a0babc24dcfc952f21c59c5dbe16d2962d is not running

-- What's next:
--     Try Docker Debug for seamless, persistent debugging tools in any container or image → docker debug db01
--     Learn more at https://docs.docker.com/go/debug-cli/

-- pushed play in docker for the (correct) container

SHOW config_file;
               config_file                
------------------------------------------
 /var/lib/postgresql/data/postgresql.conf
(1 row)
-- this is the default path

docker exec db01 env | grep PGDATA.
-- PGDATA=/var/lib/postgresql/data
-- this looks good!

-- copy from container to local filesystem
docker cp db01:/var/lib/postgresql/data/postgresql.conf .
-- Successfully copied 29.8kB (transferred 31.7kB) to /Users/scan/projects/rideshare/.

-- create a backup of the file
cp postgresql.conf postgresql.backup.conf

-- edit the config, using your own editor (replace vim if needed)
vim postgresql.conf
code postgresql.conf

-- wal_level = logical

-- Once edited and saved, copy it back to db01
docker cp postgresql.conf db01:/var/lib/postgresql/data/.
Successfully copied 29.8kB (transferred 31.7kB) to db01:/var/lib/postgresql/data/.

-- For wal_level, need to restart the container:
docker restart db01
db01

-- Confirm wal_level was set to logical
docker exec --user postgres -it db01 psql -c "SHOW wal_level"
 wal_level 
-----------
 logical
(1 row)

-- new day from Creating a Replication User on the Primary, p290
cd docker

-- run this script
sh run_db_db02_replica.sh
033a39162e4ccbfaa30f7407f3302fd4343ca40c8e9405e6240149bc26df1837

-- check which processes are running (process status)
docker ps
CONTAINER ID   IMAGE           COMMAND                  CREATED          STATUS          PORTS                                           NAMES
033a39162e4c   postgres:16.1   "docker-entrypoint.s…"   13 minutes ago   Up 13 minutes   0.0.0.0:54322->5432/tcp, [::]:54322->5432/tcp   db02
fbfca0684fda   postgres:16.1   "docker-entrypoint.s…"   5 days ago       Up 18 minutes   0.0.0.0:54321->5432/tcp, [::]:54321->5432/tcp   db01

-- still in the docker directory, create a replication user on db01
sh db01_create_replication_user.sh
db01 is running...continuing
db02 is running...continuing
Create REP_USER_PASSWORD for replication_user
6701bf2926082fd32aadb93f
Successfully copied 250B (transferred 2.05kB) to db01:.
Copy .pgpass, chown, chmod it for db02
Successfully copied 48B (transferred 2.05kB) to db02:/var/lib/postgresql/.
failed to resize tty, using default size
CREATE ROLE
GRANT
ALTER DEFAULT PRIVILEGES

-- new day from page 294 Allowing access for the Replication User
-- Make sure docker is running

-- find the file path for the HBA file
docker exec --user postgres -it db01 \
psql -c "SHOW hba_file"
              hba_file               
------------------------------------
/var/lib/postgresql/data/pg_hba.conf
(1 row)

-- find the IP address for db02
docker inspect -f \
  '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' \
  db02
172.18.0.3

-- cd into docker directory

-- run this script
sh pg_hba_reset.sh

Getting IP address for db02...
172.18.0.3
Generating pg_hba.conf file
# TYPE  DATABASE        USER            ADDRESS                 METHOD
# Replication
host    replication     replication_user 172.18.0.3/32               md5
local   all             all                                     trust
# IPv4 local connections:
host    all             all             127.0.0.1/32            trust
# IPv6 local connections:
host    all             all             ::1/128                 trust
host all all all scram-sha-256

Copy pg_hba.conf to db01
Successfully copied 451B (transferred 2.05kB) to db01:/var/lib/postgresql/data/.

-- reload the db01 configuration which picks up any changes made to the HBA file
docker exec --user postgres -it db01 psql -c "SELECT pg_reload_conf();"
 pg_reload_conf 
----------------
 t
(1 row)

-- Print out the contents of the file on db01 and verify the line is present for replication_user with an IP address like 172.18.0.3/32:
docker exec --user postgres -it db01 cat /var/lib/postgresql/data/pg_hba.conf
# TYPE  DATABASE        USER            ADDRESS                 METHOD
# Replication
host    replication     replication_user 172.18.0.3/32               md5
local   all             all                                     trust
# IPv4 local connections:
host    all             all             127.0.0.1/32            trust
# IPv6 local connections:
host    all             all             ::1/128                 trust
host all all all scram-sha-256


docker exec --user postgres -it db02 /bin/bash
postgres@033a39162e4c:/$ 

psql postgres://replication_user:@db01/postgres
postgres=> 

-- test that the password is definitely being used
postgres@033a39162e4c:/$ psql postgres://replication_user:banana@db01/po
stgres
psql: error: connection to server at "db01" (172.18.0.3), port 5432 failed: FATAL:  password authentication failed for user "replication_user"

-- new day from page 297, Creating a Replication a Slot
-- cd into docker directory
cd docker

-- run the script to create a replication slot
sh db01_create_replication_slot.sh
db01 is running...continuing
Successfully copied 130B (transferred 2.05kB) to db01:.

-- new day from page 298, Allowing access for the Replication User
-- cd into docker directory
cd docker

-- run the script to allow access for the replication user
sh db01_create_replication_slot.sh

 pg_create_physical_replication_slot 
-------------------------------------
 (rideshare_slot,)
(1 row)

-- see the replication slot that was created
docker exec -it db01 psql -U postgres -c \
  "SELECT slot_name, slot_type, active, restart_lsn FROM pg_replication_slots;"
   slot_name    | slot_type | active | restart_lsn 
----------------+-----------+--------+-------------
 rideshare_slot | physical  | f      | 

-- connect to db02 as postgres
docker exec --user postgres -it db02 /bin/bash

postgres@033a39162e4c:/$ 

-- run the below all together (had to comment out because of the formatting, but uncomment before running)
-- rm -rf /var/lib/postgresql/data/* && \

-- pg_basebackup --host db01 \
--   --username replication_user \
--   --pgdata /var/lib/postgresql/data \
--   --verbose \
--   --progress \
--   --wal-method stream \
--   --write-recovery-conf \
--   --slot=rideshare_slot

--   -- pg_basebackup: error: connection to server at "db01" (172.18.0.3), port 5432 failed: FATAL:  no pg_hba.conf entry for replication connection from host "172.18.0.2", user "replication_user", no encryption

-- make changes to the pg_hba_reset.sh script

-- run the new pg_hba_reset.sh file and reload PostgreSQL
sh pg_hba_reset.sh

Getting subnet for rideshare-net...
172.18.0.0/16
Generating pg_hba.conf file
# TYPE  DATABASE        USER            ADDRESS                 METHOD
# Replication
host    replication    replication_user    172.18.0.0/16    md5
local   all             all                                     trust
# IPv4 local connections:
host    all             all             127.0.0.1/32            trust
# IPv6 local connections:
host    all             all             ::1/128                 trust
host all all all scram-sha-256

Copy pg_hba.conf to db01
Successfully copied 442B (transferred 2.05kB) to db01:/var/lib/postgresql/data/.

-- reload PostgreSQL
docker exec db01 psql -U postgres -c \
  "SELECT pg_reload_conf();"
 pg_reload_conf 
----------------
 t
(1 row)

-- restart the docker container
docker start db02

-- try again!
-- connect to db02 as postgres
docker exec --user postgres -it db02 /bin/bash

-- run the below all together (had to comment out because of the formatting, but uncomment before running)
-- rm -rf /var/lib/postgresql/data/* && \

-- pg_basebackup --host db01 \
--   --username replication_user \
--   --pgdata /var/lib/postgresql/data \
--   --verbose \
--   --progress \
--   --wal-method stream \
--   --write-recovery-conf \
--   --slot=rideshare_slot

pg_basebackup: initiating base backup, waiting for checkpoint to complete
pg_basebackup: checkpoint completed
pg_basebackup: write-ahead log start point: 0/4000028 on timeline 1
pg_basebackup: starting background WAL receiver
23217/23217 kB (100%), 1/1 tablespace                                         
pg_basebackup: write-ahead log end point: 0/4000100
pg_basebackup: waiting for background process to finish streaming ...
pg_basebackup: syncing data to disk ...
pg_basebackup: renaming backup_manifest.tmp to backup_manifest
pg_basebackup: base backup completed

-- restart the docker container
docker start db02
db02

-- Confirm replication from db01
docker exec db01 psql -U postgres -c \
  "SELECT client_addr, state, sync_state FROM pg_stat_replication;"
 client_addr |   state   | sync_state 
-------------+-----------+------------
 172.18.0.2  | streaming | async
(1 row)
-- see the state of the replication slot that was created
docker exec db01 psql -U postgres -c \
  "SELECT slot_name, active, restart_lsn FROM pg_replication_slots;"

  slot_name    | active | restart_lsn 
----------------+--------+-------------
  rideshare_slot | t      | 0/5000148
(1 row)

-- check the logs for db02
docker logs -f db02

2026-11-30 15:37:05.723 UTC [1] LOG:  starting PostgreSQL 16.1 (Debian 16.1-1.pgdg120+1) on aarch64-unknown-linux-gnu, compiled by gcc (Debian 12.2.0-14) 12.2.0, 64-bit
2026-11-30 15:37:05.723 UTC [1] LOG:  listening on IPv4 address "0.0.0.0", port 5432
2026-11-30 15:37:05.723 UTC [1] LOG:  listening on IPv6 address "::", port 5432
2026-11-30 15:37:05.726 UTC [1] LOG:  listening on Unix socket "/var/run/postgresql/.s.PGSQL.5432"
2026-11-30 15:37:05.734 UTC [30] LOG:  database system was interrupted; last known up at 2026-11-30 14:18:09 UTC
2026-11-30 15:37:06.120 UTC [30] LOG:  entering standby mode
2026-11-30 15:37:06.128 UTC [30] LOG:  redo starts at 0/4000028
2026-11-30 15:37:06.129 UTC [30] LOG:  consistent recovery state reached at 0/4000100
2026-11-30 15:37:06.129 UTC [1] LOG:  database system is ready to accept read-only connections
2026-11-30 15:37:06.129 UTC [30] LOG:  invalid record length at 0/5000060: expected at least 24, got 0
2026-11-30 15:37:06.142 UTC [31] LOG:  started streaming WAL from primary at 0/5000000 on timeline 1
2026-11-30 15:42:05.839 UTC [28] LOG:  restartpoint starting: time
2026-11-30 15:42:05.851 UTC [28] LOG:  restartpoint complete: wrote 1 buffers (0.0%); 0 WAL file(s) added, 0 removed, 1recycled; write=0.003 s, sync=0.001 s, total=0.013 s; sync files=0, longest=0.000 s, average=0.000 s; distance=16384 kB, estimate=16384 kB; lsn=0/5000098, redo lsn=0/5000060
2026-11-30 15:42:05.851 UTC [28] LOG:  recovery restart point at 0/5000060

-- new day from page 300
-- connect to db02
docker exec --user postgres -it db02 psql
postgres=# 

-- try to create a new table
CREATE TABLE surfers (id INT);
ERROR:  cannot execute CREATE TABLE in a read-only transaction

-- verify that replication is working from db01 to db02
-- connect to db01 in a new terminal
docker exec --user postgres -it db01 psql
-- try to create a new table
CREATE TABLE surfers (id INT);
CREATE TABLE

-- in db02, verify that the table was created
\dt surfers
          List of relations
 Schema |  Name   | Type  |  Owner   
--------+---------+-------+----------
 public | surfers | table | postgres
(1 row)

-- insert a surfer on db01
INSERT INTO surfers (id) VALUES (1);

-- in db02, verify that the surfer was replicated
SELECT * FROM surfers;

-- delete a surfer on db01
DELETE FROM surfers WHERE id = 1;

-- in db02, verify that the surfer was deleted
SELECT * FROM surfers;

-- new day from page 302
-- connect to db02
docker exec --user postgres -it db02 psql
postgres=# 

-- new day from page 303
-- confirm which databases are on db01
docker exec db01 psql -U postgres -d postgres -c '\l'

                                                      List of databases
   Name    |  Owner   | Encoding | Locale Provider |  Collate   |   Ctype    | ICU Locale | ICU Rules |   Access privileges   
-----------+----------+----------+-----------------+------------+------------+------------+-----------+-----------------------
 postgres  | postgres | UTF8     | libc            | en_US.utf8 | en_US.utf8 |            |           | 
 template0 | postgres | UTF8     | libc            | en_US.utf8 | en_US.utf8 |            |           | =c/postgres          +
           |          |          |                 |            |            |            |           | postgres=CTc/postgres
 template1 | postgres | UTF8     | libc            | en_US.utf8 | en_US.utf8 |            |           | =c/postgres          +
           |          |          |                 |            |            |            |           | postgres=CTc/postgres
(3 rows)

-- command are in /docker/dump_rideshare_local_to_db01.sh
-- # Copy Rideshare db/setup.sh to db01
-- # including all the supporting SQL files
docker exec -it db01 mkdir db
docker cp db db01:.
Successfully copied 81.3kB (transferred 167kB) to db01:.

docker exec --env DB_URL="$DB_URL" \
  --env RIDESHARE_DB_PASSWORD="$RIDESHARE_DB_PASSWORD" \
  db01 sh -c "/setup.sh"

sh: 1: /setup.sh: not found

docker exec --env DB_URL="$DB_URL" \
  --env RIDESHARE_DB_PASSWORD="$RIDESHARE_DB_PASSWORD" \
  db01 sh -c "/db/setup.sh"

Error: 'RIDESHARE_DB_PASSWORD' not set, can't continue.

export RIDESHARE_DB_PASSWORD="$(openssl rand -hex 12)" 

docker exec --env DB_URL="$DB_URL" \
  --env RIDESHARE_DB_PASSWORD="$RIDESHARE_DB_PASSWORD" \
  db01 sh -c "/db/setup.sh"
-- Error: 'DB_URL' not set, can't continue.
-- This is the connection to your instance, using a superuser like 'postgres'.
-- The password for 'postgres' is also 'postgres'
-- Connect to the 'postgres' database to issue these commands

-- See: db/setup.sh
-- Run: export DB_URL='postgres://postgres:@localhost:5432/postgres'

export DB_URL='postgres://postgres:@localhost:5432/postgres'

CREATE ROLE owner
  LOGIN
  ENCRYPTED PASSWORD :'password_to_save' -- https://stackoverflow.com/a/72985243/126688
  CONNECTION LIMIT 10;
CREATE ROLE
ALTER ROLE owner SET statement_timeout = 20000;
ALTER ROLE
ALTER ROLE owner SET lock_timeout = 3000;
ALTER ROLE
CREATE ROLE readwrite_users NOLOGIN;
CREATE ROLE
CREATE ROLE readonly_users NOLOGIN;
CREATE ROLE
-- https://tightlycoupled.io/my-goto-postgres-configuration-for-web-services/
--
CREATE ROLE app WITH
  LOGIN
  ENCRYPTED PASSWORD :'password_to_save' -- https://stackoverflow.com/a/72985243/126688
  CONNECTION LIMIT 90 -- because of postgres default of 100
  IN ROLE readwrite_users;
CREATE ROLE
ALTER ROLE app SET statement_timeout = 1000;
ALTER ROLE
ALTER ROLE app SET lock_timeout = 750;
ALTER ROLE
-- v9.6+
ALTER ROLE app SET idle_in_transaction_session_timeout = 1000;
ALTER ROLE
ALTER ROLE app SET search_path = rideshare;
ALTER ROLE
-- A login role
-- https://www.crunchydata.com/blog/creating-a-read-only-postgres-user
CREATE ROLE app_readonly
  LOGIN
  ENCRYPTED PASSWORD :'password_to_save'
  CONNECTION LIMIT 3;
CREATE ROLE
CREATE DATABASE rideshare_development
WITH OWNER owner
ENCODING UTF8;
CREATE DATABASE
-- LC_COLLATE 'en_US.UTF-8'
-- LC_CTYPE 'en_US.UTF-8';
\c rideshare_development
You are now connected to database "rideshare_development" as user "postgres".
REVOKE ALL ON DATABASE rideshare_development FROM PUBLIC;
REVOKE
DROP SCHEMA public;
DROP SCHEMA
\c rideshare_development
You are now connected to database "rideshare_development" as user "postgres".
SET ROLE owner;
SET
CREATE SCHEMA rideshare;
CREATE SCHEMA
RESET ROLE;
RESET
-- set up owner earlier:
-- https://tightlycoupled.io/my-goto-postgres-configuration-for-web-services/
ALTER ROLE owner SET search_path TO rideshare;
ALTER ROLE
SET search_path TO rideshare;
SET
\c rideshare_development
You are now connected to database "rideshare_development" as user "postgres".
GRANT CONNECT ON DATABASE rideshare_development TO readwrite_users;
GRANT
GRANT TEMPORARY ON DATABASE rideshare_development TO readwrite_users;
GRANT
GRANT CONNECT ON DATABASE rideshare_development TO readonly_users;
GRANT
GRANT CONNECT ON DATABASE rideshare_development TO app_readonly;
GRANT
\c rideshare_development
You are now connected to database "rideshare_development" as user "postgres".
GRANT USAGE ON SCHEMA rideshare TO readwrite_users;
GRANT
GRANT USAGE ON SCHEMA rideshare TO readonly_users;
GRANT
-- Not needed, but being explicit helps with \dn+
GRANT CREATE, USAGE ON SCHEMA rideshare TO owner;
GRANT
-- Grants for app_readonly
GRANT USAGE ON SCHEMA rideshare TO app_readonly;
GRANT
GRANT SELECT ON ALL TABLES IN SCHEMA rideshare TO app_readonly;
GRANT
GRANT USAGE ON ALL SEQUENCES IN SCHEMA rideshare TO app_readonly;
GRANT
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA rideshare TO app_readonly;
GRANT
-- Use pg_read_all_data instead of using Default Privileges
GRANT pg_read_all_data TO app_readonly;
GRANT ROLE
-- Needed for: SHOW data_directory;
-- export PGDATA="$(psql $DATABASE_URL -c 'SHOW data_directory' --tuples-only)"
GRANT pg_read_all_settings TO owner;
GRANT ROLE
GRANT pg_read_all_data TO owner;
GRANT ROLE
GRANT pg_read_all_stats TO owner;
GRANT ROLE
-- https://tightlycoupled.io/my-goto-postgres-configuration-for-web-services/
-- Schema default privileges
-- readwrite role
--
\c rideshare_development
You are now connected to database "rideshare_development" as user "postgres".
ALTER DEFAULT PRIVILEGES
  FOR ROLE owner
  IN SCHEMA rideshare
  GRANT SELECT, INSERT, UPDATE, DELETE
  ON TABLES
  TO readwrite_users;
ALTER DEFAULT PRIVILEGES
ALTER DEFAULT PRIVILEGES
  FOR ROLE owner
  IN SCHEMA rideshare
  GRANT USAGE, SELECT, UPDATE
  ON SEQUENCES
  TO readwrite_users;
ALTER DEFAULT PRIVILEGES
ALTER DEFAULT PRIVILEGES
  FOR ROLE owner
  IN SCHEMA rideshare
  GRANT EXECUTE
  ON FUNCTIONS
  TO readwrite_users;
ALTER DEFAULT PRIVILEGES
ALTER DEFAULT PRIVILEGES
  FOR ROLE owner
  IN SCHEMA rideshare
  GRANT USAGE
  ON TYPES
  TO readwrite_users;
ALTER DEFAULT PRIVILEGES
-- Schema
-- readonly role
--
\c rideshare_development
You are now connected to database "rideshare_development" as user "postgres".
ALTER DEFAULT PRIVILEGES
  FOR ROLE owner
  IN SCHEMA rideshare
  GRANT SELECT
  ON TABLES
  TO readonly_users;
ALTER DEFAULT PRIVILEGES
ALTER DEFAULT PRIVILEGES
  FOR ROLE owner
  IN SCHEMA rideshare
  GRANT USAGE, SELECT
  ON SEQUENCES
  TO readonly_users;
ALTER DEFAULT PRIVILEGES
ALTER DEFAULT PRIVILEGES
  FOR ROLE owner
  IN SCHEMA rideshare
  GRANT EXECUTE
  ON FUNCTIONS
  TO readonly_users;
ALTER DEFAULT PRIVILEGES
ALTER DEFAULT PRIVILEGES
  FOR ROLE owner
  IN SCHEMA rideshare
  GRANT USAGE
  ON TYPES
  TO readonly_users;
ALTER DEFAULT PRIVILEGES
--
-- tables, sequences, functions, types, schemas
--
\c rideshare_development
You are now connected to database "rideshare_development" as user "postgres".
ALTER DEFAULT PRIVILEGES
  FOR ROLE owner
  REVOKE ALL PRIVILEGES
  ON TABLES
  FROM PUBLIC;
ALTER DEFAULT PRIVILEGES
ALTER DEFAULT PRIVILEGES
  FOR ROLE owner
  REVOKE ALL PRIVILEGES
  ON SEQUENCES
  FROM PUBLIC;
ALTER DEFAULT PRIVILEGES
ALTER DEFAULT PRIVILEGES
  FOR ROLE owner
  REVOKE ALL PRIVILEGES
  ON FUNCTIONS
  FROM PUBLIC;
ALTER DEFAULT PRIVILEGES
ALTER DEFAULT PRIVILEGES
  FOR ROLE owner
  REVOKE ALL PRIVILEGES
  ON TYPES
  FROM PUBLIC;
ALTER DEFAULT PRIVILEGES
ALTER DEFAULT PRIVILEGES
  FOR ROLE owner
  REVOKE ALL PRIVILEGES
  ON SCHEMAS
  FROM PUBLIC;
ALTER DEFAULT PRIVILEGES
Add to ~/.pgpass
chmod ~/.pgpass

DONE! 🎉
Notes:
Make sure 'graphviz' is installed: 'brew install graphviz'

Next: run 'bin/rails db:migrate' to apply pending migrations

If you ran as: 'sh db/setup.sh 2>&1 | tee -a output.log'
Open the 'output.log' file and check for errors

The ~/.pgpass file was generated or new values were added to it.

Set the 'DATABASE_URL' env var, which you can find in the .env file:
To set it in your terminal, run:

cat: .env: No such file or directory
export 

docker exec --user postgres -it db01 \
  psql -d rideshare_development

/l

                                                              List of databases
         Name          |  Owner   | Encoding | Locale Provider |  Collate   |   Ctype    | ICU Locale | ICU Rules |    Access privileges     
-----------------------+----------+----------+-----------------+------------+------------+------------+-----------+--------------------------
 postgres              | postgres | UTF8     | libc            | en_US.utf8 | en_US.utf8 |            |           | 
 rideshare_development | owner    | UTF8     | libc            | en_US.utf8 | en_US.utf8 |            |           | owner=CTc/owner         +
                       |          |          |                 |            |            |            |           | readwrite_users=Tc/owner+
                       |          |          |                 |            |            |            |           | readonly_users=c/owner  +
                       |          |          |                 |            |            |            |           | app_readonly=c/owner
 template0             | postgres | UTF8     | libc            | en_US.utf8 | en_US.utf8 |            |           | =c/postgres             +
                       |          |          |                 |            |            |            |           | postgres=CTc/postgres
 template1             | postgres | UTF8     | libc            | en_US.utf8 | en_US.utf8 |            |           | =c/postgres             +
                       |          |          |                 |            |            |            |           | postgres=CTc/postgres
(4 rows)

\c rideshare_development
# see schemas
\dn

# see tables
\dt

-- Did not find any relation named "rideshare.*".

-- in a new terminal
-- # Dump the local rideshare_development database into a file
-- pg_dump -U postgres \
  -h localhost rideshare_development > rideshare_dump.sql

  -- # Check the size
du -h rideshare_dump.sql
-- 2.8M    rideshare_dump.sql

# Restore rideshare_development from the file
# to db01
# Warning: this might take a few moments!
PGPASSWORD=postgres psql -U postgres \
  -h localhost \
  -p 54321 \
  -d rideshare_development < rideshare_dump.sql

SET
SET
SET
SET
SET
 set_config 
------------
 
(1 row)

SET
SET
SET
SET
ERROR:  schema "rideshare" already exists
ALTER SCHEMA
CREATE TYPE
ALTER TYPE
CREATE FUNCTION
ALTER FUNCTION
CREATE FUNCTION
ALTER FUNCTION
CREATE FUNCTION
ALTER FUNCTION
SET
SET
CREATE TABLE
ALTER TABLE
CREATE TABLE
ALTER TABLE
CREATE TABLE
ALTER TABLE
COMMENT
CREATE MATERIALIZED VIEW
ALTER MATERIALIZED VIEW
CREATE TABLE
ALTER TABLE
CREATE SEQUENCE
ALTER SEQUENCE
ALTER SEQUENCE
CREATE TABLE
ALTER TABLE
CREATE VIEW
ALTER VIEW
CREATE TABLE
ALTER TABLE
CREATE SEQUENCE
ALTER SEQUENCE
ALTER SEQUENCE
CREATE TABLE
ALTER TABLE
CREATE SEQUENCE
ALTER SEQUENCE
ALTER SEQUENCE
CREATE SEQUENCE
ALTER SEQUENCE
ALTER SEQUENCE
CREATE SEQUENCE
ALTER SEQUENCE
ALTER SEQUENCE
CREATE TABLE
ALTER TABLE
CREATE SEQUENCE
ALTER SEQUENCE
ALTER SEQUENCE
CREATE TABLE
ALTER TABLE
CREATE SEQUENCE
ALTER SEQUENCE
ALTER SEQUENCE
ALTER TABLE
ALTER TABLE
ALTER TABLE
ALTER TABLE
ALTER TABLE
ALTER TABLE
ALTER TABLE
COPY 1
COPY 2
COPY 56
COPY 25
COPY 1010
COPY 1000
COPY 20210
COPY 3
COPY 4
 setval 
--------
      2
(1 row)

 setval 
--------
     25
(1 row)

 setval 
--------
   1010
(1 row)

 setval 
--------
   1000
(1 row)

 setval 
--------
  20210
(1 row)

 setval 
--------
      3
(1 row)

 setval 
--------
      4
(1 row)

ALTER TABLE
ALTER TABLE
ALTER TABLE
ALTER TABLE
ALTER TABLE
ALTER TABLE
ALTER TABLE
ALTER TABLE
ALTER TABLE
ALTER TABLE
ALTER TABLE
CREATE INDEX
CREATE INDEX
CREATE INDEX
CREATE INDEX
CREATE INDEX
CREATE INDEX
CREATE INDEX
CREATE INDEX
CREATE INDEX
CREATE INDEX
CREATE INDEX
CREATE INDEX
CREATE INDEX
ALTER TABLE
ALTER TABLE
ALTER TABLE
ALTER TABLE
ALTER TABLE
ALTER TABLE
ALTER TABLE
ALTER TABLE
GRANT
GRANT
GRANT
REVOKE
GRANT
GRANT
REVOKE
GRANT
GRANT
REVOKE
GRANT
GRANT
REVOKE
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
GRANT
ALTER DEFAULT PRIVILEGES
ALTER DEFAULT PRIVILEGES
ALTER DEFAULT PRIVILEGES
ALTER DEFAULT PRIVILEGES
ALTER DEFAULT PRIVILEGES
ALTER DEFAULT PRIVILEGES
ALTER DEFAULT PRIVILEGES
ALTER DEFAULT PRIVILEGES
ALTER DEFAULT PRIVILEGES
ALTER DEFAULT PRIVILEGES
REFRESH MATERIALIZED VIEW

-- connect again and check the state of things
docker exec --user postgres -it db01 \
  psql -U owner -d rideshare_development

-- check if the tables are there are now
\dt
                List of relations
  Schema   |         Name         | Type  | Owner 
-----------+----------------------+-------+-------
 rideshare | ar_internal_metadata | table | owner
 rideshare | locations            | table | owner
 rideshare | schema_migrations    | table | owner
 rideshare | trip_positions       | table | owner
 rideshare | trip_requests        | table | owner
 rideshare | trips                | table | owner
 rideshare | users                | table | owner
 rideshare | vehicle_reservations | table | owner
 rideshare | vehicles             | table | owner
(9 rows)

-- check that everything was copied over to db02
docker exec --user postgres -it db02 psql -U owner -d rideshare_development

\dt
                List of relations
  Schema   |         Name         | Type  | Owner 
-----------+----------------------+-------+-------
 rideshare | ar_internal_metadata | table | owner
 rideshare | locations            | table | owner
 rideshare | schema_migrations    | table | owner
 rideshare | trip_positions       | table | owner
 rideshare | trip_requests        | table | owner
 rideshare | trips                | table | owner
 rideshare | users                | table | owner
 rideshare | vehicle_reservations | table | owner
 rideshare | vehicles             | table | owner
(9 rows)

-- uncomment lines in app/models/application_record.rb
-- Copy the contents of config/database-multiple.sample.yml from Rideshare, overwriting the existing config/database.yml.
-- change to database_tasks: false

-- in a new terminal
bin/rails db
-- Since you’re not specifying the primary or replica, Active Record picks the first configuration.
-- This means that instead of connecting to rideshare_development on localhost, the command connects to db01.

bin/rails db --database rideshare_replica --include-password
psql (16.15 (Homebrew))
Type "help" for help.

rideshare_development=# \conninfo
You are connected to database "rideshare_development" as user "scan" via socket in "/tmp" at port "5432".
-- this isn't what it should be

source db/env_vars_sample.sh                                

➜  rideshare git:(chapter_13) ✗ bin/rails db --database rideshare_replica --include-password
psql (16.15 (Homebrew), server 16.1 (Debian 16.1-1.pgdg120+1))
Type "help" for help.

rideshare_development=# \conninfo
You are connected to database "rideshare_development" as user "postgres" on host "localhost" (address "127.0.0.1") at port "54322".
rideshare_development=# 

-- created .env with the correct values

bin/rails db --database rideshare_replica --include-password
[dotenv] Loaded .env
psql (16.15 (Homebrew), server 16.1 (Debian 16.1-1.pgdg120+1))
Type "help" for help.

rideshare_development=# \conninfo
You are connected to database "rideshare_development" as user "postgres" on host "localhost" (address "127.0.0.1") at port "54322".
rideshare_development=# 

bin/rails db --database rideshare --include-password 
[dotenv] Loaded .env
psql (16.15 (Homebrew), server 16.1 (Debian 16.1-1.pgdg120+1))
Type "help" for help.

rideshare_development=# \conninfo
You are connected to database "rideshare_development" as user "postgres" on host "localhost" (address "127.0.0.1") at port "54321".

-- example of using the reading role.
@trips = ActiveRecord::Base.connected_to(role: :reading) do
  Trip.completed
      .includes(:driver, { trip_request: :rider })
      .joins(trip_request: :rider)
      .where(users: { id: params[:rider_id] })
      .load
end

-- new day from page 308
bin/rails g active_record:multi_db

-- uncomment lines 
Rails.application.configure do
  config.active_record.database_selector = { delay: 2.seconds }
  config.active_record.database_resolver = ActiveRecord::Middleware::DatabaseSelector::Resolver
  config.active_record.database_resolver_context = ActiveRecord::Middleware::DatabaseSelector::Resolver::Session
end

-- start a rails console  
bin/rails console

-- check the role of the connection
%i[writing reading].each do |role|
  ApplicationRecord.connected_to(role: role) do
    info = ApplicationRecord.connection.select_one(<<~SQL)
      SELECT inet_server_addr()::text AS server,
             inet_server_port() AS port,
             current_database() AS database,
             pg_is_in_recovery() AS is_replica
    SQL

    puts "#{role}: #{info.inspect}"
  end
end

writing: {
  "server"=>"172.18.0.3/32",
  "port"=>5432,
  "database"=>"rideshare_development",
  "is_replica"=>false
}
reading: {
  "server"=>"172.18.0.2/32",
  "port"=>5432,
  "database"=>"rideshare_development",
  "is_replica"=>true
}
=> [:writing, :reading]

-- add this to app/controllers/api_controller.rb
before_action do
  info = ApplicationRecord.connection.select_one(<<~SQL)
    SELECT inet_server_addr()::text AS server,
           pg_is_in_recovery() AS is_replica
  SQL

  Rails.logger.info(
    "DB ROUTING method=#{request.request_method} " \
    "role=#{ApplicationRecord.current_role} target=#{info.inspect}"
  )
end

-- in the terminal
env -u BUNDLE_PATH -u GEM_SPEC_CACHE bin/rails server

-- in a second terminal
COOKIE_JAR=$(mktemp)

request() {
  curl -sS \
    -b "$COOKIE_JAR" \
    -c "$COOKIE_JAR" \
    -o /dev/null \
    -w '%{http_code}\n' \
    "$@"
}

-- still in second terminal, test a get request
request http://localhost:3000/api/trips

-- Started GET "/api/trips" for ::1 at 2026-12-17 08:56:31 +0000
-- Processing by Api::TripsController#index as */*
--    (7.8ms)  SELECT inet_server_addr()::text AS server,
--        pg_is_in_recovery() AS is_replica

--   ↳ app/controllers/api_controller.rb:5:in `block in <class:ApiController>'
-- DB ROUTING method=GET role=reading target={"server"=>"172.18.0.2/32", "is_replica"=>true}
--   Trip Load (20.2ms)  SELECT "trips".* FROM "trips"
--   ↳ app/controllers/api/trips_controller.rb:17:in `index'
-- Completed 200 OK in 184ms (Views: 152.3ms | ActiveRecord: 27.9ms (2 queries, 0 cached) | GC: 13.9ms)

-- still in second terminal, test a post + get request
request \
  -H 'Content-Type: application/json' \
  -d '{"email":"routing-check@example.invalid","password":"invalid"}' \
  http://localhost:3000/auth/login &&
request http://localhost:3000/api/trips

-- Started POST "/auth/login" for ::1 at 2026-12-17 09:05:30 +0000
-- Processing by AuthenticationController#login as */*
--   Parameters: {"email"=>"routing-check@example.invalid", "password"=>"[FILTERED]", "authentication"=>{"email"=>"routing-check@example.invalid", "password"=>"[FILTERED]"}}
--    (68.9ms)  SELECT inet_server_addr()::text AS server,
--        pg_is_in_recovery() AS is_replica

--   ↳ app/controllers/api_controller.rb:5:in `block in <class:ApiController>'
-- DB ROUTING method=POST role=writing target={"server"=>"172.18.0.3/32", "is_replica"=>false}
-- Unpermitted parameter: :authentication. Context: { controller: AuthenticationController, action: login, request: #<ActionDispatch::Request:0x000000010bf48858>, params: {"email"=>"routing-check@example.invalid", "password"=>"[FILTERED]", "controller"=>"authentication", "action"=>"login", "authentication"=>{"email"=>"routing-check@example.invalid", "password"=>"[FILTERED]"}} }
--   User Load (6.5ms)  SELECT "users".* FROM "users" WHERE "users"."email" = $1 LIMIT $2  [["email", "routing-check@example.invalid"], ["LIMIT", 1]]
--   ↳ app/controllers/authentication_controller.rb:8:in `login'
-- Completed 401 Unauthorized in 119ms (Views: 0.7ms | ActiveRecord: 103.4ms (2 queries, 0 cached) | GC: 0.3ms)


-- Started GET "/api/trips" for ::1 at 2026-12-17 09:05:31 +0000
-- Processing by Api::TripsController#index as */*
--    (0.8ms)  SELECT inet_server_addr()::text AS server,
--        pg_is_in_recovery() AS is_replica

--   ↳ app/controllers/api_controller.rb:5:in `block in <class:ApiController>'
-- DB ROUTING method=GET role=writing target={"server"=>"172.18.0.3/32", "is_replica"=>false}
--   Trip Load (13.9ms)  SELECT "trips".* FROM "trips"
--   ↳ app/controllers/api/trips_controller.rb:17:in `index'
-- Completed 200 OK in 74ms (Views: 58.8ms | ActiveRecord: 14.7ms (2 queries, 0 cached) | GC: 11.8ms)

-- All works as expected!





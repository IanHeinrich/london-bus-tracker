BEGIN;

--
-- ACTION CREATE TABLE
--
CREATE TABLE "live_poller_lease" (
    "id" bigserial PRIMARY KEY,
    "name" text NOT NULL,
    "holder" text NOT NULL,
    "expiresAt" timestamp without time zone NOT NULL
);

-- Indexes
CREATE UNIQUE INDEX "live_poller_lease_name_idx" ON "live_poller_lease" USING btree ("name");


--
-- MIGRATION VERSION FOR bustracker
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('bustracker', '20261206130008782', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20261206130008782', "timestamp" = now();

--
-- MIGRATION VERSION FOR serverpod
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('serverpod', '20260416151914983-insights-perf', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20260416151914983-insights-perf', "timestamp" = now();


COMMIT;

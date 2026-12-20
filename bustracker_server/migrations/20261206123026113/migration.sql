BEGIN;

--
-- ACTION CREATE TABLE
--
CREATE TABLE "bus_line" (
    "id" bigserial PRIMARY KEY,
    "lineId" text NOT NULL,
    "name" text NOT NULL,
    "updatedAt" timestamp without time zone NOT NULL
);

-- Indexes
CREATE UNIQUE INDEX "bus_line_line_id_idx" ON "bus_line" USING btree ("lineId");

--
-- ACTION CREATE TABLE
--
CREATE TABLE "bus_stop" (
    "id" bigserial PRIMARY KEY,
    "naptanId" text NOT NULL,
    "name" text NOT NULL,
    "stopLetter" text,
    "towards" text,
    "lat" double precision NOT NULL,
    "lon" double precision NOT NULL,
    "updatedAt" timestamp without time zone NOT NULL
);

-- Indexes
CREATE UNIQUE INDEX "bus_stop_naptan_id_idx" ON "bus_stop" USING btree ("naptanId");
CREATE INDEX "bus_stop_lat_lon_idx" ON "bus_stop" USING btree ("lat", "lon");

--
-- ACTION CREATE TABLE
--
CREATE TABLE "route_shape" (
    "id" bigserial PRIMARY KEY,
    "lineId" text NOT NULL,
    "direction" text NOT NULL,
    "points" json NOT NULL,
    "stopNaptanIds" json NOT NULL,
    "version" text NOT NULL,
    "updatedAt" timestamp without time zone NOT NULL
);

-- Indexes
CREATE UNIQUE INDEX "route_shape_line_direction_idx" ON "route_shape" USING btree ("lineId", "direction");


--
-- MIGRATION VERSION FOR bustracker
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('bustracker', '20261206123026113', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20261206123026113', "timestamp" = now();

--
-- MIGRATION VERSION FOR serverpod
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('serverpod', '20260416151914983-insights-perf', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20260416151914983-insights-perf', "timestamp" = now();


COMMIT;

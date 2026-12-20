BEGIN;

--
-- ACTION CREATE TABLE
--
CREATE TABLE "traffic_camera" (
    "id" bigserial PRIMARY KEY,
    "cameraId" text NOT NULL,
    "name" text NOT NULL,
    "view" text,
    "lat" double precision NOT NULL,
    "lon" double precision NOT NULL,
    "available" boolean NOT NULL,
    "imageUrl" text,
    "videoUrl" text,
    "updatedAt" timestamp without time zone NOT NULL
);

-- Indexes
CREATE UNIQUE INDEX "traffic_camera_camera_id_idx" ON "traffic_camera" USING btree ("cameraId");
CREATE INDEX "traffic_camera_lat_lon_idx" ON "traffic_camera" USING btree ("lat", "lon");


--
-- MIGRATION VERSION FOR bustracker
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('bustracker', '20261213002010551', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20261213002010551', "timestamp" = now();

--
-- MIGRATION VERSION FOR serverpod
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('serverpod', '20260416151914983-insights-perf', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20260416151914983-insights-perf', "timestamp" = now();


COMMIT;

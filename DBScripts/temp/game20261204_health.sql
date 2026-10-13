-- A player's base mends: a hundredth of its most health a minute, from the
-- last time its damage was worked out (User."HealthLostAt", User.LostBy), so a
-- base raided to its last is whole again in at most 100 minutes. Every base
-- already hurt mends from the moment this runs. Without the column every read
-- of a player fails ("column "HealthLostAt" does not exist"), which is every
-- screen. Safe to run again.
ALTER TABLE public."User" ADD COLUMN IF NOT EXISTS "HealthLostAt" timestamp with time zone;
UPDATE public."User" SET "HealthLostAt" = now() WHERE "HealthLostAt" IS NULL AND "HealthLost" > 0;

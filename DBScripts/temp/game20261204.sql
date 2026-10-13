-- Treasure Maps, won on Diamond Friday: a treasure buried near a player's base
-- for them and their alliance to dig up (TreasureSite), up to twenty claims of
-- the same find (TreasureClaim), and the maps each place of the event's week won
-- (EventReward."TreasureMaps"). Without them every read of the event rewards and
-- every Treasure Map used fails ("column ... does not exist" / "relation ...
-- does not exist"). Safe to run again, and on a world that already has the
-- first shape of TreasureSite (one claimer a treasure).
ALTER TABLE public."EventReward" ADD COLUMN IF NOT EXISTS "TreasureMaps" integer NOT NULL DEFAULT 0;

CREATE TABLE IF NOT EXISTS public."TreasureSite"
(
    "Id" character varying(36) NOT NULL,
    "OwnerId" character(36) NOT NULL,
    "X" double precision NOT NULL,
    "Y" double precision NOT NULL,
    "Created" timestamp without time zone NOT NULL DEFAULT (now() AT TIME ZONE 'utc'),
    "Expires" timestamp without time zone NOT NULL,
    "Find" integer NOT NULL DEFAULT 0,
    "Claims" integer NOT NULL DEFAULT 0,
    CONSTRAINT treasuresite_pkey PRIMARY KEY ("Id"),
    CONSTRAINT treasuresite_owner_fkey FOREIGN KEY ("OwnerId")
        REFERENCES public."User" ("Id")
        ON DELETE CASCADE
);

ALTER TABLE public."TreasureSite" ADD COLUMN IF NOT EXISTS "Find" integer NOT NULL DEFAULT 0;
ALTER TABLE public."TreasureSite" ADD COLUMN IF NOT EXISTS "Claims" integer NOT NULL DEFAULT 0;
ALTER TABLE public."TreasureSite" DROP COLUMN IF EXISTS "ClaimedBy";
ALTER TABLE public."TreasureSite" DROP COLUMN IF EXISTS "ClaimedAt";
ALTER TABLE public."TreasureSite" DROP COLUMN IF EXISTS "Loot";

CREATE INDEX IF NOT EXISTS idx_treasuresite_ownerid ON public."TreasureSite" ("OwnerId");

-- One player's dig of one treasure: each player may dig a treasure once, and
-- the treasure is spent after TreasureSite."Claims" reaches twenty.
CREATE TABLE IF NOT EXISTS public."TreasureClaim"
(
    "SiteId" character varying(36) NOT NULL,
    "UserId" character(36) NOT NULL,
    "ClaimedAt" timestamp without time zone NOT NULL,
    "Loot" text NOT NULL DEFAULT '',
    CONSTRAINT treasureclaim_pkey PRIMARY KEY ("SiteId", "UserId"),
    CONSTRAINT treasureclaim_site_fkey FOREIGN KEY ("SiteId")
        REFERENCES public."TreasureSite" ("Id") ON DELETE CASCADE,
    CONSTRAINT treasureclaim_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id") ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_treasureclaim_userid ON public."TreasureClaim" ("UserId");

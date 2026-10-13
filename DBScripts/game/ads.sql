-- ads.sql: the changes of 2026-11-24 for rewarded ads to a world's database (game_0,
-- and every world made from game.sql), for one made before them. game.sql
-- itself already has every one of them, so a new world needs none of this.
-- Each only adds, and is safe to run again.

-- Rewarded ads Google says were watched, written by AdMob's server-side
-- verification callback (AdVerification, in the API, at /api/ads/verify) and
-- used up by the reward each was for while Ads:Verify is on. Without this table
-- every callback fails to be written down, and with Ads:Verify on every ad's
-- reward is refused.
CREATE TABLE IF NOT EXISTS public."AdReward"
(
    "TransactionId" text COLLATE pg_catalog."default" NOT NULL,
    "UserId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Placement" text COLLATE pg_catalog."default" NOT NULL,
    "AdUnit" text COLLATE pg_catalog."default" NOT NULL DEFAULT '',
    "Created" timestamp with time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "UsedAt" timestamp with time zone,
    CONSTRAINT adreward_pkey PRIMARY KEY ("TransactionId"),
    CONSTRAINT adreward_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id")
        ON DELETE CASCADE
)
TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."AdReward"
    OWNER to postgres;

CREATE INDEX IF NOT EXISTS idx_adreward_unused ON public."AdReward" ("UserId", "Placement", "Created");

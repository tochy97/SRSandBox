-- game20261204_freebies.sql: the shop's Freebies tab (FreebieMutations) for a
-- world's database made before it. game.sql already has it, so a new world needs
-- none of this. Adds only, and is safe to run again. Without the table, opening
-- the Freebies tab and every claim fail ("relation "FreebieClaim" does not exist").

---- Table: public.FreebieClaim
--
-- What each player has taken of the shop's Freebies today (FreebieMutations):
-- one row a player and pack, saying whether the day's free pack and the extra
-- one an ad pays for have been taken. "Day" is the UTC day they are for; the
-- first claim of a new day rolls the row over.

CREATE TABLE IF NOT EXISTS public."FreebieClaim"
(
    "UserId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Pack" text COLLATE pg_catalog."default" NOT NULL,
    "Day" timestamp with time zone NOT NULL,
    "FreeTaken" boolean NOT NULL DEFAULT false,
    "AdTaken" boolean NOT NULL DEFAULT false,
    CONSTRAINT freebieclaim_pkey PRIMARY KEY ("UserId", "Pack"),
    CONSTRAINT freebieclaim_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id")
        ON DELETE CASCADE
)
TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."FreebieClaim"
    OWNER to postgres;


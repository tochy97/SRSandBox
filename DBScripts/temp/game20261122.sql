-- game20261122.sql: the changes of 2026-11-22 to a world's database (game_0,
-- and every world made from game.sql), for one made before them. game.sql
-- itself already has every one of them, so a new world needs none of this.
-- Each only adds, and is safe to run again.

-- A fight walked out of, filed as a loss with the battle as it stood
-- (ArmyCombatStats.Forfeit, which game.sql already has). Here for a world that
-- never had it added: without it every fight the server files fails to save,
-- simCombat's among them ("column "Forfeit" does not exist").
ALTER TABLE public."ArmyCombatStats" ADD COLUMN IF NOT EXISTS "Forfeit" boolean NOT NULL DEFAULT false;

-- The white flag (Shield, in the API): until when one flies over a player's
-- base, nobody attacking it while it does; and when they last attacked another
-- player, which holds a new flag off for half an hour. Both null to begin with:
-- no flag up, and no attack to wait out.
ALTER TABLE public."User" ADD COLUMN IF NOT EXISTS "ShieldUntil" timestamp with time zone;
ALTER TABLE public."User" ADD COLUMN IF NOT EXISTS "PlayerAttackAt" timestamp with time zone;

-- Where a march's place stood when it set out, so the walk there and home is
-- drawn from where the heroes were sent whatever becomes of the place (a base
-- overrun and moved, a camp pitched elsewhere). Null on the marches already
-- out, which the map draws off the place as it stands, as before.
ALTER TABLE public."March" ADD COLUMN IF NOT EXISTS "TargetX" double precision;
ALTER TABLE public."March" ADD COLUMN IF NOT EXISTS "TargetY" double precision;

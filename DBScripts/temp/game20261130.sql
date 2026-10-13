-- game20261130.sql: the changes of 2026-11-30 to a world's database (game_0,
-- and every world made from game.sql), for one made before them. game.sql
-- itself already has every one of them, so a new world needs none of this.
-- Each is safe to run again.

-- A hero's rarity: 'bronze', 'silver' or 'gold' (Hero.Rarity). It colours his
-- card and multiplies the share of his kind's stat he lends his party, once,
-- twice or three times (ArmyBuffs.Kinship). Every hero already on a world is
-- bronze, which is what the column's default makes him here; a world laid
-- afresh with GenerateServer.sql draws its holdings' by their level. Without
-- it, every read of a hero fails ("column "Rarity" does not exist"), which is
-- every army, every holding and every fight.
ALTER TABLE public."Hero" ADD COLUMN IF NOT EXISTS "Rarity" text NOT NULL DEFAULT 'bronze';

-- The six stores 64-bit (User.Gold and the rest): bigint, where they were
-- integer and stopped at 2,147,483,647, which a capital's last levels cost more
-- than and a gold Evolution Cup's ten billion diamonds could never have been
-- saved for. And what a sack takes, a share of them (Sack). Every figure is
-- kept as it is. Safe to run again: a column already bigint is left alone.
-- Without them, a store past what an integer holds fails to be written
-- ("integer out of range"), and the gold cup cannot be bought.
ALTER TABLE public."User" ALTER COLUMN "Gold" TYPE bigint;
ALTER TABLE public."User" ALTER COLUMN "Metal" TYPE bigint;
ALTER TABLE public."User" ALTER COLUMN "Food" TYPE bigint;
ALTER TABLE public."User" ALTER COLUMN "Wood" TYPE bigint;
ALTER TABLE public."User" ALTER COLUMN "Energy" TYPE bigint;
ALTER TABLE public."User" ALTER COLUMN "Diamond" TYPE bigint;
ALTER TABLE public."Sack" ALTER COLUMN "Gold" TYPE bigint;
ALTER TABLE public."Sack" ALTER COLUMN "Metal" TYPE bigint;
ALTER TABLE public."Sack" ALTER COLUMN "Food" TYPE bigint;
ALTER TABLE public."Sack" ALTER COLUMN "Wood" TYPE bigint;
ALTER TABLE public."Sack" ALTER COLUMN "Energy" TYPE bigint;

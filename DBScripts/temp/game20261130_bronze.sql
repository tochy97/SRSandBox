-- game20261130_bronze.sql: every hero on a world bronze (Hero.Rarity), players'
-- and holdings' alike, whatever he was. Run after game20261130.sql, which adds
-- the column. Safe to run again: it only ever writes bronze.
--
-- Adding the column already makes every hero then on the world bronze; this
-- is for a world that has had heroes drawn silver or gold since (by a
-- GenerateServer.sql run, or by hand) and wants them all brought back to
-- bronze. It lowers what a rarer hero lent his party (ArmyBuffs.Kinship) to
-- the base share.
UPDATE public."Hero" SET "Rarity" = 'bronze' WHERE "Rarity" IS DISTINCT FROM 'bronze';

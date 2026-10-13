-- The Game Tower starts over every week (a week ends with its Friday): the
-- Bridge Run begins again at bridge 1 for everyone and the 1v1's wins and
-- losses are counted from nothing (EventDays.ResetTowerWeek), so there is a new
-- ranking each week. These are the all-time records the reset leaves alone, which
-- the all-time boards and the Game Tower event's all-time standing read.
-- Without the columns every read of a player fails ("column ... does not exist").
-- Safe to run again, and to run on a world that already has the columns: the
-- all-time figures are raised to at least what the week has now, which they never
-- are under once filled, so nothing is ever lowered.
ALTER TABLE public."User" ADD COLUMN IF NOT EXISTS "StealRunBest" integer NOT NULL DEFAULT 0;
ALTER TABLE public."User" ADD COLUMN IF NOT EXISTS "DuelWinsAll" integer NOT NULL DEFAULT 0;
ALTER TABLE public."User" ADD COLUMN IF NOT EXISTS "DuelLossesAll" integer NOT NULL DEFAULT 0;

UPDATE public."User"
SET "StealRunBest" = GREATEST("StealRunBest", "StealRun"),
    "DuelWinsAll" = GREATEST("DuelWinsAll", "DuelWins"),
    "DuelLossesAll" = GREATEST("DuelLossesAll", "DuelLosses")
WHERE "StealRunBest" < "StealRun" OR "DuelWinsAll" < "DuelWins" OR "DuelLossesAll" < "DuelLosses";

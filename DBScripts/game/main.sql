-- The main database main the directory every world shares: the
-- accounts that sign in, the device tokens that let them back in without a
-- password, and for each the world their player lives in (Player.Server, a
-- game database by name such as game_0) and the id they were given there
-- (Player.UserId). The API reads it over the Accounts connection in
-- appsettings and builds it from this file where it is empty see Setup.
-- Run this against an empty database only; it drops and rebuilds every
-- table.

-- ********************** Functions **********************

-- FUNCTION: public.update_updated_column()

DROP FUNCTION IF EXISTS public.update_updated_column() CASCADE;

CREATE OR REPLACE FUNCTION public.update_updated_column()
    RETURNS trigger
    LANGUAGE 'plpgsql'
    COST 100
    VOLATILE NOT LEAKPROOF
AS $BODY$
BEGIN
    NEW.updated = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$BODY$;

ALTER FUNCTION public.update_updated_column()
    OWNER TO postgres;

-- ********************** Tables **********************

-- An account: who can sign in, and which world their player lives in. The
-- player is a "User" row in the world "Server" names a database, by its
-- name, such as game_0 so there is no foreign key from here to it, and
-- "UserId" is the id it was given there. A player made through Apple or
-- Google has no password at all, and "PasswordHash" is blank for them.

---- Table: public.Player

DROP TABLE IF EXISTS public."Player" CASCADE;

CREATE TABLE IF NOT EXISTS public."Player"
(
    "Id" character(36) COLLATE pg_catalog."default" NOT NULL,
    "UserId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Server" text COLLATE pg_catalog."default" NOT NULL DEFAULT '',
    "Name" text COLLATE pg_catalog."default" NOT NULL,
    "PasswordHash" character(60) COLLATE pg_catalog."default" NOT NULL,
    "Email" text COLLATE pg_catalog."default",
    -- Whether a code mailed to "Email" has come back see EmailCode below.
    "EmailVerified" boolean NOT NULL DEFAULT false,
    -- The Terms of Service and Privacy Policy accepted at registration: their
    -- version (Legal.Version in the API) and when. Null on an account made
    -- before there were terms to accept.
    "TermsVersion" text COLLATE pg_catalog."default",
    "TermsAcceptedAt" timestamp without time zone,
    "Gender" text COLLATE pg_catalog."default",
    "Dob" timestamp without time zone,
    created timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT player_pkey PRIMARY KEY ("Id"),
    CONSTRAINT player_email_key UNIQUE ("Email"),
    CONSTRAINT player_name_key UNIQUE ("Name")
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."Player"
    OWNER to postgres;

-- Trigger: player_updated_at

DROP TRIGGER IF EXISTS player_updated_at ON public."Player" CASCADE;

CREATE OR REPLACE TRIGGER player_updated_at
    BEFORE UPDATE
    ON public."Player"
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_column();

-- A way into a player's account through Apple's or Google's door: the
-- provider and what it calls the person, tied to the player it opens. A
-- player may hold one a provider beside the password they may or may not
-- have.

---- Table: public.Login

DROP TABLE IF EXISTS public."Login" CASCADE;

CREATE TABLE IF NOT EXISTS public."Login"
(
    "Provider" text COLLATE pg_catalog."default" NOT NULL,
    "Subject" text COLLATE pg_catalog."default" NOT NULL,
    "PlayerId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Email" text COLLATE pg_catalog."default",
    "Created" timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT login_pkey PRIMARY KEY ("Provider", "Subject"),
    CONSTRAINT login_player_fkey FOREIGN KEY ("PlayerId")
        REFERENCES public."Player" ("Id") ON DELETE CASCADE
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."Login"
    OWNER to postgres;

-- A device's standing way back in: the long-lived half of a session, kept
-- as a hash and spent on use see RefreshToken.cs.

---- Table: public.RefreshToken

DROP TABLE IF EXISTS public."RefreshToken" CASCADE;

CREATE TABLE IF NOT EXISTS public."RefreshToken"
(
    "Hash" character(64) COLLATE pg_catalog."default" NOT NULL,
    "PlayerId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "ExpiresAt" timestamp without time zone NOT NULL,
    "Created" timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "Revoked" boolean NOT NULL DEFAULT false,
    CONSTRAINT refreshtoken_pkey PRIMARY KEY ("Hash"),
    CONSTRAINT refreshtoken_player_fkey FOREIGN KEY ("PlayerId")
        REFERENCES public."Player" ("Id") ON DELETE CASCADE
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."RefreshToken"
    OWNER to postgres;

---- Table: public.BlacklistedToken

DROP TABLE IF EXISTS public."BlacklistedToken" CASCADE;

CREATE TABLE IF NOT EXISTS public."BlacklistedToken"
(
    "Jti" text COLLATE pg_catalog."default" NOT NULL,
    "ExpiresAt" timestamp without time zone NOT NULL,
    "Created" timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT blacklistedtokens_pkey PRIMARY KEY ("Jti")
)
TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."BlacklistedToken"
    OWNER to postgres;

-- A six-digit code mailed to a player: 'v' to verify their email, 'r' to set
-- a new password. Kept by its hash, good once, until "ExpiresAt", and for
-- five guesses see EmailCode.cs, and SMTP.md in the sandbox for the whole
-- round trip.

---- Table: public.EmailCode

DROP TABLE IF EXISTS public."EmailCode" CASCADE;

CREATE TABLE IF NOT EXISTS public."EmailCode"
(
    "Id" bigint GENERATED BY DEFAULT AS IDENTITY,
    "PlayerId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Purpose" character(1) COLLATE pg_catalog."default" NOT NULL,
    "Email" text COLLATE pg_catalog."default" NOT NULL,
    "Hash" character(64) COLLATE pg_catalog."default" NOT NULL,
    "ExpiresAt" timestamp without time zone NOT NULL,
    "Tries" integer NOT NULL DEFAULT 0,
    "Used" boolean NOT NULL DEFAULT false,
    "Created" timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT emailcode_pkey PRIMARY KEY ("Id"),
    CONSTRAINT emailcode_purpose_chk CHECK ("Purpose" IN ('v', 'r')),
    CONSTRAINT emailcode_player_fkey FOREIGN KEY ("PlayerId")
        REFERENCES public."Player" ("Id") ON DELETE CASCADE
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."EmailCode"
    OWNER to postgres;

-- The dev team's news to every player: a subject, a body and when it went out,
-- read in the game's Mail window newest first. Here rather than in a world, so
-- one row reaches the players of every world. One stamped in the future is
-- held back until then see AnnouncementQueries.cs.

---- Table: public.Announcement

DROP TABLE IF EXISTS public."Announcement" CASCADE;

CREATE TABLE IF NOT EXISTS public."Announcement"
(
    "Id" bigint GENERATED BY DEFAULT AS IDENTITY,
    "Subject" text COLLATE pg_catalog."default" NOT NULL,
    "Body" text COLLATE pg_catalog."default" NOT NULL,
    "Sent" timestamp with time zone NOT NULL DEFAULT now(),
    CONSTRAINT announcement_pkey PRIMARY KEY ("Id")
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."Announcement"
    OWNER to postgres;

-- The announcements each player has opened, which takes the alert off them in
-- the Mail window and off the HUD's envelope. One row a player an
-- announcement, gone with either.

---- Table: public.AnnouncementRead

DROP TABLE IF EXISTS public."AnnouncementRead" CASCADE;

CREATE TABLE IF NOT EXISTS public."AnnouncementRead"
(
    "PlayerId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "AnnouncementId" bigint NOT NULL,
    "Read" timestamp with time zone NOT NULL DEFAULT now(),
    CONSTRAINT announcementread_pkey PRIMARY KEY ("PlayerId", "AnnouncementId"),
    CONSTRAINT announcementread_player_fkey FOREIGN KEY ("PlayerId")
        REFERENCES public."Player" ("Id") ON DELETE CASCADE,
    CONSTRAINT announcementread_announcement_fkey FOREIGN KEY ("AnnouncementId")
        REFERENCES public."Announcement" ("Id") ON DELETE CASCADE
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."AnnouncementRead"
    OWNER to postgres;

-- Problems players have told the dev team about, from the settings page. The
-- account says who, in which world and where to reply; gone with it. "Kind" is
-- bug, player, recommendation or other. Read off this table: there is no screen for it
-- yet. See ProblemReport.

---- Table: public.ProblemReport

DROP TABLE IF EXISTS public."ProblemReport" CASCADE;

CREATE TABLE IF NOT EXISTS public."ProblemReport"
(
    "Id" bigint GENERATED ALWAYS AS IDENTITY,
    "PlayerId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Kind" text COLLATE pg_catalog."default" NOT NULL,
    "Text" text COLLATE pg_catalog."default" NOT NULL,
    "Device" text COLLATE pg_catalog."default",
    "Created" timestamp with time zone NOT NULL DEFAULT now(),
    CONSTRAINT problemreport_pkey PRIMARY KEY ("Id"),
    CONSTRAINT problemreport_player_fkey FOREIGN KEY ("PlayerId")
        REFERENCES public."Player" ("Id") ON DELETE CASCADE
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."ProblemReport"
    OWNER to postgres;

-- ********************** Indexes **********************

-- The newest reports first, and one player's.
CREATE INDEX IF NOT EXISTS idx_problemreport_created ON public."ProblemReport" ("Created" DESC);
CREATE INDEX IF NOT EXISTS idx_problemreport_player ON public."ProblemReport" ("PlayerId");

CREATE INDEX IF NOT EXISTS idx_login_player ON public."Login" ("PlayerId");
CREATE INDEX IF NOT EXISTS idx_refreshtoken_player ON public."RefreshToken" ("PlayerId");
-- A player's latest codes of one kind: the one to check, and how many were
-- sent lately.
CREATE INDEX IF NOT EXISTS idx_emailcode_player ON public."EmailCode" ("PlayerId", "Purpose", "Created" DESC);
-- Signing in finds the account by its world and name, and the worlds answer
-- for their players by the User id the account carries.
CREATE INDEX IF NOT EXISTS idx_player_userid ON public."Player" ("UserId");
-- The mailbox reads the newest first.
CREATE INDEX IF NOT EXISTS idx_announcement_sent ON public."Announcement" ("Sent" DESC);
-- An announcement going for good takes its read marks with it.
CREATE INDEX IF NOT EXISTS idx_announcementread_announcement ON public."AnnouncementRead" ("AnnouncementId");
-- No two players with the same name or email, whatever the case: "Bob" and
-- "bob" are one name. The server compares them trimmed as well and keeps them
-- trimmed (see Uniqueness.cs); these are what refuse two sign-ups for one name
-- landing at once. An account with no email does not clash with another.
CREATE UNIQUE INDEX IF NOT EXISTS player_name_lower_key ON public."Player" (lower("Name"));
CREATE UNIQUE INDEX IF NOT EXISTS player_email_lower_key ON public."Player" (lower("Email"))
    WHERE "Email" IS NOT NULL AND "Email" <> '';

-- ********************** Triggers **********************

-- An announcement sent or taken back is news to every screen at once: the API
-- LISTENs on 'announcement' and passes it down every live socket, so the HUD's
-- envelope counts it straight away see AnnouncementListener.cs. The payload
-- is the announcement's id, which nothing reads yet.
CREATE OR REPLACE FUNCTION public.announcement_notify() RETURNS trigger
    LANGUAGE plpgsql AS $$
BEGIN
    PERFORM pg_notify('announcement', COALESCE(NEW."Id", OLD."Id")::text);
    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS announcement_notify ON public."Announcement";
CREATE TRIGGER announcement_notify
    AFTER INSERT OR DELETE ON public."Announcement"
    FOR EACH ROW EXECUTE FUNCTION public.announcement_notify();

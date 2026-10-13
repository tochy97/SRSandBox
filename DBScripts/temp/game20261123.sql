-- game20261123.sql: the changes of 2026-11-23 to a world's database (game_0,
-- and every world made from game.sql), for one made before them. game.sql
-- itself already has every one of them, so a new world needs none of this.
-- Each only adds, and is safe to run again.

-- Diamonds bought for real money, one row a payment (PurchaseMutations and
-- StripeCheckout, in the API). The store and its id for the payment are unique
-- together, which is what credits a payment once however often it is claimed.
-- Without this table every purchase is refused when it is credited.
CREATE TABLE IF NOT EXISTS public."Purchase"
(
    "Id" character(36) COLLATE pg_catalog."default" NOT NULL,
    "UserId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Store" text COLLATE pg_catalog."default" NOT NULL,
    "TransactionId" text COLLATE pg_catalog."default" NOT NULL,
    "Pack" text COLLATE pg_catalog."default" NOT NULL,
    "Diamonds" integer NOT NULL,
    "Amount" bigint,
    "Currency" text COLLATE pg_catalog."default",
    "Created" timestamp with time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT purchase_pkey PRIMARY KEY ("Id"),
    CONSTRAINT purchase_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id")
        ON DELETE CASCADE
)
TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."Purchase"
    OWNER to postgres;

CREATE UNIQUE INDEX IF NOT EXISTS purchase_once_uniq ON public."Purchase" ("Store", "TransactionId");
CREATE INDEX IF NOT EXISTS idx_purchase_user ON public."Purchase" ("UserId", "Created" DESC);

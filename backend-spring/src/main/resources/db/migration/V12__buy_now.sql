-- «Шууд авах» (Buy it now): зарлагдсан (scheduled) дуудлагыг эхлэхээс өмнө тогтмол үнээр авах.
-- Зарцуулсан токены ОНОО (spent_points) нь кредит (credit_mnt)-ээс ТУСДАА: кредит нь хожигдсон
-- дуудлагаас олдож зөвхөн хожлын захиалгад хасагдана; оноо нь бүх төлбөртэй саналаас хуримтлагдаж,
-- зөвхөн шууд авалтын хөнгөлөлтийн шатыг тодорхойлно.

-- 1. Дуудлага: шууд авах үнэ (NULL = боломжгүй), шинэ төлөв 'sold'.
--    Шинэ enum утгыг энэ migration-д ашиглахгүй (ижил transaction-д хэрэглэх боломжгүй).
ALTER TYPE "AuctionStatus" ADD VALUE IF NOT EXISTS 'sold';
ALTER TABLE "auctions" ADD COLUMN "buy_now_price" INTEGER CHECK ("buy_now_price" > 0);

-- 2. Хүсэлт: барааны эзний санал болгосон шууд авах үнэ (админд харагдана)
ALTER TABLE "auction_requests" ADD COLUMN "buy_now_price" INTEGER CHECK ("buy_now_price" > 0);

-- 3. Wallet: зарцуулсан токены оноо. Backfill: төлбөртэй (bonus биш) саналын тоо хэрэглэгч бүрээр.
ALTER TABLE "wallets" ADD COLUMN "spent_points" INTEGER NOT NULL DEFAULT 0 CHECK ("spent_points" >= 0);
UPDATE "wallets" w SET "spent_points" = b.n
  FROM (SELECT "user_id", count(*)::int AS n FROM "bids" WHERE NOT "bonus" GROUP BY "user_id") b
 WHERE w."user_id" = b."user_id";

-- 4. Оноо ledger: earned (+) = backfill (саналын оноог BidProcessor дан wallet-д бичнэ — нэг санал = нэг
--    мөр ledger нь hot path-ийг удаашруулах тул bids хүснэгт эх сурвалж), used (-) = шууд авалтад
--    зарцуулсан, restored (+) = төлөгдөөгүй захиалга дуусаж буцсан.
CREATE TABLE "points_transactions" (
    "id"         TEXT NOT NULL,
    "user_id"    TEXT NOT NULL REFERENCES "users" ("id"),
    "amount"     INTEGER NOT NULL,
    "kind"       TEXT NOT NULL CHECK ("kind" IN ('earned', 'used', 'restored')),
    "auction_id" TEXT REFERENCES "auctions" ("id"),
    "order_id"   TEXT REFERENCES "orders" ("id"),
    "note"       TEXT,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "points_transactions_pkey" PRIMARY KEY ("id")
);
CREATE INDEX "points_transactions_user_created_idx" ON "points_transactions" ("user_id", "created_at");
-- Idempotency: нэг захиалгад оноо нэг л удаа зарцуулагдаж, нэг л удаа буцна
CREATE UNIQUE INDEX "points_transactions_used_key" ON "points_transactions" ("order_id") WHERE "kind" = 'used';
CREATE UNIQUE INDEX "points_transactions_restored_key" ON "points_transactions" ("order_id") WHERE "kind" = 'restored';

INSERT INTO "points_transactions" ("id", "user_id", "amount", "kind", "note")
SELECT gen_random_uuid()::text, "user_id", "spent_points", 'earned', 'V12 backfill'
  FROM "wallets" WHERE "spent_points" > 0;

-- 5. Захиалга: шууд авалтын тэмдэг, хөнгөлөлт, зарцуулсан оноо. final_price = үнэ - хөнгөлөлт.
ALTER TABLE "orders" ADD COLUMN "buy_now" BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE "orders" ADD COLUMN "discount_mnt" INTEGER NOT NULL DEFAULT 0 CHECK ("discount_mnt" >= 0);
ALTER TABLE "orders" ADD COLUMN "points_used" INTEGER NOT NULL DEFAULT 0 CHECK ("points_used" >= 0);

-- Дуусч (expired) буцсан шууд авалтын захиалга дараагийн захиалгыг (дахин шууд авалт, эсвэл хожсон
-- захиалга) хориглохгүй: үндсэн захиалгын unique индексээс хасна.
DROP INDEX "orders_auction_main_key";
CREATE UNIQUE INDEX "orders_auction_main_key" ON "orders" ("auction_id")
    WHERE "prize_place" IS NULL AND NOT ("buy_now" AND "status" = 'expired');

-- 6. Тооцоо: төрөл. 'buy_now' = шууд авалт (барааны эзэнд үнийн 80%), 'auction' = хэвийн дуудлага.
ALTER TABLE "auction_settlements" ADD COLUMN "kind" TEXT NOT NULL DEFAULT 'auction'
    CHECK ("kind" IN ('auction', 'buy_now'));

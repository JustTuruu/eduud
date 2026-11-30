-- Хууль зүйн хяналтын дагуу: санамсаргүй хаалт, 2/3-р байрны шагналыг цуцалж,
-- хожигдсон оролцогчид худалдан авалтын кредит, шинэ хэрэглэгчид нэг удаагийн
-- үнэгүй (урамшууллын) эрх олгоно.

-- 1. V8 санамсаргүй хаалтыг бүрэн устгана (хаалт дахин тодорхойлогдох: ends_at + soft-close, hard_close_at)
ALTER TABLE "auctions" DROP COLUMN IF EXISTS "random_close_sec";
ALTER TABLE "auctions" DROP COLUMN IF EXISTS "random_close_from";
ALTER TABLE "auctions" DROP COLUMN IF EXISTS "secret_close_at";

-- 2. V7 шагналын тохиргоог устгана. orders.prize_place / prize_title баганууд ба
-- TokenTxType 'prize' утга нь хуучин мөрүүд ашиглаж магадгүй тул ҮЛДЭЭНЭ (шинээр үүсгэхгүй).
DROP TABLE IF EXISTS "auction_prizes";

-- 3. Худалдан авалтын кредит (мөнгөн дүн, төгрөгөөр)
ALTER TABLE "wallets" ADD COLUMN "credit_mnt" INTEGER NOT NULL DEFAULT 0 CHECK ("credit_mnt" >= 0);

-- Кредитийн ledger: earned (+) = хожигдсон дуудлагаас, applied (-) = захиалгын төлбөрөөс хасагдсан,
-- released (+) = төлөгдөөгүй захиалга дууссанаар буцсан
CREATE TABLE "credit_transactions" (
    "id"         TEXT NOT NULL,
    "user_id"    TEXT NOT NULL REFERENCES "users" ("id"),
    "amount"     INTEGER NOT NULL,
    "kind"       TEXT NOT NULL CHECK ("kind" IN ('earned', 'applied', 'released')),
    "auction_id" TEXT REFERENCES "auctions" ("id"),
    "order_id"   TEXT REFERENCES "orders" ("id"),
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "credit_transactions_pkey" PRIMARY KEY ("id")
);

CREATE INDEX "credit_transactions_user_id_created_at_idx" ON "credit_transactions" ("user_id", "created_at");

-- Idempotency: нэг хэрэглэгч нэг дуудлагаас кредитийг зөвхөн нэг удаа авна
CREATE UNIQUE INDEX "credit_transactions_earned_key"
    ON "credit_transactions" ("user_id", "auction_id") WHERE "kind" = 'earned';
-- Нэг захиалгын кредитийг зөвхөн нэг удаа буцаана
CREATE UNIQUE INDEX "credit_transactions_released_key"
    ON "credit_transactions" ("order_id") WHERE "kind" = 'released';

-- Захиалгын төлбөрөөс хасагдсан кредит; нэхэмжлэх = final_price - credit_applied
ALTER TABLE "orders" ADD COLUMN "credit_applied" INTEGER NOT NULL DEFAULT 0 CHECK ("credit_applied" >= 0);

-- 4. Бүртгүүлэхэд олгох нэг удаагийн урамшууллын эрх (худалдаж авах/шилжүүлэх боломжгүй, кредит олгохгүй)
ALTER TABLE "wallets" ADD COLUMN "bonus_tokens" INTEGER NOT NULL DEFAULT 0 CHECK ("bonus_tokens" >= 0);
ALTER TABLE "bids" ADD COLUMN "bonus" BOOLEAN NOT NULL DEFAULT false;
ALTER TYPE "TokenTxType" ADD VALUE IF NOT EXISTS 'signup_bonus';

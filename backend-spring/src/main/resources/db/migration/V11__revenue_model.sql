-- Орлогын загвар (docs/business_model.md): барааны эзний хувь, баталгаа, нөхцөлийн зөвшөөрөл,
-- дуудлага бүрийн тооцоо (auction_settlements).
-- Хуучин дуудлагууд (seller_id, seller_share_pct, bid_value_mnt = NULL) legacy хэвээр үлдэнэ.

-- 1. Дуудлагын арилжааны нөхцөл (хүсэлтийн эзнээс хуулагдана)
ALTER TABLE "auctions" ADD COLUMN "seller_id" TEXT REFERENCES "users" ("id");
ALTER TABLE "auctions" ADD COLUMN "seller_share_pct" INTEGER;
ALTER TABLE "auctions" ADD COLUMN "guarantee_mnt" INTEGER NOT NULL DEFAULT 0 CHECK ("guarantee_mnt" >= 0);
-- Нэг саналын үнэлгээ (v), дуудлага үүсэх үеийн snapshot
ALTER TABLE "auctions" ADD COLUMN "bid_value_mnt" INTEGER;

CREATE INDEX "auctions_seller_id_idx" ON "auctions" ("seller_id") WHERE "seller_id" IS NOT NULL;

-- 2. Хүсэлтийн шинэ төлвүүд (эзний зөвшөөрөл). Энэ migration-д ашиглахгүй — дараагийн transaction-д л хэрэглэгдэнэ.
ALTER TYPE "AuctionRequestStatus" ADD VALUE IF NOT EXISTS 'awaiting_confirmation';
ALTER TYPE "AuctionRequestStatus" ADD VALUE IF NOT EXISTS 'confirmed';
ALTER TYPE "AuctionRequestStatus" ADD VALUE IF NOT EXISTS 'declined';

ALTER TABLE "auction_requests" ADD COLUMN "confirm_deadline" TIMESTAMP(3);
ALTER TABLE "auction_requests" ADD COLUMN "owner_note" TEXT;

-- 3. Дуудлага бүрийн тооцоо: барааны эзэнд олгох дүн, платформын цэвэр орлогын таамаг, кредит
CREATE TABLE "auction_settlements" (
    "auction_id"            TEXT NOT NULL REFERENCES "auctions" ("id"),
    "seller_id"             TEXT NOT NULL REFERENCES "users" ("id"),
    "total_bids"            INTEGER NOT NULL,
    "paid_bids"             INTEGER NOT NULL,
    "bonus_bids"            INTEGER NOT NULL,
    "final_price"           INTEGER,
    "final_price_collected" INTEGER NOT NULL DEFAULT 0,
    "bid_value_mnt"         INTEGER NOT NULL,
    "seller_share_pct"      INTEGER NOT NULL,
    "guarantee_mnt"         INTEGER NOT NULL,
    "seller_bid_share_mnt"  INTEGER NOT NULL,
    "guarantee_topup_mnt"   INTEGER NOT NULL,
    "seller_payout_mnt"     INTEGER NOT NULL,
    "platform_net_mnt"      INTEGER NOT NULL,
    "credit_issued_mnt"     INTEGER NOT NULL DEFAULT 0,
    -- awaiting_buyer: ялагч төлөөгүй, захиалга дуусаагүй | ready: олгох дүн эцэслэгдсэн | paid: админ шилжүүлгийг баталгаажуулсан
    "payout_status"         TEXT NOT NULL DEFAULT 'awaiting_buyer'
                            CHECK ("payout_status" IN ('awaiting_buyer', 'ready', 'paid')),
    "paid_at"               TIMESTAMP(3),
    "payout_note"           TEXT,
    "created_at"            TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at"            TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "auction_settlements_pkey" PRIMARY KEY ("auction_id")
);

CREATE INDEX "auction_settlements_status_created_idx" ON "auction_settlements" ("payout_status", "created_at");
CREATE INDEX "auction_settlements_seller_idx" ON "auction_settlements" ("seller_id");

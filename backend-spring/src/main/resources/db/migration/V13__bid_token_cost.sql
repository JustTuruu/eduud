-- Саналын үнэ: дуудлага бүр нэг саналд зарцуулах эрхийн тоог (bid_token_cost) тус тусдаа тохируулна.
-- Хуучин дуудлагууд 1 эрхтэй хэвээр. Хүсэлт (auction_requests)-д хамаарахгүй — админ дуудлага үүсгэхдээ тохируулна.

-- 1. Дуудлага: нэг саналд зарцуулах эрхийн тоо (1..100)
ALTER TABLE "auctions" ADD COLUMN "bid_token_cost" INTEGER NOT NULL DEFAULT 1 CHECK ("bid_token_cost" BETWEEN 1 AND 100);

-- 2. Санал: зарцуулсан эрх, үүнээс урамшууллын эрх. "bonus" boolean нь «санал бүхэлдээ урамшууллын эрхээр төлөгдсөн».
ALTER TABLE "bids" ADD COLUMN "tokens" INTEGER NOT NULL DEFAULT 1;
ALTER TABLE "bids" ADD COLUMN "bonus_tokens" INTEGER NOT NULL DEFAULT 0;
UPDATE "bids" SET "bonus_tokens" = 1 WHERE "bonus";

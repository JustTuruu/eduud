-- Дуудлага худалдаа зөвхөн зөвшөөрөгдсөн хүсэлтээс үүснэ (UC-05): нэг хүсэлт = нэг дуудлага.
-- Хуучин/seed дуудлагууд хүсэлтгүй тул request_id нь NULL хэвээр үлдэнэ.

-- Дуудлагыг үүсгэсэн хүсэлтийн холбоос
ALTER TABLE "auctions" ADD COLUMN "request_id" TEXT;

ALTER TABLE "auctions"
  ADD CONSTRAINT "auctions_request_id_fkey"
  FOREIGN KEY ("request_id") REFERENCES "auction_requests"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- Нэг хүсэлтээс зөвхөн нэг дуудлага (NULL-ууд хамаарахгүй)
CREATE UNIQUE INDEX "auctions_request_id_key" ON "auctions"("request_id") WHERE "request_id" IS NOT NULL;

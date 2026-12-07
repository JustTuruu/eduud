# Лаб 16 — Хамгаалалт, демо танилцуулга

> Энэ файл бол танилцуулах үедээ харж ярих тэмдэглэл, амьд демогийн дараалал, бэлэн хариултууд. Нийт хугацаа **5–7 минут**.
> Слайд хийх бол доорх "Слайдын бүтэц" хэсгийг ашиглана.

---

## 0. Демогийн өмнө шалгах (өмнөх өдөр)

| ✓ | Зүйл | Яаж шалгах |
|---|---|---|
| ☐ | **CI бүх job ногоон** (лабын 1-р алхмын шаардлага) | GitHub → Actions → main-ийн сүүлийн run |
| ☐ | Docker Desktop асаалттай | `docker ps` |
| ☐ | Monitoring стек асдаг | `cd monitoring && docker-compose up -d --build` → http://localhost:3002 |
| ☐ | Апп ажилладаг (web) | `cd app && flutter run -d chrome` |
| ☐ | SonarQube Cloud самбар нээгддэг | https://sonarcloud.io/project/overview?id=JustTuruu_eduud |
| ☐ | Демо хийх branch бэлэн | доорх 3-р хэсэг |
| ☐ | Хөтчийн tab-ууд урьдчилан нээлттэй | GitHub Actions, SonarCloud, Grafana, апп |

**Одоогийн байдал (2026-12-08):** main-ийн сүүлийн run дээр Backend test ✅, SonarQube Cloud ✅, харин **Flutter test ❌** болон **OSV scan ❌**.
- Flutter: CI шинэ stable Flutter татаж байгаа ба тэнд `material.dart` deprecated болсон. Локал 3.47.5 дээр `flutter analyze` 0 issue. → CI-д `flutter-version: 3.47.5` тогтоох.
- OSV: spring-web 6.2.19 дээр шинэ Medium эмзэг байдал (GHSA-549f-4rpc-3rw9, EscapedErrors XSS). Засвар зөвхөн Spring 7 дээр. Манай API JSON-only тул хамаарахгүй гэж үзэж `osv-scanner.toml`-д шалтгаантай ignore хийх эсэхийг **өөрөө шийдэнэ**.

Эдгээрийг засахгүй бол демо дээр CI улаан харагдана.

---

## 1. Танилцуулгын script (5–7 минут)

### (1) Асуудал ба шийдэл — ~1 мин

"E-Duud бол **penny-auction** платформ. Санал бүр 1 эрх зарцуулна, санал бүрт үнэ бага зэрэг өсөж, дуусах хугацаа сунгагдана. Хамгийн сүүлд санал өгсөн хүн ялна.

Гол техникийн асуудал: дуудлагын **сүүлийн секундэд** олон хүн зэрэг санал өгдөг. Энэ үед санал алдагдах, дараалал зөрөх, хоёр хүн нэг үнээр ялах зэрэг асуудал гарч болно, DB-ийн түгжээгээр хариу удааширна.

Шийдэл: саналыг **Kafka queue**-ээр дамжуулж, нэг дуудлагын санал бүрийг нэг partition-д дарааллаар нь боловсруулдаг болгосон."

### (2) Архитектур — ~1.5 мин

```
 Flutter апп (iOS/Android/Web)
        │  REST (3000)          ▲ Socket.IO (3001): bid_placed, wallet_updated
        ▼                       │
 Spring Boot API ── precheck ──► Kafka topic auction.bids (key = auctionId, 12 partition)
                                     │
                                     ▼
                          BidConsumer → BidProcessor → PostgreSQL (Flyway)
```

- **Flutter** — нэг кодоор апп ба web.
- **Spring Boot** — санал хүлээж аваад шууд `202 PENDING` буцаана; эцсийн үр дүнг Socket.IO-оор түгээнэ.
- **Kafka** — `key = auctionId` тул нэг дуудлагын санал үргэлж нэг partition-д, дарааллаараа.
- **Idempotency** — `bid_requests` хүснэгт: давхар ирсэн message алгасагдана.
- Харьцуулах суурь: `BID_MODE=direct` — Kafka-гүй, шууд DB транзакц.

**Гол тоо (k6 load test, 1500 санал/сек):**

| | Kafka | Direct |
|---|---|---|
| HTTP p95 | **11 мс** | 333 мс |
| HTTP p99 | **49 мс** | 487 мс |
| Алдагдсан санал | 0 | 0 |

"Kafka горимд ачаалал өсөхөд хариуны хугацаа тогтвортой — p95 ойролцоогоор 30 дахин бага." (дэлгэрэнгүй: `loadtest/RESULTS.md`)

### (3) CI/CD демо — ~2 мин

Доорх 3-р хэсгийн дарааллыг амьдаар үзүүлнэ. Ярих зүйл:

"Push бүрт GitHub Actions 4 job ажиллуулна:
1. **Backend** — PMD static analysis + 127 unit test
2. **SonarQube Cloud** — чанар, coverage, аюулгүй байдал
3. **Flutter** — `flutter analyze` + widget test
4. **OSV scan** — dependency-ийн эмзэг байдал

Нэг нь унавал merge хийхгүй. Deploy нь Docker image → Kubernetes (minikube) дээр; хяналтыг Prometheus + Grafana-аар хийдэг."

### (4) AI ашигласан тохиолдол — ~1 мин

"Claude Code-ийг тодорхой дүрэмтэй ашигласан (`CLAUDE.md`):
- Кодыг **Sonnet** загвар бичнэ, **Opus** загвар review хийнэ. Хоёр өөр загвар учир нэг нь нөгөөгийн алдааг илрүүлдэг.
- Өөрчлөлт бүрийн дараа **заавал unit test**, тест унавал commit хийхгүй.
- Prompt бүрийн дараа commit, түүхийг `CLAUDE_HISTORY.md`-д хөтөлнө.

Жишээ — AI-ийн гаргасан дүнг шууд итгэхгүй байх: DORA тооцоолоход git-ийн commit-ийн нэрээр тооцсон дүн **Elite** (CFR 12.7%) гарсан. Гэвч CI-ийн бодит өгөгдлөөр шалгахад main-ийн 10 run-ийн 9 нь унасан (**90%**). AI-ийн хэрэгслийн гаргасан heuristic дүнг бодит өгөгдлөөр шалгах ёстойг ойлгосон."

### (5) Сурсан зүйл — ~0.5–1 мин

- **Message queue** нь ачааллын оргилыг шингээдэг, гэхдээ бага ачаалалд хэдэн мс нэмэлт хоцролт өгдөг — trade-off-ыг хэмжиж байж шийдэх.
- **Хэмжихгүй бол сайжруулж чадахгүй** — k6, Prometheus/Grafana, DORA.
- **CI ногоон байх нь сахилга бат** — бид CI улаан байхад push хийсээр байсан; дараагийн алхам: PR + branch protection.
- AI хурд өгдөг ч review, тест, ил тод тэмдэглэл зайлшгүй.

---

## 2. Слайдын бүтэц (7 слайд)

| № | Гарчиг | Агуулга |
|---|---|---|
| 1 | E-Duud | Нэр, баг, нэг өгүүлбэрт: "Kafka дээр суурилсан penny-auction платформ" |
| 2 | Асуудал | Сүүлийн секундийн зэрэг санал → алдагдал, дараалал, удаашрал |
| 3 | Архитектур | Дээрх схем |
| 4 | Үр дүн | Kafka vs Direct хүснэгт (p95 11 мс vs 333 мс) |
| 5 | CI/CD + хяналт | 4 job, SonarCloud, Grafana-ын зураг (`docs/labs/lab13/dashboard.jpg`) |
| 6 | AI ашиглалт | Sonnet бичнэ / Opus review / тест заавал; DORA жишээ |
| 7 | Сурсан зүйл | 4 bullet + "Асуулт?" |

---

## 3. Амьд демогийн дараалал

**Санаа:** main-ийг эвдэхгүйн тулд **branch + PR** ашиглана (retrospective-ийн action item №1-ийг давхар харуулна).

### Бэлтгэл (демогоос өмнө)
```bash
git switch -c demo/lab16
```

### Демо дээр (~2 мин)

1. **Код өөрчлөх** — `backend-spring/src/main/java/mn/eduud/auctions/AuctionLogic.java`-ийн `validStep` (62-р мөр) дотор `step <= 5`-ийг санаатайгаар `step <= 6` болгоно. "Санал 1–5 ₮-ийн алхамтай" гэсэн бизнесийн дүрэм зөрчигдөнө. `AuctionLogicTest.validStepAcceptsNullAndOneToFive` (`validStep(6)` худал байх ёстой) үүнийг барина.
2. **Push + PR:**
   ```bash
   git commit -am "demo: алхмын хязгаар өөрчлөв" && git push -u origin demo/lab16
   gh pr create --fill
   ```
3. **CI ажиллаж эхлэхийг** GitHub Actions таб дээр үзүүлнэ → Backend test **улаан** болно → "Тест алдааг барьж, merge-ийг зогсоолоо."
4. **Засах:** өөрчлөлтийг буцаагаад дахин push:
   ```bash
   git revert --no-edit HEAD && git push
   ```
   → CI **ногоон**.
5. **SonarQube Cloud** самбарыг үзүүлнэ (coverage, issues).
6. **Grafana** — `./monitoring/load.sh run` ажиллуулж, график бодит хугацаанд өсөхийг үзүүлнэ.
7. Демогийн дараа PR-ыг хааж branch-ыг устгана.

**Нөөц төлөвлөгөө:** интернэт эсвэл CI удаашрах тохиолдолд урьдчилан ажиллуулсан run-ийн screenshot (улаан → ногоон) болон Grafana-ын зургийг слайдад бэлдэж байна.

---

## 4. Магадгүй гарах асуултын бэлэн хариулт

**1. Яагаад энэ архитектурыг (Kafka) сонгосон бэ?**
Penny-auction-ийн гол ачаалал нь сүүлийн секундийн оргил. Шууд DB-д бичихэд нэг дуудлагын мөрийг олон хүсэлт зэрэг түгжиж хүлээлт үүсдэг. Kafka нь оргилыг queue-д шингээж, `key = auctionId`-аар нэг дуудлагын саналыг нэг partition-д дарааллаар нь боловсруулдаг. Үр дүнд 1500 санал/сек-д p95 333 мс → 11 мс болсон, санал алдагдаагүй. Сул тал: бага ачаалалд 2–3 мс нэмэлт хоцролт, нэмэлт дэд бүтэц.

**2. AI-г хэрхэн ашигласан бэ?**
Claude Code-ийг дүрэмтэй ашигласан: Sonnet код бичиж, Opus review хийнэ; тест заавал; prompt бүр commit болж, түүх нь `CLAUDE_HISTORY.md`-д үлддэг тул ил тод. Лаб 12-т муу/сайн prompt-ын ялгааг харьцуулсан. AI-ийн гаргасан дүнг (жишээ нь DORA-ийн heuristic) бодит өгөгдлөөр шалгадаг болсон.

**3. Санал алдагдахгүй, давхардахгүй гэдгийг яаж баталгаажуулсан бэ?**
- Producer: `acks=all` + idempotent; broker ack ирэхгүй бол 503 буцааж эрх зарцуулахгүй.
- Consumer: `bid_requests` хүснэгтийн PK (`bidId`) — давхар message алгасагдана.
- Load test-ийн дараа `analyze.sql`-ээр давхардсан bid, үнэ буурсан, ledger зөрүү гэх мэт 8 шалгуур шалгасан — бүгд 0.
- Дуудлагыг хаахаас өмнө partition-ий lag 0 болохыг хүлээнэ (`PartitionLagChecker`).

**Нэмэлт асуулт гарвал:**
- *Яагаад backend ганц replica вэ?* — Socket.IO room-ууд pod-ын санах ойд байдаг; олон replica хийхэд Redis adapter хэрэгтэй (дараагийн алхам).
- *Coverage яагаад 16% вэ?* — Unit test нь DB-ээс хараат бус цэвэр логикт (AuctionLogic, төлбөр) төвлөрсөн; repository/controller давхаргыг integration test-ээр (Testcontainers) нэмэх төлөвлөгөөтэй.
- *DORA-д та ямар түвшинд байна вэ?* — Deployment frequency Elite, гэхдээ CI-ийн бодит failure rate Low (90%) → PR + branch protection нэвтрүүлэх нь action item №1.

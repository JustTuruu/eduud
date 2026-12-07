# E-Duud backend — Spring Boot + Kafka

E-Duud-ийн backend: Java 17 / Spring Boot 3.5 + Kafka. Өмнөх NestJS хувилбарыг орлосон
(REST API, Socket.IO event-үүд нь түүнтэй ижил; NestJS-ийн код git түүхэнд бий).

Гол ялгаа нь санал (bid) боловсруулалт:

```
NestJS:  POST /bid ──► DB мөр түгжих (FOR UPDATE) ──► 7 бичилт ──► 200
Spring:  POST /bid ──► урьдчилсан шалгалт ──► Kafka `auction.bids` (key=auctionId) ──► 202 PENDING
                                                   │
                       consumer (partition бүрт 1 thread) ◄─┘
                       багцыг нэг транзакцаар боловсруулна ──► DB ──► Socket.IO (bid_placed / bid_rejected)
```

## Санал боловсруулах 2 горим (`BID_MODE`)

| Горим             | Юу хийдэг                                                                             | Хэрэглээ                         |
| ----------------- | ------------------------------------------------------------------------------------- | -------------------------------- |
| `kafka` (анхдагч) | API нь саналыг Kafka руу илгээгээд 202 буцаана. Consumer дарааллаар боловсруулна.     | Үндсэн шийдэл                    |
| `direct`          | Хүсэлтийн дотор шууд DB транзакц хийгээд 200 буцаана (queue-гүй). Kafka шаардлагагүй. | k6-аар харьцуулах суурь хувилбар |

Хоёр горим **ижил** `BidProcessor`-ийг ашигладаг тул k6-ийн үр дүнгийн ялгаа нь зөвхөн
queue-ийн нөлөө болно.

## Kafka-гийн зохиомж (тайлангийн 5-р бүлэг)

- **Topic** `auction.bids`: 12 partition (`BID_TOPIC_PARTITIONS`), key = `auctionId` →
  нэг auction-ы бүх санал нэг partition-д, FIFO дарааллаар.
- **Producer**: `acks=all`, idempotent. Broker ack ирээгүй бол хэрэглэгчид 503 буцааж
  санал зарцуулагдахгүй.
- **Consumer** (`bid-processor`): batch listener, partition тоотой тэнцүү thread. Багц
  доторх auction болон wallet-уудыг id-ийн дарааллаар нэг л удаа түгжинэ (deadlock-гүй),
  санал бүрийг санах ойд үнэлээд batch INSERT/UPDATE хийнэ.
- **Idempotency**: `bid_requests` хүснэгт (PK = API дээр үүссэн `bidId`). Давхар ирсэн
  message алгасагдана, татгалзсан санал ч дахин үнэлэгдэхгүй.
- **Алдаа**: 1с → 4с → 16с хоцролттой 3 удаа retry → `auction.bids.DLT`. Retry нь
  blocking тул partition доторх дараалал алдагдахгүй. Задрахгүй message шууд DLT руу.
- **Ялагч тодруулах**: auction хаагдахаас өмнө partition-ийн lag = 0 болохыг шалгана
  (`PartitionLagChecker`), API хүлээн авсан ч боловсруулагдаагүй санал алдагдахгүй.
- **Эрэмбэ**: санал бүрт API хүлээн авсан серверийн цаг (`received_at`) тэмдэглэгдэж,
  хугацааны шалгалт түүгээр хийгдэнэ (BR-13). Kafka-гийн partition/offset `bids`-д
  хадгалагдана (BR-12).

## Ажиллуулах

```bash
docker compose up -d postgres kafka          # Postgres :55432, Kafka :9092 (Kafka UI: docker compose up -d kafka-ui → :8090)
mvn package -DskipTests
java -jar target/eduud-backend-spring-0.1.0.jar --seed        # багц, админ (99000000 / admin1234), контент
java -jar target/eduud-backend-spring-0.1.0.jar               # API :3000, Socket.IO :3001
```

Load test-ийн өгөгдөл (утас `90100000`…, нууц үг `loadtest123`):

```bash
java -jar target/eduud-backend-spring-0.1.0.jar --seed-loadtest --users=500 --tokens=1000 --auctions=12
```

Direct горим: `BID_MODE=direct java -jar target/eduud-backend-spring-0.1.0.jar`

> Анхаар: апп ажиллаж байх үед `mvn package` хийж jar-ыг солих хэрэггүй — эхлээд
> зогсооно.

### Minikube (Kubernetes)

`k8s/` дотор Postgres, Kafka (KRaft), backend, seed Job-ийн manifest бий.

```bash
brew install minikube
./k8s/minikube.sh          # minikube асааж, image build хийж, deploy + seed
./k8s/minikube.sh build    # код өөрчилсний дараа: image дахин build + backend restart
./k8s/minikube.sh down     # eduud namespace-ийг устгана (DB өгөгдөл мөн устна)

kubectl -n eduud get pods
kubectl -n eduud logs -f deploy/backend
kubectl -n eduud port-forward svc/backend 3000:3000 3001:3001   # → localhost:3000 / :3001
```

macOS (docker driver) дээр `minikube ip`-ийн NodePort (30000/30001) руу шууд хандах
боломжгүй тул `port-forward` ашиглана. Backend нь 1 replica — Socket.IO room нь pod-ын
санах ойд байдаг тул олон replica болгоход нэмэлт ажил хэрэгтэй.

### Flutter

Socket.IO нь тусдаа портон (3001) дээр ажилладаг (netty-socketio):

```bash
flutter run --dart-define=API_URL=http://10.0.2.2:3000 --dart-define=SOCKET_URL=http://10.0.2.2:3001
```

`SOCKET_URL` өгөхгүй бол `API_URL`-ийн портыг 3001 болгож ашиглана.

## Орчны хувьсагч

NestJS-ийн `.env`-тэй ижил нэртэй: `JWT_ACCESS_SECRET`, `JWT_REFRESH_SECRET`,
`JWT_ACCESS_TTL_SEC`, `OTP_PROVIDER`, `VERIFYMN_*`, `WIRE_*`, `R2_*`,
`ORDER_PAY_DEADLINE_HOURS`, `PORT`. Нэмэлт: `CREDIT_PER_TOKEN_MNT` (хожигдсон оролцогчид
нэг төлбөртэй эрхэд олгох худалдан авалтын кредит ₮, анхдагч 650), `SIGNUP_BONUS_TOKENS` (бүртгүүлэхэд
олгох нэг удаагийн урамшууллын эрх, анхдагч 5; 0 = унтраана). Ижил `JWT_ACCESS_SECRET` (≥ 32 тэмдэгт) ашиглавал
хоёр backend нэг нэгнийхээ токенийг хүлээн авна.

Шинэ хувьсагчид:

| Хувьсагч                             | Анхдагч                                   | Тайлбар                                |
| ------------------------------------ | ----------------------------------------- | -------------------------------------- |
| `DB_URL` / `DB_USER` / `DB_PASSWORD` | `jdbc:postgresql://localhost:55432/eduud` | JDBC холболт                           |
| `DB_POOL_SIZE`                       | 20                                        | Hikari pool                            |
| `KAFKA_BOOTSTRAP`                    | `localhost:9092`                          |                                        |
| `BID_MODE`                           | `kafka`                                   | `kafka` \| `direct`                    |
| `BID_TOPIC_PARTITIONS`               | 12                                        | Туршилтад 1, 3, 6, 12                  |
| `BID_CONSUMER_CONCURRENCY`           | 12                                        | Partition тоотой тэнцүү байлгана       |
| `BID_MAX_POLL_RECORDS`               | 500                                       | Нэг багцын дээд хэмжээ                 |
| `SOCKET_PORT`                        | 3001                                      | Socket.IO                              |
| `FLYWAY_BASELINE_VERSION`            | 0                                         | Prisma-гаар migrate хийсэн DB дээр `2` |
| `BID_VALUE_MNT`                      | 650                                       | Нэг саналын үнэлгээ v (₮); дуудлага бүрт snapshot |
| `DEFAULT_SELLER_SHARE_PCT`           | 40                                        | Барааны эзний анхдагч хувь s (зөвшөөрөгдөх хүрээ 20-60) |
| `PAYMENT_FEE_PCT`                    | 1                                         | Төлбөрийн шимтгэл (платформын цэвэр орлогын таамагт) |
| `VAT_PCT`                            | 10                                        | НӨАТ (платформын цэвэр орлогын таамагт) |
| `TERMS_CONFIRM_HOURS`                | 48                                        | Нөхцөлд эзний хариу хүлээх хугацаа (цаг) |

## Орлогын загвар ба барааны эзний зөвшөөрөл

Дэлгэрэнгүй: [docs/business_model.md](../docs/business_model.md). Цэвэр тооцоо нь
`mn.eduud.requests.RevenueRules` (тесттэй).

Хүсэлтийн төлөв (нэмэгдсэн): `approved -> awaiting_confirmation -> confirmed | declined | approved (засвар)`.
Хүсэлттэй дуудлагыг зөвхөн хүсэлт `confirmed` үед нийтэлнэ (үгүй бол 409). Хүсэлтгүй legacy дуудлагад хамаарахгүй.

| Endpoint | Тайлбар |
| --- | --- |
| `POST /admin/auctions` | Нэмэлт `sellerSharePct` (20-60, анхдагч 40), `guaranteeMnt` (>= 0, анхдагч 0); `sellerId` хүсэлтийн эзнээс, `bidValueMnt` тохиргооноос |
| `PATCH /admin/auctions/:id` | Мөн `sellerSharePct`, `guaranteeMnt`. Хүсэлт `awaiting_confirmation` үед 409; `confirmed` үед нөхцөл бодитоор өөрчлөгдвөл хүсэлт `approved` болно (дахин илгээх) |
| `POST /admin/auctions/:id/send-terms` | Draft дуудлагын нөхцөлийг эзэнд илгээнэ (хүсэлт `approved` байх ёстой); socket `request_updated` |
| `GET /auction-requests/mine` | Хүсэлт бүрт `confirmDeadline`, `ownerNote`, `auction` (null эсвэл нөхцөл, `estimates`, `currentPayoutMnt`, `settlement`) |
| `POST /auction-requests/:id/terms/accept` | `awaiting_confirmation` -> `confirmed` (хугацаа дуусаагүй үед) |
| `POST /auction-requests/:id/terms/decline` `{reason}` | -> `declined`, draft дуудлага `cancelled` |
| `POST /auction-requests/:id/terms/revise` `{note}` | -> `approved`, `ownerNote` хадгална |
| `GET /admin/settlements?status=` | Тооцооны жагсаалт (`awaiting_buyer` \| `ready` \| `paid`), `auctionTitle`, `seller {id,name,phone}` |
| `POST /admin/settlements/:auctionId/mark-paid` `{note}` | `ready` -> `paid` (системээс гадуурх шилжүүлгийг баталгаажуулна); socket `payout_updated` |
| `GET /admin/stats` | Шинэ `settlements` объект (эзний олгох дүн, платформын цэвэр орлогын таамаг, олгосон кредит, `creditLiabilityMnt`), `requests.awaitingConfirmation` |
| `GET /auctions`, `GET /auctions/:id` | Нэмэлт `bidValueMnt` (snapshot, legacy-д тохиргооны анхдагч); detail-д `sellerId` |

Өөрийн дуудлагад санал өгөх нь `OWN_AUCTION` ("Өөрийн бараанд санал өгөх боломжгүй") гэж татгалзагдана.
Хариу өгөх хугацаа дууссан хүсэлтийг `AuctionScheduler` (5 с тутам) `declined` болгож, draft дуудлагыг цуцална.

## Шууд авах (Buy it now)

Зарлагдсан (`scheduled`, эхлээгүй) дуудлагыг эзний тавьсан тогтмол үнээр шууд авна. **Оноо** ба **кредит** нь ТУСДАА:
кредит (₮) хожигдсон дуудлагаас олдож зөвхөн хожлын захиалгад хасагдана; оноо (`wallets.spent_points`) нь бүх
төлбөртэй саналын тоо (урамшууллын санал оруулахгүй), зөвхөн хөнгөлөлтийн шатыг тогтооно.

| Оноо | 50+ | 150+ | 300+ | 500+ |
|---|---|---|---|---|
| Хөнгөлөлт | 5% | 10% | 15% | 20% (дээд) |

- Хөнгөлөлт = `min(шат% · үнэ, босго · v)`, v = 650₮. Шатыг ашиглахад **босго оноо хасагдана** (10% → 150 оноо), 0-ээс доош буухгүй.
  Доод шатыг сонгож болно; анхдагч нь хамгийн сайн шат.
- Давхар хөнгөлөлтгүй: шууд авалтын захиалгад кредит хасагдахгүй.
- Зөвхөн `scheduled` төлөвт, үнэ тавигдсан, эхлэх цаг болоогүй үед; эзэн өөрийн барааг авч чадахгүй.
  Авмагц дуудлага шинэ `sold` төлөвт орно, санал ороогүй тул кредит олгогдохгүй. Захиалга (үнэ − хөнгөлөлт) ердийн төлбөрийн урсгалаар төлөгдөнө.
- Төлөгдөөгүй захиалга дуусвал оноо буцна (idempotent), дуудлага эхлэх цаг болоогүй бол `scheduled`, болсон бол `cancelled`, эзний тооцоо устна.
- Эзэнд олгох дүн = `үнэ × 80%` (хамгийн их хөнгөлөлтийг платформ даана); `auction_settlements.kind = 'buy_now'`, төлбөр төлөгдөхөд `ready`.
  Платформ = `төлсөн дүн/1.1·(1−шимтгэл) − эзний дүн`.
- Зэрэг дарахад: auction мөр `FOR UPDATE` + `status = 'scheduled'` guard, дараа нь wallet түгжинэ → нэг хүн л амжина.
- Жишээ: үнэ 1 000 000₮, 160 оноо → 10% = min(100 000, 150·650 = 97 500) = **97 500₮**; төлөх 902 500₮; оноо 160 → 10.

Endpoint: `GET /auctions/{id}/buy-now` (боломж, `tiers[]`, `bestTier`, `nextTier`), `POST /auctions/{id}/buy-now {tierPct?}`
(0 = хөнгөлөлтгүй) → захиалга, дараа нь `POST /orders/{id}/pay`. `GET /wallet`, `/me`: `spentPoints`, `tier`, `nextTier`.
Admin: `buyNowPrice` (create/update; 0 = устгах) нь нөхцөлийн хэсэг — өөрчлөхөд confirmed → approved. Socket: `auction_sold`, `auction_reopened`.

## Хэмжилт

`GET /actuator/prometheus`:

- `bids_processed_total{result=accepted|rejected|duplicate}`
- `bids_end_to_end_seconds` — API хүлээн авснаас DB-д бичигдэх хүртэл (p50/p95/p99)
- `bids_batch_size` — consumer-ийн багцын хэмжээ
- `kafka_consumer_*` (lag гэх мэт), `hikaricp_*`, `http_server_requests_*`, JVM

## NestJS-ээс ялгаатай зүйлс

|                          | NestJS                             | Spring Boot                                                                         |
| ------------------------ | ---------------------------------- | ----------------------------------------------------------------------------------- |
| `POST /auctions/:id/bid` | 200 `{ok, price, endsAt, balance}` | kafka: 202 `{ok, status: "PENDING", bidId}`; direct: 200 (ижил)                     |
| Татгалзсан санал (kafka) | 400                                | Урьдчилсан шалгалтад баригдвал 400, consumer татгалзвал `bid_rejected` socket event |
| Хугацаат ажил            | pg-boss (санал бүрт job)           | `AuctionScheduler` — DB-г 250 мс тутам шалгана                                      |
| Socket.IO порт           | API-тай ижил                       | `SOCKET_PORT` (3001)                                                                |
| DB                       | Prisma migrations                  | Flyway (V1, V2 = Prisma-тай ижил; V3 = `bid_requests` + `bids`-ийн нэмэлт баганууд) |

Flutter апп `bid_placed`/`wallet_updated` event-ээр шинэчлэгддэг, bid-ийн хариуны
body-г ашигладаггүй тул 202 хариу аппыг эвдэхгүй.

## SonarQube Cloud

CI-ийн `sonar` job (`.github/workflows/ci.yml`) нь `mvn test`-ээр unit test + JaCoCo coverage (`target/site/jacoco/jacoco.xml`)
үүсгээд SonarQube Cloud руу шинжилгээ илгээнэ. Байгууллага `justturuu`, төсөл `JustTuruu_eduud`.

- GitHub repo-д `SONAR_TOKEN` secret шаардлагатай (Settings → Secrets and variables → Actions). Байхгүй үед (жишээ нь Dependabot PR) job алгасаад амжилттай дуусна.
- SonarCloud дээр **Automatic Analysis-ийг унтраах** ёстой (Administration → Analysis Method), үгүй бол CI шинжилгээтэй зөрчилдөнө.
- Coverage болон quality gate-ийг https://sonarcloud.io дээрх төслийн хуудаснаас харна.
- Локалаар ажиллуулах: `SONAR_TOKEN=... mvn test org.sonarsource.scanner.maven:sonar-maven-plugin:sonar`

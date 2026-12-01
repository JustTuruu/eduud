# Load test: Kafka горим ба direct горим

Дипломын сэдэв: bid боловсруулалтыг Message Queue (Kafka, `key = auctionId` partition) ашиглан хийх
(`BID_MODE=kafka`) нь шууд DB транзакцтай (`BID_MODE=direct`) харьцуулахад ямар ялгаатай вэ.

## Ажиллуулах

Урьдчилсан нөхцөл: Docker-ийн Postgres (`backend-spring-postgres-1`, :55432) ба Kafka (:9092) ажиллаж,
`backend-spring/target/eduud-backend-spring-0.1.0.jar` build хийгдсэн, `k6`, `jq`, `curl` суусан байх.

```bash
cd loadtest
./run.sh kafka            # ramp профайл (анхдагч)
./run.sh direct
./run.sh kafka hot        # нэг auction дээр 300 rps
./run.sh direct hot
SMOKE=1 ./run.sh kafka    # 20 rps x 10 с: harness шалгах
```

Нэг ажиллуулалт бүр: `eduud_loadtest` DB-г шинээр үүсгэнэ -> seed (300 хэрэглэгч x 2000 token, 12 auction)
-> server (порт 3100/3101) -> k6 -> consumer-ийг хүлээнэ -> `analyze.sql` -> Prometheus scrape -> server зогсооно.
Үр дүн `results/<mode>-<profile>-<цаг>/` хавтсанд:

| Файл                    | Агуулга                                                   |
| ----------------------- | --------------------------------------------------------- |
| `summary.txt`           | Нэгтгэсэн богино хүснэгт (тайланд шууд хэрэглэнэ)          |
| `k6-counts.json`        | accepted / rejected / errors, HTTP хоцролт, шат бүрийн дүн |
| `k6-summary-export.json`, `k6-full-summary.json` | k6-ийн бүрэн summary                |
| `analyze.txt`           | DB шинжилгээний гаралт                                     |
| `prometheus-bids.txt`, `prometheus.txt` | `bids_*` метрик / бүх метрик               |
| `server.log`, `seed.log`, `k6.log` | лог                                            |

Нэмэлт хувьсагч: `K6_RAW=1` (raw JSON, том), `DRAIN_MAX=120` (consumer хүлээх сек), `USERS`, `TOKENS`,
`AUCTIONS`, `JAVA_OPTS`, `BID_TOPIC_PARTITIONS`, `BID_CONSUMER_CONCURRENCY`, `DB_POOL_SIZE`
(partition тоог 1/3/6/12 болгож туршихад).

Тусгаарлалт: dev backend (:3000/:3001, DB `eduud`, topic `auction.bids`, group `bid-processor`)-д хүрэхгүй.
Туршилт `lt-bids-<run>` topic, `lt-<run>` group ашиглаж, дууссаны дараа topic-ийг устгахыг оролдоно.

## Профайл

- `ramp`: 100 -> 300 -> 600 -> 1000 -> 1500 rps, шат бүр 30 с, хооронд 5 с өсөлт (нийт 170 с). Auction бүр санамсаргүй.
  Шат бүрийн хоцролт `s1..s5` tag-аар тусдаа гарна.
- `hot`: 300 rps x 30 с, бүгд ЭХНИЙ auction дээр (soft-close-ийн burst, нэг partition/нэг мөр түгжээ).

HTTP статус: kafka 202 (PENDING), direct 200 = `accepted`; 400 домэйн татгалзал = `rejected` (алдаа биш);
5xx, сүлжээ, 401 болон бусад = `errors`.

## Хэмжүүрүүдийн утга

- **accepted / rejected / errors** (k6): API-ийн хариугаар. Kafka-д accepted гэдэг нь "queue-д орсон",
  DB-д бичигдсэн гэсэн үг БИШ.
- **HTTP хоцролт** (k6 `http_req_duration{name:bid}`): клиентийн хүлээсэн хугацаа. Kafka-д broker ack хүртэл,
  direct-д DB транзакц дуустал.
- **E2E хоцролт (DB)**: `bids.created_at - bids.received_at` (мс) - API хүлээн авсан агшнаас DB-д бичигдтэл.
  Kafka-н queue хүлээлтийг (consumer lag) илрүүлэх гол үзүүлэлт. Prometheus-н `bids_end_to_end_seconds` ижил зүйл.
- **DB throughput**: `bid_requests` мөрийн тоо / (сүүлийн `processed_at` - эхний `received_at`) - систем
  бодитоор боловсруулсан хурд. Ачаалал > чадавх үед энэ нь оролтын rps-ээс бага, drain хугацаа урт болно.
- **АЛДАГДСАН санал**: kafka: `k6 202 - bid_requests`; direct: `k6 200 - ACCEPTED мөр`. 0 байх ёстой.
- **Эрэмбийн шалгалт** (`analyze.txt` §2, бүгд 0 байх ёстой): давхар `bid_id`, auction дотор давхар үнэ,
  `created_at` ба `kafka_offset`-ийн дарааллаар үнэ өсөөгүй тохиолдол, `bids` <-> ACCEPTED `bid_requests`
  таарахгүй байдал, `auctions.bid_count`/`current_price` ба token ledger-ийн зөрүү. §2b: үнийн алхам
  тасралтгүй эсэх (`gap = 0`). `received_at_out_of_offset_order` нь мэдээллийн шинжтэй: producer-ийн
  зэрэгцээ HTTP thread-ээс болж `received_at` offset-ийн дарааллаас бага зэрэг зөрж болно.
- **bids_batch_size** (Prometheus): consumer-ийн багцын хэмжээ; ачаалал нэмэгдэхэд өсөх нь batching-ийн ашиг.
- **Drain хугацаа**: k6 дууссанаас хойш consumer хэр удаан боловсруулсан (direct-д ~0).

## Анхаарах зүйл (хязгаарлалт)

- Нэг зөөврийн компьютер: k6, JVM backend, Postgres, Kafka бүгд нэг CPU/диск хуваалцана. k6 өөрөө 1500 rps
  үед CPU идэх тул үр дүн нь үнэмлэхүй тоо биш, харьцуулалтын (kafka vs direct) шинжтэй. Ажиллуулалт бүрийг
  давтаж (>= 3), дундажлах нь зүйтэй. Бусад ачаалалтай програмыг хаа.
- Kafka нь Docker дахь НЭГ broker, replication 1: сүлжээний хоцролт, олон broker-ийн replication-ийн зардал
  тусгагдаагүй. Бодит production-д Kafka-н хоцролт өндөр, харин throughput-ийн өргөжилт илүү.
- Postgres мөн Docker-т, `DB_POOL_SIZE` анхдагч 20 - direct горимын гол саад нь энэ pool ба мөр түгжээ.
- Seed-ийн auction-ууд ~12 цагийн раундтай тул туршилтын явцад дуусахгүй. Token 2000 x 300 хэрэглэгч
  = 600 000, ramp-ийн ~100 000 саналд хүрэлцээтэй.
- Нэвтрэлт (Argon2) setup-д 300 хэрэглэгчийг 20-аар багцлан ~13 с авна; JWT access token 15 минут (900 с) -
  ramp (170 с) дотор дуусахгүй.

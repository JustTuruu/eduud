# Lab 13–14 — Хамгаалах үеийн тайлбар (ярих текст)

> Энэ файлыг харж байгаад багшид тайлбарлана. Хэсэг бүр: **юу хийсэн → яагаад → юуг харуулах**.
> Дэлгэрэнгүй техник тайлбар: [monitoring/README.md](../../monitoring/README.md), [dora/README.md](../../dora/README.md).

---

## Lab 13 — Prometheus, Grafana ашиглан хяналтын самбар

### 1. Зорилго (1 өгүүлбэр)

"Манай E-Duud backend яг одоо хэр ачаалалтай, хэр хурдан ажиллаж байгааг бодит хугацаанд харах, асуудал гарвал автоматаар анхааруулга өгөх систем хийсэн."

### 2. Бүтэц — 3 хэсэг

```
 k6 ачаалал ──HTTP──► Backend (Spring Boot) ──► Kafka ──► PostgreSQL
                         │
                         │  /actuator/prometheus  (метрик гаргана)
                         ▼
                    Prometheus :9090   ← 5 секунд тутам метрик татна (scrape)
                         │                + alert дүрэм шалгана
                         ▼
                    Grafana :3002      ← график зурна (PromQL асуулга)
```

- **Micrometer** — Spring Boot доторх метрик цуглуулах сан. Counter (тоолуур), Timer (хугацаа), Gauge (одоогийн утга) гэсэн 3 төрөл ашигласан.
- **Prometheus** — метрикийг цаг хугацааны цуваа болгон хадгалдаг өгөгдлийн сан. Өөрөө backend руу очиж татдаг (pull загвар).
- **Grafana** — Prometheus-ээс өгөгдөл уншиж самбар зурдаг UI.

### 3. Лабын 8 алхам хаана хийгдсэн бэ

| №   | Алхам               | Хаана                                          | Юу гэж хэлэх                                                                                        |
| --- | ------------------- | ---------------------------------------------- | --------------------------------------------------------------------------------------------------- |
| 1   | Docker Compose      | `monitoring/docker-compose.yml`                | postgres, kafka, backend, prometheus, grafana — 5 сервис нэг командаар асна                         |
| 2   | Metrics endpoint    | `/actuator/prometheus`                         | Spring Boot Actuator + Micrometer Prometheus registry. `/metrics`-ийн оронд Spring-ийн стандарт зам |
| 3   | Prometheus тохиргоо | `monitoring/prometheus/prometheus.yml`         | `backend:3000/actuator/prometheus`-ийг scrape target болгосон, 5с интервал                          |
| 4   | Бүгдийг ажиллуулах  | `docker-compose up -d --build`                 |                                                                                                     |
| 5   | Prometheus шалгах   | http://localhost:9090/targets                  | `eduud-backend` target **UP** байгааг харуулна                                                      |
| 6   | Grafana холбох      | `monitoring/grafana/provisioning/datasources/` | Data source-ийг гараар биш, файлаар автоматаар холбосон (provisioning)                              |
| 7   | Dashboard           | `monitoring/grafana/dashboards/eduud.json`     | 8 panel, мөн автоматаар ачаалагдана                                                                 |
| 8   | Alert               | `monitoring/prometheus/alerts.yml`             | 3 дүрэм                                                                                             |

### 4. Цуглуулж буй метрикүүд (даалгавар: 2-оос доошгүй)

Өөрсдөө нэмсэн (custom, бизнесийн) метрикүүд:

| Метрик                               | Төрөл             | Юуг хэмждэг                                                                                 |
| ------------------------------------ | ----------------- | ------------------------------------------------------------------------------------------- |
| `bids_received_total{mode, outcome}` | Counter           | Ирсэн санал. outcome: `queued` (Kafka-д орсон), `accepted`, `rejected` (4xx), `error` (5xx) |
| `bids_request_seconds`               | Timer (histogram) | Саналын хүсэлтийг боловсруулах хугацаа                                                      |
| `auctions_live`                      | Gauge             | Яг одоо явагдаж буй дуудлагын тоо                                                           |
| `bids_processed_total{result}`       | Counter           | Kafka consumer-ийн шийдвэр: accepted / rejected / duplicate                                 |
| `bids_end_to_end_seconds`            | Timer             | Санал API-д ирснээс DB-д бичигдэх хүртэлх хугацаа (p50/p95/p99)                             |

Мөн Spring-ийн стандарт `http_server_requests_seconds` (HTTP хүсэлтийн тоо, хариу өгөх хугацаа).

**Яагаад эдгээрийг сонгосон бэ:** миний дипломын гол сэдэв бол санал (bid)-ийг Kafka queue-ээр боловсруулах. Тиймээс зөвхөн ерөнхий HTTP биш, саналын урсгал бүр (хүлээн авсан → queue → боловсруулсан) хэр хурдан, хэр алдаатай явж байгааг харах хэрэгтэй.

### 5. Dashboard — 8 panel

1. HTTP хүсэлт/сек
2. HTTP хариу өгөх хугацаа p50/p95
3. Санал/сек (outcome-оор)
4. Боловсруулалт (result-аар)
5. Bid end-to-end p50/p95/p99
6. Идэвхтэй дуудлага
7. Bid request p95 (mode-оор)
8. JVM heap ашиглалт

Жишээ PromQL (асуувал): `sum by (outcome) (rate(bids_received_total[1m]))` — сүүлийн 1 минутын секунд тутмын санал.

### 6. Alert дүрмүүд

| Alert               | Нөхцөл                                 | Утга учир                         |
| ------------------- | -------------------------------------- | --------------------------------- |
| `BidProcessingSlow` | end-to-end p95 > 0.5с, 30с үргэлжилбэл | Санал удаан боловсруулагдаж байна |
| `HighBidErrorRate`  | алдаатай санал > 5%, 1 мин үргэлжилбэл | Жишээ нь Kafka унасан (503)       |
| `BackendDown`       | `up == 0`, 30с                         | Backend хариу өгөхгүй             |

`for:` хугацаа нь түр зуурын огцом өсөлтөд дуудлага (false alarm) өгөхгүйн тулд.

### 7. Хиймэл ачаалал ба үр дүн (даалгаврын 3-р хэсэг)

`monitoring/load.sh` → эхлээд 100 хэрэглэгч, 6 дуудлага seed хийнэ, дараа нь k6 ~4 минут ачаалал өгнө:
5 → 30 → 80 → **150 rps (оргил)** → 10 rps.

Бодит үр дүн (2026-12-07, kafka горим):

| Үзүүлэлт       | Утга    |
| -------------- | ------- |
| Нийт санал     | 13 449  |
| Алдаа          | 0       |
| End-to-end p95 | ≈ 16 мс |
| HTTP p95       | ≈ 12 мс |

Screenshot: [lab13/dashboard.jpg](lab13/dashboard.jpg) — график ачааллын дагуу өсөж, оргилд хүрээд буурч байгаа нь харагдана.

### 8. Асууж магадгүй зүйлс

- **Яагаад Grafana 3001 биш 3002 дээр вэ?** — 3000 нь API, 3001 нь backend-ийн Socket.IO (real-time) порт. Давхцахгүйн тулд 3002.
- **Яагаад backend 3200 дээр вэ?** — Миний dev backend 3000/3001-д ажиллаж байдаг, тэдэнд хүрэхгүйн тулд тусдаа стек.
- **Pull vs push?** — Prometheus өөрөө татдаг (pull). Давуу тал: target унасныг шууд мэднэ (`up` метрик → `BackendDown` alert).
- **Histogram vs quantile?** — `bids_request_seconds` histogram тул Grafana дээр `histogram_quantile`-аар ямар ч percentile тооцож болно; `bids_end_to_end` нь app дотор тооцсон p50/p95/p99.
- **Gauge DB-г ачаалахгүй юу?** — 5 секунд тутам нэг `count(*)` асуулга, маш бага.

### 9. Демо (хэрэв шууд харуулах бол)

```bash
cd monitoring
docker-compose up -d --build     # ~1 мин
./load.sh                        # seed + 4 мин ачаалал
```

Нээх: http://localhost:3002 (admin/admin) → "E-Duud — Хяналтын самбар"; http://localhost:9090/targets, /alerts.
Alert-ыг харуулах бол ачаалал явж байхад: `docker-compose stop kafka` → 1 минутын дараа `HighBidErrorRate` FIRING.
Унтраах: `docker-compose down -v`.

---

## Lab 14 — DORA Metrics, Sprint Retrospective

### 1. Зорилго

"Манай багийн хүргэлтийн гүйцэтгэлийг DORA-ийн 4 үзүүлэлтээр хэмжиж, Elite/High/Medium/Low ангилалд харьцуулаад, Retrospective хийж сайжруулах алхам гаргасан."

### 2. DORA-ийн 4 үзүүлэлт

| Үзүүлэлт              | Асуулт                                        | Томьёо                                |
| --------------------- | --------------------------------------------- | ------------------------------------- |
| Deployment Frequency  | Хэр олон deploy хийдэг вэ?                    | deploy тоо / хоног                    |
| Lead Time for Changes | Код бичсэнээс production хүрэх хугацаа        | deploy цаг − commit цаг (медиан)      |
| Change Failure Rate   | Deploy-ийн хэдэн хувь нь асуудал үүсгэсэн бэ? | амжилтгүй deploy / нийт × 100%        |
| Time to Restore       | Асуудлыг хэр хурдан зассан бэ?                | засагдсан цаг − эвдэрсэн цаг (медиан) |

Эхний 2 нь **хурд**, сүүлийн 2 нь **тогтвортой байдал**.

### 3. Өгөгдлийг хаанаас авсан бэ — `dora/dora.py`

Гараар Excel-д бөглөхийн оронд скрипт бичиж, төслийн бодит түүхээс тооцоолсон. 3 эх сурвалж:

- **git** — main дээрх commit бүр = 1 deploy. Дараагийн commit `fix`/`revert`/`засвар` гэсэн бол өмнөх deploy-г "амжилтгүй" гэж тооцно; fix commit-ийн цаг = сэргээсэн цаг.
- **ci** — GitHub Actions-ийн main дээрх run бүр = deploy; `failure` = амжилтгүй; дараагийн ногоон run = сэргээсэн.
- **sample** — багшийн өгсөн жишиг өгөгдөл (`dora/sample_deployments.csv` загвартай).

```bash
python3 dora/dora.py                       # git
python3 dora/dora.py --source ci --out dora/out-ci
python3 dora/dora.py --source sample --sample dora/sample_deployments.csv --out dora/out-sample
```

Гаралт: `dora_summary.csv` (Excel/Google Sheets-д шууд нээгдэнэ), `deployments.csv`, `dora_report.md`.

### 4. Үр дүн ба ангилал

| Үзүүлэлт                 | Git (71 deploy, 47 хоног) | CI (10 run)      | Жишиг өгөгдөл    |
| ------------------------ | ------------------------- | ---------------- | ---------------- |
| Deployment Frequency     | 1.51/өдөр — **Elite**     | 0.68/өдөр — High | 0.58/өдөр — High |
| Lead Time (медиан)       | 0 ц\* — Elite             | 0.05 ц — Elite   | 20.3 ц — High    |
| Change Failure Rate      | 12.7% — Elite             | **90% — Low**    | 25% — High       |
| Time to Restore (медиан) | 0.29 ц — Elite            | сэргээгдээгүй    | 2.6 ц — High     |

\* main руу шууд push хийдэг тул commit = deploy, Lead Time бараг 0 — энэ нь бодит биш, хязгаарлалт.

Ангиллын босго — 2021 Accelerate State of DevOps тайлан:

|           | Elite    | High           | Medium         | Low        |
| --------- | -------- | -------------- | -------------- | ---------- |
| DF        | өдөрт ≥1 | 7 хоногт ≥1    | сард ≥1        | сард <1    |
| Lead Time | <1 цаг   | ≤1 долоо хоног | ≤6 сар         | >6 сар     |
| CFR       | ≤15%     | ≤30%           | ≤45%           | >45%       |
| TTR       | <1 цаг   | <1 өдөр        | <1 долоо хоног | түүнээс их |

### 5. Гол дүгнэлт (заавал хэлэх)

"Git-ээр харахад бид **Elite** мэт харагдаж байна — өдөрт 1.5 удаа хүргэдэг, fix хурдан. Гэхдээ CI-ийн бодит өгөгдөл эсрэгээрээ: **main дээрх 10 run-ийн 9 нь унасан**, тэгсэн хэрнээ push үргэлжилсэн. Өөрөөр хэлбэл бид **хурдан хүргэж байгаа ч чанарын хаалт байхгүй**. Энэ нь Retrospective-ийн гол сэдэв болсон."

Мөн аргачлалын хязгаарлалт: commit-ийн нэрээр fix-ийг таних нь heuristic; тусдаа production deploy байхгүй.

### 6. Retrospective — 3 асуулт

Бүрэн баримт: [lab14-retrospective.md](lab14-retrospective.md)

- **Юу сайн болсон бэ?** Kafka bid pipeline + k6 load test харьцуулалт; CI, PMD, OSV scan, Dependabot; unit test; жижиг алхмаар тогтмол хүргэлт.
- **Юуг сайжруулах вэ?** CI улаан байхад push хийсэн; UI-ийн fix commit олон; PR/code review байхгүй; commit нэрлэлт нэг загваргүй.
- **Дараа юуг өөрчлөх вэ?** Push-ээс өмнө локал тест; main-д PR + CI green шаардах; Conventional Commits.

### 7. Action items (5)

| №   | Алхам                                               | Сайжруулах DORA үзүүлэлт |
| --- | --------------------------------------------------- | ------------------------ |
| 1   | main-д branch protection + PR, CI ногоон байж merge | CFR (90% → <15%)         |
| 2   | Conventional Commits (`feat:`/`fix:`)               | CFR, TTR-ийн нарийвчлал  |
| 3   | Жижиг, нэг зорилготой PR                            | DF, Lead Time            |
| 4   | Tag-тай release, энгийн CD pipeline                 | DF, TTR                  |
| 5   | k6 smoke шалгалтыг CI-д оруулах                     | CFR                      |

Дараагийн sprint-ийн төгсгөлд `dora.py`-г дахин ажиллуулж өмнөхтэй харьцуулна — сайжруулалт хэмжигдэхүйц болно.

### 8. Асууж магадгүй зүйлс

- **Яагаад гараар биш скриптээр?** — Давтагдахуйц: sprint бүрийн төгсгөлд нэг командаар дахин тооцно.
- **Git ба CI яагаад зөрүүтэй вэ?** — Git нь commit-ийн нэрээс таамагладаг; CI бол бодит тест үр дүн тул илүү найдвартай.
- **Lead Time 0 яагаад?** — PR ашигладаггүй, шууд push. PR ашиглаж эхэлбэл (action item 1) бодитоор хэмжигдэнэ.

---

## Хүлээлгэж өгөх зүйлс (deliverable)

| Лаб | Шаардлага            | Файл                                                      |
| --- | -------------------- | --------------------------------------------------------- |
| 13  | docker-compose.yml   | `monitoring/docker-compose.yml`                           |
| 13  | Dashboard screenshot | `docs/labs/lab13/dashboard.jpg`                           |
| 13  | Богино тайлбар       | `monitoring/README.md`, энэ файл                          |
| 14  | DORA хүснэгт         | `dora/out/dora_summary.csv` (+ `out-ci`, `out-sample`)    |
| 14  | Retrospective баримт | `docs/labs/lab14-retrospective.md` (TODO хэсгийг бөглөнө) |

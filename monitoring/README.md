# Lab 13 — Prometheus + Grafana хяналт

E-Duud backend-ийн (Spring Boot) метрикийг Prometheus цуглуулж, Grafana самбарт харуулна. Дээр нь
анхааруулгын (alert) дүрэм тохируулсан. Стек нь `backend-spring/docker-compose.yml`-ээс **тусдаа**,
бие даасан (`name: eduud-monitoring`) тул dev орчинтой порт зөрчихгүй.

## Ухагдахуунууд

| Нэр               | Тайлбар                                                                                    |
| ----------------- | ------------------------------------------------------------------------------------------ |
| Prometheus        | Метрикийг цаг хугацааны цуваа (time series) болгон хадгалдаг мэдээллийн сан + alert engine |
| Grafana           | Prometheus-ээс өгөгдөл уншиж график/самбар зурдаг UI                                       |
| Micrometer        | Spring Boot-ын метрик цуглуулах API (Counter, Timer, Gauge)                                |
| Exporter endpoint | `/actuator/prometheus` — метрикийг Prometheus-ийн текст форматаар гаргадаг HTTP endpoint   |
| Scrape            | Prometheus тохируулсан интервалаар (5с) endpoint руу GET хийж метрик татах үйлдэл          |
| PromQL            | Prometheus-ийн query хэл, жишээ нь `rate(x_total[1m])`                                     |
| Alert rule        | PromQL нөхцөл + `for` хугацаа; биелэгдвэл alert идэвхжинэ (`alerts.yml`)                   |

## Архитектур

```
 k6 (load.sh) --HTTP--> backend :3200 --> Kafka --> consumer --> PostgreSQL
                          |  Micrometer
                          v
                 /actuator/prometheus
                          ^
                          | scrape 5с
                     Prometheus :9090 --(alerts.yml)--> Alerts
                          ^
                          | PromQL
                      Grafana :3002  (самбар eduud-overview)
```

## Лабын 8 алхам -> файл

| #   | Алхам                                                      | Файл                                                       |
| --- | ---------------------------------------------------------- | ---------------------------------------------------------- |
| 1   | Actuator + Micrometer dependency                           | `backend-spring/pom.xml`                                   |
| 2   | `/actuator/prometheus` нээх, `application` tag             | `backend-spring/src/main/resources/application.yml`        |
| 3   | Custom метрик (bids.received, bids.request, auctions.live) | `BidMetrics.java`, `AuctionGauges.java`, `BidService.java` |
| 4   | Prometheus scrape тохиргоо                                 | `prometheus/prometheus.yml`                                |
| 5   | Grafana datasource / dashboard provisioning                | `grafana/provisioning/`                                    |
| 6   | Самбар (8 панел)                                           | `grafana/dashboards/eduud.json`                            |
| 7   | Alert дүрэм                                                | `prometheus/alerts.yml`                                    |
| 8   | Ачаалал өгч шалгах + screenshot                            | `load.sh`, `../loadtest/bids.js` (demo профайл)            |

## Яагаад Grafana 3002 порт дээр вэ?

Grafana-ийн анхдагч порт 3000, лабын заавар 3001 гэж санал болгодог. Харин энд 3000 нь dev API,
3001 нь backend-ийн Socket.IO порт. Тиймээс Grafana-г host дээр **3002**-д гаргасан. Бусад порт:
backend 3200/3201, Prometheus 9090, postgres 55442 (Kafka host-д нээгдэхгүй).

## Ажиллуулах

```bash
cd monitoring
docker compose up -d --build     # postgres, kafka, backend, prometheus, grafana
./load.sh                        # seed (нэг удаа) + k6 demo ачаалал (~4 мин); шаардлага: k6
```

Параметр: `USERS` (100), `TOKENS` (5000), `AUCTIONS` (6), `BID_MODE` (kafka|direct; compose-ыг
`BID_MODE=direct docker compose up -d` гэж асаасан бол адил утга өгнө). `./load.sh seed` / `./load.sh run`
гэж тусад нь ажиллуулж болно. Seed хийсний дараа дуудлагын id `.auction_ids` файлд хадгалагдах тул
дахин seed хийхгүй.

Нээх хаягууд:

- Grafana: http://localhost:3002 (admin / admin) -> "E-Duud — Хяналтын самбар"
- Prometheus targets: http://localhost:9090/targets
- Prometheus alerts: http://localhost:9090/alerts
- Метрик: http://localhost:3200/actuator/prometheus

## Custom метрикүүд

| Метрик                           | Төрөл                     | Tag                                            | PromQL жишээ                                                                          |
| -------------------------------- | ------------------------- | ---------------------------------------------- | ------------------------------------------------------------------------------------- |
| `bids_received_total`            | Counter                   | mode, outcome (queued/accepted/rejected/error) | `sum by (outcome) (rate(bids_received_total[1m]))`                                    |
| `bids_request_seconds`           | Timer (histogram)         | mode, outcome                                  | `histogram_quantile(0.95, sum by (le, mode) (rate(bids_request_seconds_bucket[1m])))` |
| `bids_processed_total`           | Counter                   | result (accepted/rejected/duplicate)           | `sum by (result) (rate(bids_processed_total[1m]))`                                    |
| `bids_end_to_end_seconds`        | Summary (client quantile) | quantile                                       | `max by (quantile) (bids_end_to_end_seconds{quantile=~"0.5\|0.95\|0.99"})`            |
| `auctions_live`                  | Gauge                     | -                                              | `auctions_live`                                                                       |
| `http_server_requests_seconds_*` | Timer (histogram)         | uri, status                                    | `sum by (uri, status) (rate(http_server_requests_seconds_count[1m]))`                 |

## Alert-ийг идэвхжүүлэх

- `HighBidErrorRate`: kafka горимд `docker compose stop kafka` -> саналууд 503 болж error хувь өсөнө,
  1 минутын дараа alert FIRING болно. Сэргээх: `docker compose start kafka`.
- `BackendDown`: `docker compose stop backend`.
- `BidProcessingSlow`: `./load.sh`-ийн 150 rps оргил (spike) үед p95 өсөх эсэхийг /alerts дээр хар.

## Screenshot авах (хүргэх зүйл)

`./load.sh` ажиллаж байх үед (оргил үед) Grafana самбарыг бүтэн дэлгэцээр, мөн Prometheus `/alerts` хуудсыг
дарж зургийг хадгална:

![Dashboard](../docs/labs/lab13/dashboard.jpg)

Жишээ зураг: `docs/labs/lab13/dashboard.jpg` (2026-12-07, kafka горим, demo профайл: 13 449 санал, алдаа 0, end-to-end p95 ≈ 16 мс, HTTP p95 ≈ 12 мс). Тайланд өөрийн бүтэн дэлгэцийн зургийг солиж оруулна.

> `docker compose` команд танигдахгүй (plugin холбогдоогүй) бол `docker-compose` (v2 standalone)-г адилхан ашиглана; `load.sh` үүнийг өөрөө сонгоно.

## Цэвэрлэх

```bash
docker compose down -v           # контейнер + volume (postgres, grafana) устгана
rm -f .auction_ids .seed.log     # дараагийн seed-д шинэчлэх
```

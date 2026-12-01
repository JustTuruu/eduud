#!/usr/bin/env bash
# Bid боловсруулалтын load test: Kafka горим ба direct горимыг харьцуулна.
#
#   ./run.sh <kafka|direct> [ramp|hot]
#   SMOKE=1 ./run.sh kafka          # 10 секундын жижиг шалгалт (harness ажиллаж байгаа эсэх)
#
# АНХААР: dev backend (порт 3000/3001, DB `eduud`, topic `auction.bids`, group `bid-processor`)-д
# огт хүрэхгүй. Энд тусгаарлагдсан DB `eduud_loadtest`, порт 3100/3101, `lt-*` topic/group ашиглана.
set -euo pipefail

MODE="${1:-}"
PROFILE="${2:-ramp}"
[[ "$MODE" == "kafka" || "$MODE" == "direct" ]] || { echo "Хэрэглээ: $0 <kafka|direct> [ramp|hot]" >&2; exit 2; }
[[ "$PROFILE" == "ramp" || "$PROFILE" == "hot" ]] || { echo "Профайл: ramp | hot" >&2; exit 2; }

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
JAR="${JAR:-$HERE/../backend-spring/target/eduud-backend-spring-0.1.0.jar}"
PG_CONTAINER="${PG_CONTAINER:-backend-spring-postgres-1}"
PG_USER="eduud"
PG_PORT=55432
# Тогтмол, тусгаарлагдсан нэрс (dev орчинтой хэзээ ч давхцахгүй)
LT_DB="eduud_loadtest"
LT_PORT=3100
LT_SOCKET_PORT=3101
BASE_URL="http://localhost:$LT_PORT"
USERS="${USERS:-300}"
TOKENS="${TOKENS:-2000}"
AUCTIONS="${AUCTIONS:-12}"
DRAIN_MAX="${DRAIN_MAX:-60}"   # consumer-ийг хүлээх дээд хугацаа (сек)

RUNID="$MODE-$PROFILE-$(date +%Y%m%d-%H%M%S)"
[[ "${SMOKE:-0}" == "1" ]] && RUNID="smoke-$RUNID"
RESULTS="$HERE/results/$RUNID"
mkdir -p "$RESULTS"
TOPIC="lt-bids-$RUNID"
GROUP="lt-$RUNID"

SERVER_PID=""
WATCHER_PID=""
cleanup() {
  [[ -n "${WATCHER_PID:-}" ]] && kill "$WATCHER_PID" 2>/dev/null || true
  # Зөвхөн өөрийн асаасан server-ийн pid-ийг зогсооно
  if [[ -n "$SERVER_PID" ]] && kill -0 "$SERVER_PID" 2>/dev/null; then
    echo ">> Server (pid $SERVER_PID) зогсоож байна"
    kill "$SERVER_PID" 2>/dev/null || true
    for _ in $(seq 1 20); do kill -0 "$SERVER_PID" 2>/dev/null || break; sleep 0.5; done
    kill -9 "$SERVER_PID" 2>/dev/null || true
  fi
}
trap cleanup EXIT INT TERM

psql_admin() { docker exec -i "$PG_CONTAINER" psql -U "$PG_USER" -d postgres -v ON_ERROR_STOP=1 "$@"; }
psql_lt()    { docker exec -i "$PG_CONTAINER" psql -U "$PG_USER" -d "$LT_DB" -v ON_ERROR_STOP=1 "$@"; }
q() { psql_lt -At -c "$1"; }

# Бүх процесст дамжих тусгаарлагдсан орчин (тодорхой export: shell-ийн DB_URL гэх мэтийг дарна)
export DB_URL="jdbc:postgresql://localhost:$PG_PORT/$LT_DB"
export DB_USER="$PG_USER" DB_PASSWORD="${DB_PASSWORD:-eduud}"
export PORT="$LT_PORT" SOCKET_PORT="$LT_SOCKET_PORT"
export BID_MODE="$MODE" BID_TOPIC="$TOPIC" BID_CONSUMER_GROUP="$GROUP"
SERVER_JAVA_OPTS="${JAVA_OPTS:--Xms1g -Xmx2g}"
export OTP_PROVIDER=mock WIRE_MODE=test
unset FLYWAY_BASELINE_VERSION || true

[[ -f "$JAR" ]] || { echo "Jar олдсонгүй: $JAR" >&2; exit 1; }
echo "== Run $RUNID  (mode=$MODE profile=$PROFILE db=$LT_DB topic=$TOPIC group=$GROUP)"
echo "   үр дүн: $RESULTS"

# Порт чөлөөтэй эсэх (3100/3101 өөр юманд эзлэгдсэн бол зогсоно)
for p in $LT_PORT $LT_SOCKET_PORT; do
  if lsof -iTCP:"$p" -sTCP:LISTEN >/dev/null 2>&1; then echo "Порт $p эзлэгдсэн байна" >&2; exit 1; fi
done

echo ">> 1/7 DB $LT_DB-г дахин үүсгэж байна"
psql_admin -c "DROP DATABASE IF EXISTS $LT_DB WITH (FORCE)" -c "CREATE DATABASE $LT_DB OWNER $PG_USER" >/dev/null

echo ">> 2/7 Seed: --seed --seed-loadtest (users=$USERS tokens=$TOKENS auctions=$AUCTIONS)"
# Seed нь Flyway migration-г ажиллуулж, дараа нь процесс өөрөө дуусна
java ${JAVA_OPTS:-} -jar "$JAR" --seed --seed-loadtest --users="$USERS" --tokens="$TOKENS" --auctions="$AUCTIONS" \
  >"$RESULTS/seed.log" 2>&1 || { echo "Seed алдаатай, харах: $RESULTS/seed.log" >&2; tail -20 "$RESULTS/seed.log" >&2; exit 1; }
AUCTION_IDS="$(grep -E '^LOADTEST_AUCTION_IDS=' "$RESULTS/seed.log" | tail -1 | cut -d= -f2-)"
[[ -n "$AUCTION_IDS" ]] || { echo "LOADTEST_AUCTION_IDS олдсонгүй" >&2; exit 1; }
echo "   auction-ууд: $(echo "$AUCTION_IDS" | tr ',' '\n' | wc -l | tr -d ' ')"
# Сануулга: seed-ийн auction-ууд ~12 цагийн раундтай тул туршилтын явцад дуусахгүй (ends_at шалгана)
q "SELECT 'auction min ends_at: ' || min(ends_at) FROM auctions WHERE title LIKE 'Load test auction%'"

echo ">> 3/7 Server асааж байна (порт $LT_PORT)"
# Өөрийн session-д (setsid) nohup-оор асаана: process-group-ийн SIGTERM/SIGINT-д өртөхгүй.
# perl setsid нь exec хийдэг тул $! нь java-ийн pid болно.
nohup perl -MPOSIX -e 'POSIX::setsid(); exec @ARGV' java $SERVER_JAVA_OPTS -jar "$JAR" >"$RESULTS/server.log" 2>&1 &
SERVER_PID=$!
echo "$SERVER_PID" >"$RESULTS/server.pid"
SERVER_START_TS="$(date '+%Y-%m-%d %H:%M:%S')"
echo "server start: $SERVER_START_TS (pid $SERVER_PID)" >"$RESULTS/timestamps.txt"
K6_DONE_FLAG="$RESULTS/.k6-done"
rm -f "$K6_DONE_FLAG"
# Watcher: k6 дуустал server үхвэл server-alive.txt-д цагийг бичнэ
(
  while [[ ! -f "$K6_DONE_FLAG" ]]; do
    if ! kill -0 "$SERVER_PID" 2>/dev/null; then
      echo "server DIED before k6 finished at $(date '+%Y-%m-%d %H:%M:%S') (pid $SERVER_PID)" >>"$RESULTS/server-alive.txt"
      echo "server exit: $(date '+%Y-%m-%d %H:%M:%S') (watcher, before k6 end)" >>"$RESULTS/timestamps.txt"
      exit 0
    fi
    sleep 1
  done
) &
WATCHER_PID=$!
for i in $(seq 1 90); do
  if curl -fsS "$BASE_URL/actuator/health" 2>/dev/null | grep -q '"UP"'; then echo "   health UP (${i}s)"; break; fi
  kill -0 "$SERVER_PID" 2>/dev/null || { echo "Server унасан, харах: $RESULTS/server.log" >&2; tail -30 "$RESULTS/server.log" >&2; exit 1; }
  [[ $i -eq 90 ]] && { echo "Health 90с-д UP болсонгүй" >&2; exit 1; }
  sleep 1
done
# Kafka consumer partition авах хугацаа
[[ "$MODE" == "kafka" ]] && sleep 5

echo ">> 4/7 k6 ажиллаж байна"
K6_OUT=()
[[ "${K6_RAW:-0}" == "1" ]] && K6_OUT=(--out "json=$RESULTS/k6-raw.json.gz")
echo "k6 start: $(date '+%Y-%m-%d %H:%M:%S')" >>"$RESULTS/timestamps.txt"
set +e
BASE_URL="$BASE_URL" AUCTION_IDS="$AUCTION_IDS" PROFILE="$PROFILE" BID_MODE="$MODE" \
  RESULTS_DIR="$RESULTS" USERS="$USERS" PASSWORD="loadtest123" \
  k6 run --quiet --summary-export "$RESULTS/k6-summary-export.json" ${K6_OUT[@]+"${K6_OUT[@]}"} "$HERE/bids.js" 2>&1 | tee "$RESULTS/k6.log"
K6_RC=${PIPESTATUS[0]}
set -e
touch "$K6_DONE_FLAG"
echo "k6 end: $(date '+%Y-%m-%d %H:%M:%S')" >>"$RESULTS/timestamps.txt"
echo "   k6 exit code: $K6_RC"
[[ -f "$RESULTS/k6-counts.json" ]] || { echo "k6-counts.json үүсээгүй" >&2; exit 1; }
K6_ACC=$(jq -r .accepted "$RESULTS/k6-counts.json")
K6_REJ=$(jq -r .rejected "$RESULTS/k6-counts.json")
K6_ERR=$(jq -r .errors "$RESULTS/k6-counts.json")

echo ">> 5/7 Consumer-ийг хүлээж байна (дээд $DRAIN_MAX с)"
prev=-1; stable=0; waited=0; cnt=0
while [[ $waited -lt $DRAIN_MAX ]]; do
  cnt=$(q "SELECT count(*) FROM bid_requests")
  if [[ "$cnt" -ge "$K6_ACC" && "$K6_ACC" -gt 0 ]]; then break; fi   # 2xx бүр боловсруулагдсан
  if [[ "$cnt" == "$prev" ]]; then stable=$((stable+1)); else stable=0; fi
  [[ $stable -ge 5 ]] && break                                         # 5с өөрчлөлтгүй
  prev=$cnt; waited=$((waited+1)); sleep 1
done
echo "   bid_requests=$cnt (хүлээсэн: ${waited}с)"
DRAIN_SEC=$waited

echo ">> 6/7 DB шинжилгээ (analyze.sql) + Prometheus"
psql_lt <"$HERE/analyze.sql" >"$RESULTS/analyze.txt" 2>&1 || true
curl -fsS "$BASE_URL/actuator/prometheus" >"$RESULTS/prometheus.txt" 2>/dev/null || echo "   prometheus уншигдсангүй"
grep -E '^(bids_processed_total|bids_end_to_end_seconds|bids_batch_size)' "$RESULTS/prometheus.txt" >"$RESULTS/prometheus-bids.txt" || true

DB_REQ=$cnt
DB_ACC=$(q "SELECT count(*) FROM bid_requests WHERE status='ACCEPTED'")
DB_REJ=$(q "SELECT count(*) FROM bid_requests WHERE status='REJECTED'")
DB_BIDS=$(q "SELECT count(*) FROM bids")
# Алдагдсан санал: kafka-д 202 бүр bid_requests мөр болох ёстой; direct-д 200 бүр ACCEPTED мөр болох ёстой
if [[ "$MODE" == "kafka" ]]; then LOST=$((K6_ACC - DB_REQ)); else LOST=$((K6_ACC - DB_ACC)); fi
read -r LAT <<<"$(q "SELECT coalesce(round((percentile_cont(0.5) WITHIN GROUP (ORDER BY ms))::numeric,1),0)||' / '||coalesce(round((percentile_cont(0.95) WITHIN GROUP (ORDER BY ms))::numeric,1),0)||' / '||coalesce(round((percentile_cont(0.99) WITHIN GROUP (ORDER BY ms))::numeric,1),0)||' / '||coalesce(round(max(ms)::numeric,1),0) FROM (SELECT extract(epoch FROM (created_at-received_at))*1000 AS ms FROM bids WHERE received_at IS NOT NULL) t" | tr -d ' ')"
TPS=$(q "SELECT coalesce(round((count(*)/nullif(extract(epoch FROM (max(processed_at)-min(received_at))),0))::numeric,1),0) FROM bid_requests")
HTTP_P=$(jq -r '"\(.latency_ms.med|.*10|round/10) / \(.latency_ms.p95|.*10|round/10) / \(.latency_ms.p99|.*10|round/10) / \(.latency_ms.max|.*10|round/10)"' "$RESULTS/k6-counts.json")

echo ">> 7/7 Server зогсоно"
cleanup; SERVER_PID=""
echo "server exit (stopped by run.sh): $(date '+%Y-%m-%d %H:%M:%S')" >>"$RESULTS/timestamps.txt"

# Kafka горимд туршилтын topic-уудыг цэвэрлэнэ (зөвхөн lt-* нэртэйг)
if [[ "$MODE" == "kafka" ]]; then
  for t in "$TOPIC" "$TOPIC.DLT"; do
    docker exec backend-spring-kafka-1 sh -c "kafka-topics.sh --bootstrap-server localhost:9092 --delete --topic '$t' 2>/dev/null || /opt/kafka/bin/kafka-topics.sh --bootstrap-server localhost:9092 --delete --topic '$t' 2>/dev/null" >/dev/null 2>&1 || true
  done
fi

SUMMARY="$RESULTS/summary.txt"
{
  echo "=================== ДҮН: $RUNID ==================="
  printf "%-34s %s\n" "mode / profile"                  "$MODE / $PROFILE"
  printf "%-34s %s\n" "k6 accepted / rejected / errors" "$K6_ACC / $K6_REJ / $K6_ERR"
  printf "%-34s %s\n" "HTTP хоцролт p50/p95/p99/max мс" "$HTTP_P"
  printf "%-34s %s\n" "DB bid_requests (ACC/REJ)"       "$DB_REQ ($DB_ACC / $DB_REJ)"
  printf "%-34s %s\n" "DB bids мөр"                     "$DB_BIDS"
  printf "%-34s %s\n" "АЛДАГДСАН санал (k6 2xx - DB)"   "$LOST"
  printf "%-34s %s\n" "E2E (DB) p50/p95/p99/max мс"     "$LAT"
  printf "%-34s %s\n" "DB throughput (req/сек)"         "$TPS"
  printf "%-34s %s\n" "Drain хүлээсэн (сек)"            "$DRAIN_SEC"
  echo "Дэлгэрэнгүй: $RESULTS/{analyze.txt,prometheus-bids.txt,k6-counts.json}"
} | tee "$SUMMARY"

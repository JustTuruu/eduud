#!/usr/bin/env bash
# Lab 13: seed + k6 ачаалал (demo профайл). Хэрэглээ: ./load.sh [seed|run|all]
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CMD="${1:-all}"
USERS="${USERS:-100}"
TOKENS="${TOKENS:-5000}"
AUCTIONS="${AUCTIONS:-6}"
BID_MODE="${BID_MODE:-kafka}"
BASE_URL="http://localhost:3200"
IDS_FILE="$HERE/.auction_ids"
# `docker compose` plugin байхгүй орчинд docker-compose (v2 standalone)-ийг ашиглана
if docker compose version >/dev/null 2>&1; then COMPOSE=(docker compose); else COMPOSE=(docker-compose); fi

do_seed() {
  if [[ -s "$IDS_FILE" ]]; then
    echo "==> Seed өмнө нь хийгдсэн ($IDS_FILE). Дахин хийхийн тулд: docker compose down -v && rm $IDS_FILE"
    return
  fi
  echo "==> Seed: $USERS хэрэглэгч, $TOKENS token, $AUCTIONS дуудлага"
  "${COMPOSE[@]}" -f "$HERE/docker-compose.yml" run --rm backend \
    --seed --seed-loadtest --users="$USERS" --tokens="$TOKENS" --auctions="$AUCTIONS" \
    | tee "$HERE/.seed.log"
  local line
  line="$(grep '^LOADTEST_AUCTION_IDS=' "$HERE/.seed.log" | tail -1 || true)"
  if [[ -z "$line" ]]; then
    echo "АЛДАА: LOADTEST_AUCTION_IDS олдсонгүй ($HERE/.seed.log-г харна уу)" >&2
    exit 1
  fi
  echo "${line#LOADTEST_AUCTION_IDS=}" > "$IDS_FILE"
  echo "==> Дуудлагын id хадгалагдлаа: $IDS_FILE"
}

wait_backend() {
  echo "==> Backend бэлэн болохыг хүлээж байна ($BASE_URL/actuator/health)"
  for _ in $(seq 1 60); do
    if curl -fsS "$BASE_URL/actuator/health" 2>/dev/null | grep -q '"UP"'; then
      echo "==> Backend UP"
      return
    fi
    sleep 2
  done
  echo "АЛДАА: backend 2 минутын дотор UP болсонгүй. Эхлээд: docker compose up -d --build" >&2
  exit 1
}

do_run() {
  if [[ ! -s "$IDS_FILE" ]]; then
    echo "АЛДАА: $IDS_FILE байхгүй. Эхлээд ./load.sh seed ажиллуулна уу." >&2
    exit 1
  fi
  command -v k6 >/dev/null || { echo "АЛДАА: k6 суугаагүй байна (brew install k6)" >&2; exit 1; }
  wait_backend
  mkdir -p "$HERE/.k6"
  echo "==> k6 demo профайл (~4 минут), mode=$BID_MODE. Grafana: http://localhost:3002"
  BASE_URL="$BASE_URL" AUCTION_IDS="$(cat "$IDS_FILE")" BID_MODE="$BID_MODE" \
    USERS="$USERS" PASSWORD=loadtest123 RESULTS_DIR="$HERE/.k6" PROFILE=demo \
    k6 run "$HERE/../loadtest/bids.js"
}

case "$CMD" in
  seed) do_seed ;;
  run) do_run ;;
  all) do_seed; do_run ;;
  *) echo "Хэрэглээ: $0 [seed|run|all]" >&2; exit 2 ;;
esac

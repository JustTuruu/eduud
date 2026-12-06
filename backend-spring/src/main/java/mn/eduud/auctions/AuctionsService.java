package mn.eduud.auctions;

import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import mn.eduud.buynow.BuyNowService;
import mn.eduud.common.ApiException;
import mn.eduud.common.Ids;
import mn.eduud.common.Rows;
import mn.eduud.config.AppProperties;
import mn.eduud.realtime.RealtimeGateway;
import mn.eduud.requests.AuctionRequestRules;
import mn.eduud.settlements.SettlementService;
import mn.eduud.wallet.CreditService;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;

@Service
public class AuctionsService {
  private static final Logger log = LoggerFactory.getLogger(AuctionsService.class);

  /** Prisma-ийн `include: { lastBidder: { select: { id, name, avatarUrl } } }`-тэй адил. */
  static final String LAST_BIDDER_JSON =
      "CASE WHEN lb.id IS NULL THEN NULL ELSE json_build_object('id', lb.id, 'name', lb.name, 'avatarUrl', lb.avatar_url) END";

  /** auctions хүснэгтийн бүх багана (Prisma-ийн field нэрээр). */
  static final String AUCTION_COLUMNS_BASE =
      "a.id, a.title, a.description, a.images, a.start_price, a.increment, a.soft_close_sec, a.extend_sec,"
          + " a.hard_close_at, a.starts_at, a.ends_at, a.current_price, a.bid_count, a.last_bidder_id, a.status,"
          + " a.created_by AS created_by_id, a.created_at, a.updated_at, a.rounds,"
          + " a.category_id, c.name AS category_name, a.seller_id, a.buy_now_price, a.bid_token_cost";

  private final JdbcClient db;
  private final Rows rows;
  private final TransactionTemplate tx;
  private final RealtimeGateway realtime;
  private final CreditService credit;
  private final SettlementService settlements;
  private final BuyNowService buyNow;
  private final int payDeadlineHours;
  /** Саналын үнэлгээ v: хуучин (snapshot-гүй) дуудлагад тохиргооны анхдагчийг харуулна. */
  private final String bidValueColumn;

  public AuctionsService(
      JdbcClient db,
      Rows rows,
      TransactionTemplate tx,
      RealtimeGateway realtime,
      CreditService credit,
      SettlementService settlements,
      BuyNowService buyNow,
      AppProperties props) {
    this.db = db;
    this.rows = rows;
    this.tx = tx;
    this.realtime = realtime;
    this.credit = credit;
    this.settlements = settlements;
    this.buyNow = buyNow;
    this.payDeadlineHours = props.orders().payDeadlineHours();
    // int тохиргоо тул SQL-д шууд оруулахад аюулгүй
    this.bidValueColumn = "COALESCE(a.bid_value_mnt, " + props.revenue().bidValueMnt() + ") AS bid_value_mnt";
  }

  // ---------- Public queries ----------

  public List<Map<String, Object>> list(String status) {
    String where;
    String order;
    if ("ended".equals(status)) {
      where = "a.status IN ('ended', 'settled')";
      order = "a.ends_at DESC";
    } else if (status != null && List.of("live", "scheduled", "draft", "settled", "cancelled", "sold").contains(status)) {
      where = "a.status = CAST(:status AS \"AuctionStatus\")";
      order = "a.ends_at ASC";
    } else {
      where = "a.status IN ('live', 'scheduled')";
      order = "a.ends_at ASC";
    }
    var q =
        db.sql(
            "SELECT a.id, a.title, a.images, a.increment, a.current_price, a.bid_count, a.starts_at, a.ends_at, a.status, a.rounds, a.category_id, c.name AS category_name, a.buy_now_price, a.bid_token_cost, "
                + bidValueColumn
                + ", "
                + LAST_BIDDER_JSON
                + " AS last_bidder FROM auctions a LEFT JOIN users lb ON lb.id = a.last_bidder_id"
                + " LEFT JOIN categories c ON c.id = a.category_id WHERE "
                + where
                + " ORDER BY "
                + order
                + " LIMIT 100");
    if (where.contains(":status")) q = q.param("status", status);
    return q.query(rows.camel()).list();
  }

  public Map<String, Object> detail(String id) {
    Map<String, Object> auction =
        db.sql(
                "SELECT "
                    + AUCTION_COLUMNS_BASE
                    + ", "
                    + bidValueColumn
                    + ", "
                    + LAST_BIDDER_JSON
                    + " AS last_bidder FROM auctions a LEFT JOIN users lb ON lb.id = a.last_bidder_id"
                    + " LEFT JOIN categories c ON c.id = a.category_id WHERE a.id = ? AND a.status <> 'draft'")
            .param(id)
            .query(rows.camel())
            .optional()
            .orElseThrow(() -> ApiException.notFound("Дуудлага худалдаа олдсонгүй"));
    List<Map<String, Object>> bids =
        db.sql(
                "SELECT b.id, b.price, b.created_at, COALESCE(b.received_at, b.created_at) AS received_at,"
                    + " json_build_object('id', u.id, 'name', u.name, 'avatarUrl', u.avatar_url) AS user"
                    + " FROM bids b JOIN users u ON u.id = b.user_id WHERE b.auction_id = ?"
                    + " ORDER BY COALESCE(b.received_at, b.created_at) DESC, b.price DESC LIMIT 50")
            .param(id)
            .query(rows.camel())
            .list();
    Map<String, Object> res = new LinkedHashMap<>(auction);
    res.put("bids", bids);
    res.put("serverTime", System.currentTimeMillis());
    return res;
  }

  /**
   * Хэрэглэгч энэ дуудлагад зарцуулсан төлбөртэй эрх ба үүнээс олсон худалдан авалтын кредит
   * (хожигдсон дуудлага дууссаны дараа; олгогдоогүй бол 0).
   */
  public Map<String, Object> myCredit(String auctionId, String userId) {
    Map<String, Object> r =
        db.sql(
                "SELECT (SELECT COALESCE(sum(tokens - bonus_tokens), 0) FROM bids WHERE auction_id = ? AND user_id = ?) AS paid_tokens,"
                    + " COALESCE((SELECT sum(amount) FROM credit_transactions"
                    + "   WHERE user_id = ? AND auction_id = ? AND kind = 'earned'), 0) AS credit_mnt")
            .params(auctionId, userId, userId, auctionId)
            .query(rows.camel())
            .single();
    Map<String, Object> out = new LinkedHashMap<>();
    out.put("paidTokens", ((Number) r.get("paidTokens")).intValue());
    out.put("creditMnt", ((Number) r.get("creditMnt")).intValue());
    return out;
  }

  // ---------- Lifecycle (админ) ----------

  /**
   * Админ draft auction-ыг нийтэлнэ: scheduled эсвэл шууд live. Хүсэлттэй (request_id) дуудлагыг
   * зөвхөн хүсэлт нь 'confirmed' (барааны эзэн нөхцөлийг зөвшөөрсөн) үед нийтэлнэ — нэг UPDATE дотор
   * шалгана тул эзний татгалзалттай уралдахгүй. Хүсэлтгүй legacy дуудлагад хамаарахгүй.
   */
  public Map<String, Object> publish(String auctionId) {
    Map<String, Object> a = findOrThrow(auctionId);
    if (!"draft".equals(a.get("status"))) throw ApiException.badRequest("Зөвхөн draft auction нийтлэх боломжтой.");
    boolean live = !((Instant) a.get("startsAt")).isAfter(Instant.now());
    int n =
        db.sql(
                "UPDATE auctions SET status = CAST(? AS \"AuctionStatus\"), updated_at = now()"
                    + " WHERE id = ? AND status = 'draft' AND (request_id IS NULL OR EXISTS"
                    + " (SELECT 1 FROM auction_requests r WHERE r.id = auctions.request_id AND r.status = 'confirmed'))")
            .params(live ? "live" : "scheduled", auctionId)
            .update();
    if (n == 0) {
      String reqStatus =
          db.sql(
                  "SELECT r.status::text FROM auctions a JOIN auction_requests r ON r.id = a.request_id WHERE a.id = ?")
              .param(auctionId)
              .query(String.class)
              .optional()
              .orElse(null);
      if (reqStatus != null && !AuctionRequestRules.canPublishAuction(reqStatus)) {
        throw ApiException.conflict("Барааны эзэн нөхцөлийг зөвшөөрөөгүй тул нийтлэх боломжгүй.");
      }
      throw ApiException.conflict("Дуудлага худалдааны төлөв өөрчлөгдсөн байна. Дахин оролдоно уу.");
    }
    if (live) realtime.emitToAuction(auctionId, "auction_started", Map.of("auctionId", auctionId));
    // Эхлэх/дуусах хугацааг AuctionScheduler өөрөө DB-ээс олж ажиллуулна (job товлох шаардлагагүй)
    return Map.of("ok", true);
  }

  public Map<String, Object> cancel(String auctionId) {
    // Саналтай байсан бол оролцогч бүрт төлбөртэй эрхийн кредит олгоно (ялагчгүй) — ижил транзакцид, idempotent
    List<CreditService.Earned> credits =
        tx.execute(
            s -> {
              String status =
                  db.sql("SELECT status::text FROM auctions WHERE id = ? FOR UPDATE")
                      .param(auctionId)
                      .query(String.class)
                      .optional()
                      .orElseThrow(() -> ApiException.notFound("Дуудлага худалдаа олдсонгүй"));
              if (!List.of("draft", "scheduled", "live").contains(status)) {
                throw ApiException.badRequest("Энэ төлөвт цуцлах боломжгүй.");
              }
              db.sql("UPDATE auctions SET status = 'cancelled', updated_at = now() WHERE id = ?")
                  .param(auctionId)
                  .update();
              return credit.awardForAuction(auctionId, null);
            });
    realtime.emitToAuction(auctionId, "auction_cancelled", Map.of("auctionId", auctionId));
    if (credits != null) {
      for (CreditService.Earned e : credits) {
        Map<String, Object> payload = credit.walletPayload(e.userId());
        payload.put("auctionId", auctionId);
        payload.put("creditEarnedMnt", e.amountMnt());
        realtime.emitToUser(e.userId(), "wallet_updated", payload);
      }
    }
    return Map.of("ok", true);
  }

  Map<String, Object> findOrThrow(String id) {
    return db.sql("SELECT id, status, starts_at, ends_at FROM auctions WHERE id = ?")
        .param(id)
        .query(rows.camel())
        .optional()
        .orElseThrow(() -> ApiException.notFound("Дуудлага худалдаа олдсонгүй"));
  }

  // ---------- Lifecycle (scheduler) ----------

  /** scheduled -> live болох хугацаа нь болсон auction-уудыг эхлүүлнэ. */
  public void startDue() {
    List<String> started =
        db.sql(
                "UPDATE auctions SET status = 'live', updated_at = now()"
                    + " WHERE status = 'scheduled' AND starts_at <= now() RETURNING id")
            .query(String.class)
            .list();
    for (String id : started) {
      realtime.emitToAuction(id, "auction_started", Map.of("auctionId", id));
      log.info("Auction {} started", id);
    }
  }

  /** Хугацаа нь дууссан live auction-уудын id. */
  public List<String> dueForFinalize(int limit) {
    return db.sql("SELECT id FROM auctions WHERE status = 'live' AND ends_at <= now() ORDER BY ends_at LIMIT ?")
        .param(limit)
        .query(String.class)
        .list();
  }

  /**
   * Auction-ыг хааж ялагчийг тодруулна (NestJS handleFinalize). SKIP LOCKED тул
   * consumer тухайн мөрийг түгжиж байвал энэ удаад алгасаад дараагийн tick-д оролдоно.
   */
  public void finalizeAuction(String auctionId) {
    Map<String, Object> outcome =
        tx.execute(
            s -> {
              Map<String, Object> row =
                  db.sql(
                          "SELECT id, status, ends_at, current_price, last_bidder_id FROM auctions"
                              + " WHERE id = ? FOR UPDATE SKIP LOCKED")
                      .param(auctionId)
                      .query(rows.camel())
                      .optional()
                      .orElse(null);
              if (row == null || !"live".equals(row.get("status"))) return null;
              // Soft close-оор сунгагдсан бол дараагийн tick хүртэл хүлээнэ
              if (((Instant) row.get("endsAt")).isAfter(Instant.now())) return null;

              db.sql("UPDATE auctions SET status = 'ended', updated_at = now() WHERE id = ?").param(auctionId).update();
              Map<String, Object> out = new LinkedHashMap<>();
              String winner = (String) row.get("lastBidderId");
              out.put("winner", winner);
              out.put("finalPrice", winner == null ? null : row.get("currentPrice"));
              if (winner != null) {
                String orderId = Ids.uuid();
                Instant deadline = Instant.now().plusSeconds(payDeadlineHours * 3600L);
                db.sql(
                        "INSERT INTO orders (id, auction_id, winner_id, final_price, pay_deadline, status, updated_at)"
                            + " VALUES (?, ?, ?, ?, ?, 'pending', now())")
                    .params(orderId, auctionId, winner, row.get("currentPrice"), Rows.ts(deadline))
                    .update();
                out.put("orderId", orderId);
                out.put("payDeadline", deadline.toString());
              }
              // Хожигдсон оролцогчдод кредит — ижил транзакцид, нэг л удаа (status guard + unique индекс)
              List<CreditService.Earned> earned = credit.awardForAuction(auctionId, winner);
              out.put("credits", earned);
              // Барааны эзэнд олгох дүнгийн тооцоо (seller_id-тэй дуудлагад) — ижил транзакцид, idempotent
              long creditSum = earned.stream().mapToLong(CreditService.Earned::amountMnt).sum();
              settlements.createOnFinalize(auctionId, winner != null, creditSum);
              return out;
            });
    if (outcome == null) return;

    Map<String, Object> ended = new LinkedHashMap<>();
    ended.put("auctionId", auctionId);
    ended.put("winnerId", outcome.get("winner"));
    ended.put("finalPrice", outcome.get("finalPrice"));
    realtime.emitToAuction(auctionId, "auction_ended", ended);
    if (outcome.get("winner") != null) {
      Map<String, Object> won = new LinkedHashMap<>();
      won.put("auctionId", auctionId);
      won.put("orderId", outcome.get("orderId"));
      won.put("finalPrice", outcome.get("finalPrice"));
      won.put("payDeadline", outcome.get("payDeadline"));
      realtime.emitToUser((String) outcome.get("winner"), "auction_won", won);
    }
    @SuppressWarnings("unchecked")
    List<CreditService.Earned> credits = (List<CreditService.Earned>) outcome.get("credits");
    if (credits != null) {
      for (CreditService.Earned e : credits) {
        Map<String, Object> payload = credit.walletPayload(e.userId());
        payload.put("auctionId", auctionId);
        payload.put("creditEarnedMnt", e.amountMnt());
        realtime.emitToUser(e.userId(), "wallet_updated", payload);
      }
    }
    log.info("Auction {} ended, winner={}", auctionId, outcome.get("winner") == null ? "байхгүй" : outcome.get("winner"));
  }

  /**
   * Төлбөрийн хугацаа хэтэрсэн захиалгуудыг expired болгоно. Захиалгад нөөцөлсөн кредитийг
   * ижил транзакцид wallet-д буцаана (idempotent: pending -> expired нэг удаа + released unique).
   */
  public void expireOrders() {
    List<SettlementService.Notice> notices = new java.util.ArrayList<>();
    List<BuyNowService.Reopened> reopened = new java.util.ArrayList<>();
    List<Map<String, Object>> expired =
        tx.execute(
            s -> {
              notices.clear(); // tx дахин оролдвол давхардахгүй
              reopened.clear();
              List<Map<String, Object>> list =
                  db.sql(
                          "UPDATE orders SET status = 'expired', updated_at = now()"
                              + " WHERE status = 'pending' AND pay_deadline <= now()"
                              + " RETURNING id, auction_id, winner_id, credit_applied, prize_place, buy_now, points_used")
                      .query(rows.camel())
                      .list();
              List<Map<String, Object>> released = new java.util.ArrayList<>();
              for (Map<String, Object> o : list) {
                if (Boolean.TRUE.equals(o.get("buyNow"))) {
                  // Шууд авалт: оноо буцна, дуудлага scheduled/cancelled болно, эзний тооцоо устна (кредит ашиглагдаагүй)
                  reopened.add(
                      buyNow.restoreOnExpiry(
                          (String) o.get("id"),
                          (String) o.get("auctionId"),
                          (String) o.get("winnerId"),
                          ((Number) o.get("pointsUsed")).intValue()));
                  continue;
                }
                int applied = ((Number) o.get("creditApplied")).intValue();
                if (credit.release((String) o.get("id"), (String) o.get("winnerId"), applied) > 0) released.add(o);
                // Ялагч төлөөгүй: барааны эзний олгох дүн (F = 0) эцэслэгдэнэ
                if (o.get("prizePlace") == null) {
                  SettlementService.Notice n = settlements.onOrderExpired((String) o.get("auctionId"));
                  if (n != null) notices.add(n);
                }
              }
              for (Map<String, Object> o : list) log.info("Order {} expired (төлбөр хийгдээгүй)", o.get("id"));
              return released;
            });
    for (SettlementService.Notice n : notices) settlements.notifySeller(n);
    for (BuyNowService.Reopened r : reopened) buyNow.notifyReopened(r);
    if (expired == null) return;
    for (Map<String, Object> o : expired) {
      String userId = (String) o.get("winnerId");
      realtime.emitToUser(userId, "wallet_updated", credit.walletPayload(userId));
    }
  }
}

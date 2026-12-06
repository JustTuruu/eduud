package mn.eduud.requests;

import java.time.Instant;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import mn.eduud.common.ApiException;
import mn.eduud.common.Rows;
import mn.eduud.config.AppProperties;
import mn.eduud.realtime.RealtimeGateway;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * SD-08 «Хүсэлт илгээгчийн зөвшөөрөл»: админ нөхцөл илгээнэ (approved -> awaiting_confirmation),
 * барааны эзэн зөвшөөрнө (confirmed) / татгалзана (declined) / засвар хүснэ (approved), хугацаа
 * дуусвал автоматаар declined болно.
 *
 * <p>Түгжээний дараалал бүх газар ижил: ХҮСЭЛТ -> дуудлага (deadlock-гүй). Бүх шилжилт
 * {@code UPDATE ... WHERE status = '...'} guard-тай тул давхар дуудахад нэг л удаа амжина.
 */
@Service
public class RequestTermsService {
  private static final Logger log = LoggerFactory.getLogger(RequestTermsService.class);

  /** Хугацаа дууссан хүсэлтэд бичигдэх тэмдэглэл. */
  public static final String TIMEOUT_NOTE = "Хариу өгөх хугацаа дууссан";

  /** Ангиллын дундаж N-ийг таамаглалд ашиглахад шаардлагатай хамгийн цөөн өмнөх тооцооны тоо. */
  static final int MIN_CATEGORY_SAMPLES = 3;

  /** Барааны эзэнд харуулах таамаглалын тогтмол саналын тоонууд. */
  static final long[] ESTIMATE_BIDS = {500, 1500, 3000};

  private final JdbcClient db;
  private final Rows rows;
  private final TransactionTemplate tx;
  private final RealtimeGateway realtime;
  private final AppProperties props;

  public RequestTermsService(
      JdbcClient db, Rows rows, TransactionTemplate tx, RealtimeGateway realtime, AppProperties props) {
    this.db = db;
    this.rows = rows;
    this.tx = tx;
    this.realtime = realtime;
    this.props = props;
  }

  // ---------- Админ: нөхцөл илгээх ----------

  /** Draft дуудлагын нөхцөлийг барааны эзэнд илгээнэ. Хүсэлт approved байх ёстой. */
  public Map<String, Object> sendTerms(String auctionId) {
    Map<String, Object> req =
        tx.execute(
            s -> {
              Map<String, Object> found =
                  db.sql("SELECT request_id FROM auctions WHERE id = ?")
                      .param(auctionId)
                      .query(rows.camel())
                      .optional()
                      .orElseThrow(() -> ApiException.notFound("Дуудлага худалдаа олдсонгүй"));
              String requestId = (String) found.get("requestId");
              if (requestId == null) {
                throw ApiException.badRequest("Хүсэлтгүй дуудлагад нөхцөл илгээх шаардлагагүй.");
              }
              String reqStatus =
                  db.sql("SELECT status::text FROM auction_requests WHERE id = ? FOR UPDATE")
                      .param(requestId)
                      .query(String.class)
                      .single();
              String aStatus =
                  db.sql("SELECT status::text FROM auctions WHERE id = ? FOR UPDATE")
                      .param(auctionId)
                      .query(String.class)
                      .single();
              if (!"draft".equals(aStatus)) {
                throw ApiException.conflict("Зөвхөн draft дуудлагын нөхцөлийг илгээнэ.");
              }
              if (!AuctionRequestRules.canSendTerms(reqStatus)) {
                throw ApiException.conflict(
                    "awaiting_confirmation".equals(reqStatus)
                        ? "Нөхцөл аль хэдийн илгээгдсэн, эзний хариуг хүлээж байна."
                        : "confirmed".equals(reqStatus)
                            ? "Барааны эзэн нөхцөлийг аль хэдийн зөвшөөрсөн байна."
                            : "Энэ төлөвт нөхцөл илгээх боломжгүй.");
              }
              Instant deadline = Instant.now().plusSeconds(props.terms().confirmHours() * 3600L);
              return db.sql(
                      "UPDATE auction_requests SET status = 'awaiting_confirmation', confirm_deadline = ?,"
                          + " owner_note = NULL, updated_at = now()"
                          + " WHERE id = ? AND status = 'approved' RETURNING "
                          + AuctionRequestsController.COLUMNS
                          + ", user_id")
                  .params(Rows.ts(deadline), requestId)
                  .query(rows.camel())
                  .optional()
                  .orElseThrow(() -> ApiException.conflict("Энэ төлөвт нөхцөл илгээх боломжгүй."));
            });
    emit(req);
    req.remove("userId");
    return req;
  }

  // ---------- Барааны эзэн ----------

  public Map<String, Object> accept(String userId, String requestId) {
    Map<String, Object> out =
        tx.execute(
            s -> {
              Map<String, Object> cur = lockOwned(userId, requestId);
              String status = (String) cur.get("status");
              Instant deadline = (Instant) cur.get("confirmDeadline");
              if (!AuctionRequestRules.canAcceptTerms(status, deadline, Instant.now())) {
                throw ApiException.conflict(
                    AuctionRequestRules.canDeclineTerms(status)
                        ? "Хариу өгөх хугацаа дууссан байна."
                        : "Энэ төлөвт нөхцөлийг зөвшөөрөх боломжгүй.");
              }
              return transition(requestId, userId, "confirmed", null, false);
            });
    emit(out);
    return strip(out);
  }

  /** Татгалзаж, холбогдох draft дуудлагыг цуцална. */
  public Map<String, Object> decline(String userId, String requestId, String reason) {
    String note = AuctionRequestRules.validateOwnerNote(reason, false);
    Map<String, Object> out =
        tx.execute(
            s -> {
              Map<String, Object> cur = lockOwned(userId, requestId);
              if (!AuctionRequestRules.canDeclineTerms((String) cur.get("status"))) {
                throw ApiException.conflict("Энэ төлөвт нөхцөлөөс татгалзах боломжгүй.");
              }
              Map<String, Object> row = transition(requestId, userId, "declined", note, true);
              db.sql("UPDATE auctions SET status = 'cancelled', updated_at = now() WHERE request_id = ? AND status = 'draft'")
                  .param(requestId)
                  .update();
              return row;
            });
    emit(out);
    return strip(out);
  }

  /** Засвар хүсэх: хүсэлт approved-д буцаж, админ нөхцөлөө засаад дахин илгээнэ. */
  public Map<String, Object> revise(String userId, String requestId, String note) {
    String n = AuctionRequestRules.validateOwnerNote(note, true);
    Map<String, Object> out =
        tx.execute(
            s -> {
              Map<String, Object> cur = lockOwned(userId, requestId);
              if (!AuctionRequestRules.canReviseTerms((String) cur.get("status"))) {
                throw ApiException.conflict("Энэ төлөвт засвар хүсэх боломжгүй.");
              }
              return transition(requestId, userId, "approved", n, true);
            });
    emit(out);
    return strip(out);
  }

  private Map<String, Object> lockOwned(String userId, String requestId) {
    Map<String, Object> row =
        db.sql("SELECT user_id, status::text AS status, confirm_deadline FROM auction_requests WHERE id = ? FOR UPDATE")
            .param(requestId)
            .query(rows.camel())
            .optional()
            .orElseThrow(() -> ApiException.notFound("Хүсэлт олдсонгүй"));
    if (!userId.equals(row.get("userId"))) throw ApiException.forbidden("Энэ хүсэлт таных биш байна.");
    return row;
  }

  /** awaiting_confirmation -> target (guarded). setNote бол owner_note-ийг солино. */
  private Map<String, Object> transition(String requestId, String userId, String target, String note, boolean setNote) {
    return db.sql(
            "UPDATE auction_requests SET status = CAST(? AS \"AuctionRequestStatus\"),"
                + (setNote ? " owner_note = ?," : "")
                + " updated_at = now() WHERE id = ? AND user_id = ? AND status = 'awaiting_confirmation'"
                + " RETURNING "
                + AuctionRequestsController.COLUMNS
                + ", user_id")
        .params(setNote ? new Object[] {target, note, requestId, userId} : new Object[] {target, requestId, userId})
        .query(rows.camel())
        .optional()
        .orElseThrow(() -> ApiException.conflict("Хүсэлтийн төлөв өөрчлөгдсөн байна. Дахин оролдоно уу."));
  }

  private static Map<String, Object> strip(Map<String, Object> row) {
    Map<String, Object> m = new LinkedHashMap<>(row);
    m.remove("userId");
    return m;
  }

  /** Хүсэлтийн эзэнд `request_updated` socket event (commit-ын дараа). */
  private void emit(Map<String, Object> row) {
    Map<String, Object> p = new LinkedHashMap<>();
    p.put("requestId", row.get("id"));
    p.put("status", row.get("status"));
    realtime.emitToUser((String) row.get("userId"), "request_updated", p);
  }

  // ---------- Хугацаа дуусалт (scheduler) ----------

  /**
   * Хариу өгөх хугацаа дууссан хүсэлтүүдийг declined болгож, draft дуудлагыг цуцална.
   * Idempotent: {@code WHERE status = 'awaiting_confirmation'} guard.
   */
  public int expireOverdue() {
    List<Map<String, Object>> expired =
        tx.execute(
            s -> {
              List<Map<String, Object>> list =
                  db.sql(
                          "UPDATE auction_requests SET status = 'declined', owner_note = ?, updated_at = now()"
                              + " WHERE status = 'awaiting_confirmation' AND confirm_deadline <= now()"
                              + " RETURNING id, user_id, status::text AS status")
                      .param(TIMEOUT_NOTE)
                      .query(rows.camel())
                      .list();
              if (!list.isEmpty()) {
                String[] ids = list.stream().map(m -> (String) m.get("id")).toArray(String[]::new);
                db.sql("UPDATE auctions SET status = 'cancelled', updated_at = now() WHERE request_id = ANY(?) AND status = 'draft'")
                    .param(ids)
                    .update();
              }
              return list;
            });
    if (expired == null) return 0;
    for (Map<String, Object> r : expired) {
      Map<String, Object> p = new LinkedHashMap<>();
      p.put("requestId", r.get("id"));
      p.put("status", r.get("status"));
      realtime.emitToUser((String) r.get("userId"), "request_updated", p);
      log.info("Хүсэлт {}: нөхцөлд хариу өгөх хугацаа дууссан, declined", r.get("id"));
    }
    return expired.size();
  }

  // ---------- Барааны эзний жагсаалт (дуудлага, таамаглал, тооцоотой) ----------

  /** GET /auction-requests/mine: хүсэлт бүр + `auction` (байхгүй бол null). */
  public List<Map<String, Object>> mine(String userId) {
    List<Map<String, Object>> reqs =
        db.sql(
                "SELECT "
                    + AuctionRequestsController.COLUMNS
                    + " FROM auction_requests WHERE user_id = ? ORDER BY created_at DESC LIMIT 100")
            .param(userId)
            .query(rows.camel())
            .list();
    if (reqs.isEmpty()) return reqs;
    String[] ids = reqs.stream().map(r -> (String) r.get("id")).toArray(String[]::new);
    Map<String, Map<String, Object>> byRequest = new HashMap<>();
    db.sql(
            "SELECT a.request_id, a.id, a.status::text AS status, a.title, a.starts_at, a.ends_at, a.hard_close_at,"
                + " a.start_price, a.increment, a.seller_share_pct, a.guarantee_mnt, a.bid_value_mnt, a.buy_now_price, a.bid_token_cost, a.bid_count,"
                + " a.current_price, a.category_id, s.auction_id AS settlement_auction_id, s.seller_payout_mnt,"
                + " s.payout_status, s.paid_at, s.payout_note, s.seller_bid_share_mnt, s.guarantee_topup_mnt,"
                + " s.final_price_collected, s.total_bids"
                + " FROM auctions a LEFT JOIN auction_settlements s ON s.auction_id = a.id WHERE a.request_id = ANY(?)")
        .param(ids)
        .query(rows.camel())
        .list()
        .forEach(a -> byRequest.put((String) a.get("requestId"), a));

    Map<String, Long> categoryAvg = new HashMap<>();
    List<Map<String, Object>> out = new ArrayList<>(reqs.size());
    for (Map<String, Object> r : reqs) {
      Map<String, Object> m = new LinkedHashMap<>(r);
      Map<String, Object> a = byRequest.get((String) r.get("id"));
      m.put("auction", a == null ? null : ownerAuction(a, categoryAvg));
      out.add(m);
    }
    return out;
  }

  private Map<String, Object> ownerAuction(Map<String, Object> a, Map<String, Long> categoryAvg) {
    AppProperties.Revenue cfg = props.revenue();
    int share = a.get("sellerSharePct") == null ? cfg.defaultSellerSharePct() : num(a.get("sellerSharePct")).intValue();
    int v = a.get("bidValueMnt") == null ? cfg.bidValueMnt() : num(a.get("bidValueMnt")).intValue();
    long g = num(a.get("guaranteeMnt")).longValue();
    long startPrice = num(a.get("startPrice")).longValue();
    int increment = num(a.get("increment")).intValue();
    int tokensPerBid = Math.max(1, num(a.get("bidTokenCost")).intValue());
    // Саналын үнэ зөвхөн draft үед өөрчлөгдөх тул bid_count × үнэ = зарцуулсан эрх
    long bidCount = num(a.get("bidCount")).longValue() * tokensPerBid;

    List<Map<String, Object>> estimates = new ArrayList<>();
    for (long n : ESTIMATE_BIDS) estimates.add(estimateRow("fixed", n, share, v, g, startPrice, increment, tokensPerBid));
    String categoryId = (String) a.get("categoryId");
    if (categoryId != null) {
      Long avg = categoryAvg.computeIfAbsent(categoryId, this::categoryAverageBids);
      if (avg != null && avg > 0) {
        estimates.add(estimateRow("categoryAverage", avg, share, v, g, startPrice, increment, tokensPerBid));
      }
    }

    Map<String, Object> settlement = null;
    long current;
    if (a.get("settlementAuctionId") != null) {
      settlement = new LinkedHashMap<>();
      current = num(a.get("sellerPayoutMnt")).longValue();
      settlement.put("payoutMnt", current);
      settlement.put("status", a.get("payoutStatus"));
      settlement.put("paidAt", a.get("paidAt"));
      settlement.put("payoutNote", a.get("payoutNote"));
      settlement.put("bidShareMnt", a.get("sellerBidShareMnt"));
      settlement.put("guaranteeTopupMnt", a.get("guaranteeTopupMnt"));
      settlement.put("finalPriceCollectedMnt", a.get("finalPriceCollected"));
      settlement.put("totalBids", a.get("totalBids"));
    } else {
      // Live таамаг: s·v·саналын_тоо (F хараахан цуглаагүй = 0), доод тал нь G
      current = RevenueRules.sellerPayout(bidCount, share, v, 0, g);
    }

    Map<String, Object> o = new LinkedHashMap<>();
    o.put("id", a.get("id"));
    o.put("status", a.get("status"));
    o.put("title", a.get("title"));
    o.put("startsAt", a.get("startsAt"));
    o.put("endsAt", a.get("endsAt"));
    o.put("hardCloseAt", a.get("hardCloseAt"));
    o.put("startPrice", a.get("startPrice"));
    o.put("increment", a.get("increment"));
    o.put("sellerSharePct", share);
    o.put("guaranteeMnt", g);
    o.put("buyNowPrice", a.get("buyNowPrice"));
    o.put("bidTokenCost", tokensPerBid);
    o.put("bidValueMnt", v);
    o.put("bidCount", a.get("bidCount"));
    o.put("currentPrice", a.get("currentPrice"));
    o.put("estimates", estimates);
    o.put("currentPayoutMnt", current);
    o.put("settlement", settlement);
    return o;
  }

  private Map<String, Object> estimateRow(
      String kind, long bids, int share, int v, long g, long startPrice, int increment, int tokensPerBid) {
    RevenueRules.Estimate e =
        RevenueRules.estimate(
            bids, share, v, g, startPrice, increment, tokensPerBid, props.revenue().paymentFeePct(), props.revenue().vatPct());
    Map<String, Object> m = new LinkedHashMap<>();
    m.put("kind", kind);
    m.put("bids", e.bids());
    m.put("finalPriceMnt", e.finalPriceMnt());
    m.put("payoutMnt", e.sellerPayoutMnt());
    return m;
  }

  /** Ангиллын өмнөх тооцоонуудын дундаж саналын тоо (дор хаяж MIN_CATEGORY_SAMPLES тооцоотой бол). */
  private Long categoryAverageBids(String categoryId) {
    Map<String, Object> r =
        db.sql(
                "SELECT count(*) AS n, avg(s.total_bids::numeric / a.bid_token_cost) AS avg_bids FROM auction_settlements s"
                    + " JOIN auctions a ON a.id = s.auction_id WHERE a.category_id = ?")
            .param(categoryId)
            .query(rows.camel())
            .single();
    if (num(r.get("n")).longValue() < MIN_CATEGORY_SAMPLES || r.get("avgBids") == null) return null;
    return Math.round(num(r.get("avgBids")).doubleValue());
  }

  private static Number num(Object o) {
    return o == null ? 0 : (Number) o;
  }
}

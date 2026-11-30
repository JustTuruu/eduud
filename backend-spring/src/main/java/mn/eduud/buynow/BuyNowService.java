package mn.eduud.buynow;

import java.time.Instant;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import mn.eduud.buynow.BuyNowRules.Tier;
import mn.eduud.common.ApiException;
import mn.eduud.common.Ids;
import mn.eduud.common.Rows;
import mn.eduud.config.AppProperties;
import mn.eduud.realtime.RealtimeGateway;
import mn.eduud.requests.RevenueRules;
import mn.eduud.wallet.CreditService;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * «Шууд авах» DB үйлдлүүд. Түгжээний дараалал бүх газар ижил: auction -> wallet (BidProcessor-той адил),
 * тиймээс deadlock-гүй. {@link #purchase} өөрийн транзакцтай; {@link #restoreOnExpiry} нь
 * {@code AuctionsService.expireOrders}-ийн транзакц ДОТОР ажиллана.
 *
 * <p>Давхар худалдан авалт: auction мөрийг FOR UPDATE түгжиж, {@code status = 'scheduled'} guard-тай UPDATE
 * хийх тул хоёр хүн зэрэг дарахад зөвхөн нэг нь амжина (нөгөө нь 409).
 */
@Service
public class BuyNowService {
  private static final Logger log = LoggerFactory.getLogger(BuyNowService.class);

  private final JdbcClient db;
  private final Rows rows;
  private final TransactionTemplate tx;
  private final RealtimeGateway realtime;
  private final CreditService credit;
  private final AppProperties props;

  public BuyNowService(
      JdbcClient db,
      Rows rows,
      TransactionTemplate tx,
      RealtimeGateway realtime,
      CreditService credit,
      AppProperties props) {
    this.db = db;
    this.rows = rows;
    this.tx = tx;
    this.realtime = realtime;
    this.credit = credit;
    this.props = props;
  }

  private int bidValue(Map<String, Object> a) {
    return a.get("bidValueMnt") == null ? props.revenue().bidValueMnt() : ((Number) a.get("bidValueMnt")).intValue();
  }

  private int points(String userId) {
    return db.sql("SELECT spent_points FROM wallets WHERE user_id = ?")
        .param(userId)
        .query(Integer.class)
        .optional()
        .orElse(0);
  }

  // ---------- Харах ----------

  /** GET /auctions/{id}/buy-now: хэрэглэгчид зориулсан шат бүрийн тооцоо. */
  public Map<String, Object> quote(String auctionId, String userId) {
    Map<String, Object> a =
        db.sql(
                "SELECT status::text AS status, starts_at, buy_now_price, seller_id, bid_value_mnt"
                    + " FROM auctions WHERE id = ? AND status <> 'draft'")
            .param(auctionId)
            .query(rows.camel())
            .optional()
            .orElseThrow(() -> ApiException.notFound("Дуудлага худалдаа олдсонгүй"));
    Integer price = a.get("buyNowPrice") == null ? null : ((Number) a.get("buyNowPrice")).intValue();
    int pts = points(userId);
    BuyNowRules.Unavailable un =
        BuyNowRules.unavailable((String) a.get("status"), price, (String) a.get("sellerId"), userId, (Instant) a.get("startsAt"), Instant.now());

    Map<String, Object> out = new LinkedHashMap<>();
    out.put("available", un == null);
    out.put("reason", un == null ? null : un.name());
    out.put("price", price);
    out.put("spentPoints", pts);
    Tier best = BuyNowRules.tierFor(pts);
    out.put("bestTier", best == null ? null : best.pct());
    out.put("nextTier", BuyNowRules.pointsInfo(pts).get("nextTier"));
    List<Map<String, Object>> tiers = new ArrayList<>();
    if (price != null) {
      for (BuyNowRules.TierQuote q : BuyNowRules.quotes(price, pts, bidValue(a))) {
        Map<String, Object> t = new LinkedHashMap<>();
        t.put("pct", q.pct());
        t.put("threshold", q.threshold());
        t.put("discountMnt", q.discountMnt());
        t.put("payMnt", q.payMnt());
        t.put("eligible", q.eligible());
        tiers.add(t);
      }
    }
    out.put("tiers", tiers);
    return out;
  }

  // ---------- Худалдан авах ----------

  private record Purchased(Map<String, Object> order, String userId, boolean hadPoints) {}

  /** POST /auctions/{id}/buy-now: захиалга үүсгэнэ. tierPct: null = хамгийн сайн шат, 0 = хөнгөлөлтгүй. */
  public Map<String, Object> purchase(String auctionId, String userId, Integer tierPct) {
    Purchased p =
        tx.execute(
            s -> {
              // 1. Auction мөрийг түгжинэ — зэрэг дарсан нөгөө хүн энд хүлээнэ
              Map<String, Object> a =
                  db.sql(
                          "SELECT id, title, status::text AS status, starts_at, buy_now_price, seller_id, bid_value_mnt"
                              + " FROM auctions WHERE id = ? FOR UPDATE")
                      .param(auctionId)
                      .query(rows.camel())
                      .optional()
                      .orElseThrow(() -> ApiException.notFound("Дуудлага худалдаа олдсонгүй"));
              Integer price = a.get("buyNowPrice") == null ? null : ((Number) a.get("buyNowPrice")).intValue();
              BuyNowRules.requireAvailable(
                  (String) a.get("status"), price, (String) a.get("sellerId"), userId, (Instant) a.get("startsAt"), Instant.now());

              // 2. Wallet-ийн оноог түгжинэ (auction -> wallet дараалал)
              int pts =
                  db.sql("SELECT spent_points FROM wallets WHERE user_id = ? FOR UPDATE")
                      .param(userId)
                      .query(Integer.class)
                      .optional()
                      .orElse(0);
              Tier tier = BuyNowRules.chooseTier(pts, tierPct);
              int discount = (int) BuyNowRules.discount(price, tier, bidValue(a));
              int amount = price - discount;
              int used = tier == null ? 0 : tier.threshold();

              // 3. Дуудлага -> sold (status guard)
              int sold =
                  db.sql("UPDATE auctions SET status = 'sold', updated_at = now() WHERE id = ? AND status = 'scheduled'")
                      .param(auctionId)
                      .update();
              if (sold == 0) throw ApiException.conflict("Дуудлага худалдаа аль хэдийн зарагдсан байна.");

              // 4. Оноо хасна (CHECK >= 0 + guard)
              String orderId = Ids.uuid();
              if (used > 0) {
                int ok =
                    db.sql("UPDATE wallets SET spent_points = spent_points - ?, updated_at = now() WHERE user_id = ? AND spent_points >= ?")
                        .params(used, userId, used)
                        .update();
                if (ok == 0) throw ApiException.conflict("Оноо хүрэлцэхгүй байна.");
              }

              // 5. Захиалга (амьд pay_deadline) + оноо ledger
              Instant deadline = Instant.now().plusSeconds(props.orders().payDeadlineHours() * 3600L);
              db.sql(
                      "INSERT INTO orders (id, auction_id, winner_id, final_price, pay_deadline, status, buy_now,"
                          + " discount_mnt, points_used, updated_at) VALUES (?, ?, ?, ?, ?, 'pending', true, ?, ?, now())")
                  .params(orderId, auctionId, userId, amount, Rows.ts(deadline), discount, used)
                  .update();
              if (used > 0) {
                db.sql(
                        "INSERT INTO points_transactions (id, user_id, amount, kind, auction_id, order_id, note)"
                            + " VALUES (?, ?, ?, 'used', ?, ?, ?)")
                    .params(Ids.uuid(), userId, -used, auctionId, orderId, "Шууд авах " + tier.pct() + "%")
                    .update();
              }

              // 6. Барааны эзний тооцоо (seller_id-тэй дуудлагад): олгох дүн = үнэ × 80%, төлбөр төлөгдөхөд 'ready'
              if (a.get("sellerId") != null) {
                long payout = BuyNowRules.sellerPayout(price);
                db.sql(
                        "INSERT INTO auction_settlements (auction_id, seller_id, kind, total_bids, paid_bids, bonus_bids,"
                            + " final_price, final_price_collected, bid_value_mnt, seller_share_pct, guarantee_mnt,"
                            + " seller_bid_share_mnt, guarantee_topup_mnt, seller_payout_mnt, platform_net_mnt,"
                            + " credit_issued_mnt, payout_status)"
                            + " VALUES (?, ?, 'buy_now', 0, 0, 0, ?, 0, ?, 0, 0, 0, 0, ?, ?, 0, 'awaiting_buyer')"
                            + " ON CONFLICT (auction_id) DO NOTHING")
                    .params(auctionId, a.get("sellerId"), amount, bidValue(a), payout, -payout)
                    .update();
              }

              Map<String, Object> order = new LinkedHashMap<>();
              order.put("id", orderId);
              order.put("auctionId", auctionId);
              order.put("winnerId", userId);
              order.put("status", "pending");
              order.put("buyNow", true);
              order.put("price", price);
              order.put("discountMnt", discount);
              order.put("pointsUsed", used);
              order.put("finalPrice", amount);
              order.put("amountDue", amount);
              order.put("payDeadline", deadline.toString());
              return new Purchased(order, userId, used > 0);
            });

    realtime.emitToAuction(auctionId, "auction_sold", Map.of("auctionId", auctionId, "status", "sold"));
    realtime.emitToUser(userId, "wallet_updated", credit.walletPayload(userId));
    log.info("Auction {} шууд авагдлаа (захиалга {})", auctionId, p.order().get("id"));
    return p.order();
  }

  // ---------- Төлбөр дууссан (expire) ----------

  /** expireOrders-ийн дараа socket-ээр мэдэгдэх мэдээлэл. */
  public record Reopened(String userId, String auctionId, String newStatus) {}

  /**
   * Төлөгдөөгүй шууд авалтын захиалга дуусахад (дуудагчийн транзакц дотор): оноог буцаана, дуудлагыг
   * эхлэх цаг болоогүй бол scheduled, үгүй бол cancelled болгоно, барааны эзний тооцооны мөрийг устгана.
   * Idempotent: оноо — 'restored' unique индекс, дуудлага — status='sold' guard.
   */
  public Reopened restoreOnExpiry(String orderId, String auctionId, String userId, int pointsUsed) {
    if (pointsUsed > 0) {
      int inserted =
          db.sql(
                  "INSERT INTO points_transactions (id, user_id, amount, kind, auction_id, order_id, note)"
                      + " VALUES (?, ?, ?, 'restored', ?, ?, 'Төлбөр хийгдээгүй')"
                      + " ON CONFLICT (order_id) WHERE kind = 'restored' DO NOTHING")
              .params(Ids.uuid(), userId, pointsUsed, auctionId, orderId)
              .update();
      if (inserted > 0) {
        db.sql("UPDATE wallets SET spent_points = spent_points + ?, updated_at = now() WHERE user_id = ?")
            .params(pointsUsed, userId)
            .update();
      }
    }
    Map<String, Object> a =
        db.sql("SELECT status::text AS status, starts_at FROM auctions WHERE id = ? FOR UPDATE")
            .param(auctionId)
            .query(rows.camel())
            .optional()
            .orElse(null);
    String newStatus = null;
    if (a != null && "sold".equals(a.get("status"))) {
      newStatus = BuyNowRules.statusAfterExpiry((Instant) a.get("startsAt"), Instant.now());
      db.sql("UPDATE auctions SET status = CAST(? AS \"AuctionStatus\"), updated_at = now() WHERE id = ? AND status = 'sold'")
          .params(newStatus, auctionId)
          .update();
    }
    db.sql("DELETE FROM auction_settlements WHERE auction_id = ? AND kind = 'buy_now' AND payout_status = 'awaiting_buyer'")
        .param(auctionId)
        .update();
    // Нээлттэй нэхэмжлэх хожим төлөгдөхөөс сэргийлнэ
    db.sql("UPDATE payments SET status = 'failed' WHERE order_id = ? AND status = 'pending'").param(orderId).update();
    return new Reopened(userId, auctionId, newStatus);
  }

  /** Commit болсны дараах socket мэдэгдэл. */
  public void notifyReopened(Reopened r) {
    if (r == null) return;
    if (r.newStatus() != null) {
      Map<String, Object> p = new LinkedHashMap<>();
      p.put("auctionId", r.auctionId());
      p.put("status", r.newStatus());
      realtime.emitToAuction(r.auctionId(), "auction_reopened", p);
    }
    realtime.emitToUser(r.userId(), "wallet_updated", credit.walletPayload(r.userId()));
  }

  // ---------- Төлбөр төлөгдсөн ----------

  /** Шууд авалтын тооцоо: ялагч биш худалдан авагч төлсөн үед F_цуглуулсан, платформын цэвэр орлогыг эцэслэнэ. */
  public static long platformNet(long paidMnt, long payoutMnt, double feePct, double vatPct) {
    return RevenueRules.platformNet(0, 0, paidMnt, payoutMnt, feePct, vatPct);
  }
}

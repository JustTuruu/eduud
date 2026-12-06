package mn.eduud.settlements;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import mn.eduud.common.ApiException;
import mn.eduud.common.Rows;
import mn.eduud.config.AppProperties;
import mn.eduud.realtime.RealtimeGateway;
import mn.eduud.requests.RevenueRules;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;

/**
 * Дуудлага бүрийн тооцоо (auction_settlements): барааны эзэнд олгох дүн, платформын цэвэр орлогын таамаг.
 * {@link #createOnFinalize}, {@link #onOrderPaid}, {@link #onOrderExpired} нь дуудагчийн транзакц ДОТОР
 * ажиллана (auction хаах, төлбөр settle, захиалга дуусгах) — commit болсны дараа {@link #notifySeller}-ийг
 * дуудна. Бүгд idempotent: давхар дуудахад мөр өөрчлөгдөхгүй.
 */
@Service
public class SettlementService {
  public static final List<String> STATUSES = List.of("awaiting_buyer", "ready", "paid");
  public static final int NOTE_MAX = 500;

  private final JdbcClient db;
  private final Rows rows;
  private final RealtimeGateway realtime;
  private final AppProperties.Revenue cfg;

  public SettlementService(JdbcClient db, Rows rows, RealtimeGateway realtime, AppProperties props) {
    this.db = db;
    this.rows = rows;
    this.realtime = realtime;
    this.cfg = props.revenue();
  }

  /** Барааны эзэнд явуулах мэдэгдэл (tx дууссаны дараа). */
  public record Notice(String sellerId, String auctionId, String status, long payoutMnt) {}

  /**
   * Дуудлага хаагдахад (finalize tx дотор) тооцооны мөр үүсгэнэ. seller_id-гүй (legacy) дуудлагад юу ч хийхгүй.
   * Ялагчгүй бол олгох дүн = max(G, 0), төлөв нь шууд 'ready'; ялагчтай бол F = 0, 'awaiting_buyer'.
   */
  public void createOnFinalize(String auctionId, boolean hasWinner, long creditIssuedMnt) {
    Map<String, Object> a =
        db.sql(
                "SELECT seller_id, seller_share_pct, guarantee_mnt, bid_value_mnt, current_price FROM auctions WHERE id = ?")
            .param(auctionId)
            .query(rows.camel())
            .optional()
            .orElse(null);
    if (a == null || a.get("sellerId") == null) return;
    Map<String, Object> c =
        db.sql(
                "SELECT coalesce(sum(tokens), 0) AS total, coalesce(sum(tokens - bonus_tokens), 0) AS paid,"
                    + " coalesce(sum(bonus_tokens), 0) AS bonus FROM bids WHERE auction_id = ?")
            .param(auctionId)
            .query(rows.camel())
            .single();
    // total_bids/paid_bids/bonus_bids баганууд одоо ЭРХИЙН нэгжээр (саналын тоо × саналын үнэ), v = нэг эрхийн үнэ
    long total = ((Number) c.get("total")).longValue();
    long paid = ((Number) c.get("paid")).longValue();
    long bonus = ((Number) c.get("bonus")).longValue();
    int share = a.get("sellerSharePct") == null ? cfg.defaultSellerSharePct() : ((Number) a.get("sellerSharePct")).intValue();
    int v = a.get("bidValueMnt") == null ? cfg.bidValueMnt() : ((Number) a.get("bidValueMnt")).intValue();
    long g = ((Number) a.get("guaranteeMnt")).longValue();
    Integer finalPrice = hasWinner ? ((Number) a.get("currentPrice")).intValue() : null;

    long bidShare = RevenueRules.sellerBidShare(total, share, v);
    long topup = RevenueRules.guaranteeTopup(total, share, v, 0, g);
    long payout = RevenueRules.sellerPayout(total, share, v, 0, g);
    long net = RevenueRules.platformNet(paid, v, 0, payout, cfg.paymentFeePct(), cfg.vatPct());

    db.sql(
            "INSERT INTO auction_settlements (auction_id, seller_id, total_bids, paid_bids, bonus_bids, final_price,"
                + " final_price_collected, bid_value_mnt, seller_share_pct, guarantee_mnt, seller_bid_share_mnt,"
                + " guarantee_topup_mnt, seller_payout_mnt, platform_net_mnt, credit_issued_mnt, payout_status)"
                + " VALUES (?, ?, ?, ?, ?, ?, 0, ?, ?, ?, ?, ?, ?, ?, ?, ?)"
                + " ON CONFLICT (auction_id) DO NOTHING")
        .params(
            auctionId,
            a.get("sellerId"),
            total,
            paid,
            bonus,
            finalPrice,
            v,
            share,
            g,
            bidShare,
            topup,
            payout,
            net,
            creditIssuedMnt,
            hasWinner ? "awaiting_buyer" : "ready")
        .update();
  }

  /**
   * Ялагч захиалгаа төлсөн (0₮ кредитээр бүрэн нөхсөн ч мөн) үед F_цуглуулсан = эцсийн үнээр дахин бодож
   * 'ready' болгоно. Зөвхөн 'awaiting_buyer'-ээс шилжинэ тул давхар дуудахад өөрчлөгдөхгүй (null буцаана).
   */
  public Notice onOrderPaid(String orderId) {
    Map<String, Object> o =
        db.sql("SELECT auction_id, final_price, prize_place FROM orders WHERE id = ?")
            .param(orderId)
            .query(rows.camel())
            .optional()
            .orElse(null);
    if (o == null || o.get("prizePlace") != null) return null;
    String auctionId = (String) o.get("auctionId");
    Map<String, Object> s =
        db.sql(
                "SELECT seller_id, kind, total_bids, paid_bids, bid_value_mnt, seller_share_pct, guarantee_mnt, seller_payout_mnt"
                    + " FROM auction_settlements WHERE auction_id = ? AND payout_status = 'awaiting_buyer' FOR UPDATE")
            .param(auctionId)
            .query(rows.camel())
            .optional()
            .orElse(null);
    if (s == null) return null;
    long finalPrice = ((Number) o.get("finalPrice")).longValue();
    if ("buy_now".equals(s.get("kind"))) {
      // Шууд авалт: олгох дүн тогтмол (үнэ × 80%), төлсөн дүн = үнэ - хөнгөлөлт
      long fixedPayout = ((Number) s.get("sellerPayoutMnt")).longValue();
      long buyNowNet = RevenueRules.platformNet(0, 0, finalPrice, fixedPayout, cfg.paymentFeePct(), cfg.vatPct());
      int m =
          db.sql(
                  "UPDATE auction_settlements SET final_price_collected = ?, platform_net_mnt = ?,"
                      + " payout_status = 'ready', updated_at = now()"
                      + " WHERE auction_id = ? AND payout_status = 'awaiting_buyer'")
              .params(finalPrice, buyNowNet, auctionId)
              .update();
      return m == 0 ? null : new Notice((String) s.get("sellerId"), auctionId, "ready", fixedPayout);
    }
    long total = ((Number) s.get("totalBids")).longValue();
    long paid = ((Number) s.get("paidBids")).longValue();
    int share = ((Number) s.get("sellerSharePct")).intValue();
    int v = ((Number) s.get("bidValueMnt")).intValue();
    long g = ((Number) s.get("guaranteeMnt")).longValue();
    long topup = RevenueRules.guaranteeTopup(total, share, v, finalPrice, g);
    long payout = RevenueRules.sellerPayout(total, share, v, finalPrice, g);
    long net = RevenueRules.platformNet(paid, v, finalPrice, payout, cfg.paymentFeePct(), cfg.vatPct());
    int n =
        db.sql(
                "UPDATE auction_settlements SET final_price_collected = ?, guarantee_topup_mnt = ?,"
                    + " seller_payout_mnt = ?, platform_net_mnt = ?, payout_status = 'ready', updated_at = now()"
                    + " WHERE auction_id = ? AND payout_status = 'awaiting_buyer'")
            .params(finalPrice, topup, payout, net, auctionId)
            .update();
    return n == 0 ? null : new Notice((String) s.get("sellerId"), auctionId, "ready", payout);
  }

  /** Төлбөрийн хугацаа дууссан захиалга: F = 0 хэвээр, олгох дүн эцэслэгдэж 'ready' болно. */
  public Notice onOrderExpired(String auctionId) {
    Map<String, Object> s =
        db.sql(
                "UPDATE auction_settlements SET payout_status = 'ready', updated_at = now()"
                    + " WHERE auction_id = ? AND payout_status = 'awaiting_buyer'"
                    + " RETURNING seller_id, seller_payout_mnt")
            .param(auctionId)
            .query(rows.camel())
            .optional()
            .orElse(null);
    if (s == null) return null;
    return new Notice((String) s.get("sellerId"), auctionId, "ready", ((Number) s.get("sellerPayoutMnt")).longValue());
  }

  /** Commit болсны дараа барааны эзэнд socket-ээр мэдэгдэнэ. */
  public void notifySeller(Notice n) {
    if (n == null) return;
    Map<String, Object> p = new LinkedHashMap<>();
    p.put("auctionId", n.auctionId());
    p.put("status", n.status());
    p.put("payoutMnt", n.payoutMnt());
    realtime.emitToUser(n.sellerId(), "payout_updated", p);
  }

  // ---------- Админ ----------

  /** Тооцооны жагсаалт (шинэ нь эхэндээ), дуудлагын нэр ба барааны эзний мэдээлэлтэй. */
  public List<Map<String, Object>> list(String status) {
    String sql =
        "SELECT s.auction_id, s.seller_id, s.total_bids, s.paid_bids, s.bonus_bids, s.final_price,"
            + " s.final_price_collected, s.bid_value_mnt, s.seller_share_pct, s.guarantee_mnt,"
            + " s.seller_bid_share_mnt, s.guarantee_topup_mnt, s.seller_payout_mnt, s.platform_net_mnt,"
            + " s.credit_issued_mnt, s.kind, s.payout_status, s.paid_at, s.payout_note, s.created_at, s.updated_at,"
            + " a.title AS auction_title,"
            + " json_build_object('id', u.id, 'name', u.name, 'phone', u.phone) AS seller"
            + " FROM auction_settlements s JOIN auctions a ON a.id = s.auction_id JOIN users u ON u.id = s.seller_id";
    if (status != null && STATUSES.contains(status)) {
      return db.sql(sql + " WHERE s.payout_status = ? ORDER BY s.created_at DESC LIMIT 200")
          .param(status)
          .query(rows.camel())
          .list();
    }
    return db.sql(sql + " ORDER BY s.created_at DESC LIMIT 200").query(rows.camel()).list();
  }

  /** 'ready' -> 'paid': админ системээс гадуур шилжүүлгийг хийсэн гэж баталгаажуулна (guarded UPDATE). */
  public Map<String, Object> markPaid(String auctionId, String note) {
    String n = note == null || note.isBlank() ? null : note.trim();
    if (n != null && n.length() > NOTE_MAX) {
      throw ApiException.badRequest("Тэмдэглэл " + NOTE_MAX + " тэмдэгтээс хэтэрч болохгүй.");
    }
    Map<String, Object> row =
        db.sql(
                "UPDATE auction_settlements SET payout_status = 'paid', paid_at = now(), payout_note = ?,"
                    + " updated_at = now() WHERE auction_id = ? AND payout_status = 'ready'"
                    + " RETURNING auction_id, seller_id, seller_payout_mnt, payout_status, paid_at, payout_note")
            .params(n, auctionId)
            .query(rows.camel())
            .optional()
            .orElse(null);
    if (row == null) {
      Integer exists =
          db.sql("SELECT count(*) FROM auction_settlements WHERE auction_id = ?")
              .param(auctionId)
              .query(Integer.class)
              .single();
      if (exists == 0) throw ApiException.notFound("Тооцоо олдсонгүй");
      throw ApiException.conflict("Олгох дүн эцэслэгдээгүй эсвэл аль хэдийн олгогдсон байна.");
    }
    notifySeller(
        new Notice(
            (String) row.get("sellerId"), auctionId, "paid", ((Number) row.get("sellerPayoutMnt")).longValue()));
    return row;
  }
}

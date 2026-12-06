package mn.eduud.wallet;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;
import mn.eduud.buynow.BuyNowRules;
import mn.eduud.common.Ids;
import mn.eduud.common.Rows;
import mn.eduud.config.AppProperties;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * Худалдан авалтын кредитийн DB үйлдлүүд. {@link #awardForAuction} ба {@link #release} нь
 * дуудагчийн транзакц ДОТОР ажиллана (auction хаах, захиалга дуусгах); {@link #reserve}
 * өөрийн транзакцтай.
 */
@Service
public class CreditService {
  private final JdbcClient db;
  private final Rows rows;
  private final TransactionTemplate tx;
  private final int perTokenMnt;

  public CreditService(JdbcClient db, Rows rows, TransactionTemplate tx, AppProperties props) {
    this.db = db;
    this.rows = rows;
    this.tx = tx;
    this.perTokenMnt = props.credit().perTokenMnt();
  }

  /** Олгосон кредит (tx дууссаны дараа socket-ээр мэдэгдэнэ). */
  public record Earned(String userId, int amountMnt, int paidTokens) {}

  /**
   * Дуудлага дуусахад ялагчаас бусад оролцогч бүрт төлбөртэй эрхийн зарцуулалтаар кредит олгоно.
   * Урамшууллын (bonus) эрх тоологдохгүй (төлбөртэй эрх = tokens - bonus_tokens). Idempotent: (user_id, auction_id) 'earned' unique
   * индекс + ON CONFLICT DO NOTHING — хоёр дахь удаад wallet өөрчлөгдөхгүй.
   * Wallet-уудыг user_id-ийн дарааллаар шинэчилнэ (BidProcessor-той deadlock-гүй).
   */
  public List<Earned> awardForAuction(String auctionId, String winnerId) {
    Map<String, Integer> paid = new TreeMap<>();
    db.sql("SELECT user_id, sum(tokens - bonus_tokens) AS n FROM bids WHERE auction_id = ? GROUP BY user_id")
        .param(auctionId)
        .query(rows.camel())
        .list()
        .forEach(r -> paid.put((String) r.get("userId"), ((Number) r.get("n")).intValue()));
    Map<String, Integer> credits = CreditRules.creditForAuction(paid, winnerId, perTokenMnt);

    List<Earned> earned = new ArrayList<>();
    for (Map.Entry<String, Integer> e : credits.entrySet()) {
      int inserted =
          db.sql(
                  "INSERT INTO credit_transactions (id, user_id, amount, kind, auction_id) VALUES (?, ?, ?, 'earned', ?)"
                      + " ON CONFLICT (user_id, auction_id) WHERE kind = 'earned' DO NOTHING")
              .params(Ids.uuid(), e.getKey(), e.getValue(), auctionId)
              .update();
      if (inserted == 0) continue; // өмнө нь олгосон
      db.sql("UPDATE wallets SET credit_mnt = credit_mnt + ?, updated_at = now() WHERE user_id = ?")
          .params(e.getValue(), e.getKey())
          .update();
      earned.add(new Earned(e.getKey(), e.getValue(), paid.get(e.getKey())));
    }
    return earned;
  }

  /** Захиалгад кредит нөөцлөсний үр дүн. dueMnt = wire.mn-ээр төлөх дүн. */
  public record Reservation(int creditApplied, int dueMnt, int finalPrice, int creditLeft) {}

  /**
   * Захиалгын төлбөрт кредит нөөцөлнө: x = min(кредит, эцсийн үнэ - аль хэдийн хасагдсан).
   * Захиалгын мөр түгжигдэх тул давхар дуудахад нөөц давхардахгүй (хоёр дахь удаад x = 0).
   * Pending биш/эзэмшигч биш бол null.
   */
  public Reservation reserve(String orderId, String userId) {
    return tx.execute(
        s -> {
          Map<String, Object> o =
              db.sql(
                      "SELECT final_price, credit_applied, buy_now FROM orders"
                          + " WHERE id = ? AND winner_id = ? AND status = 'pending' FOR UPDATE")
                  .params(orderId, userId)
                  .query(rows.camel())
                  .optional()
                  .orElse(null);
          if (o == null) return null;
          int finalPrice = ((Number) o.get("finalPrice")).intValue();
          int applied = ((Number) o.get("creditApplied")).intValue();
          int credit =
              db.sql("SELECT credit_mnt FROM wallets WHERE user_id = ? FOR UPDATE")
                  .param(userId)
                  .query(Integer.class)
                  .optional()
                  .orElse(0);
          // Давхар хөнгөлөлтгүй: шууд авалтын захиалгад кредит хасагдахгүй (оноогоор хөнгөлсөн)
          boolean buyNow = Boolean.TRUE.equals(o.get("buyNow"));
          int x = buyNow ? 0 : CreditRules.reserveAmount(credit, finalPrice, applied);
          if (x > 0) {
            int ok =
                db.sql(
                        "UPDATE wallets SET credit_mnt = credit_mnt - ?, updated_at = now()"
                            + " WHERE user_id = ? AND credit_mnt >= ?")
                    .params(x, userId, x)
                    .update();
            if (ok == 1) {
              db.sql("UPDATE orders SET credit_applied = credit_applied + ?, updated_at = now() WHERE id = ?")
                  .params(x, orderId)
                  .update();
              db.sql(
                      "INSERT INTO credit_transactions (id, user_id, amount, kind, auction_id, order_id)"
                          + " SELECT ?, ?, ?, 'applied', auction_id, id FROM orders WHERE id = ?")
                  .params(Ids.uuid(), userId, -x, orderId)
                  .update();
              applied += x;
              credit -= x;
            }
          }
          return new Reservation(applied, CreditRules.amountDue(finalPrice, applied), finalPrice, credit);
        });
  }

  /**
   * Төлөгдөөгүй захиалгад нөөцөлсөн кредитийг wallet-д буцаана. Дуудагчийн транзакц дотор.
   * Idempotent: 'released' unique индекс (order_id) + credit_applied 0 болно.
   * Буцаасан дүн (0 = юу ч хийгээгүй).
   */
  public int release(String orderId, String userId, int creditApplied) {
    if (creditApplied <= 0) return 0;
    int inserted =
        db.sql(
                "INSERT INTO credit_transactions (id, user_id, amount, kind, auction_id, order_id)"
                    + " SELECT ?, ?, ?, 'released', auction_id, id FROM orders WHERE id = ?"
                    + " ON CONFLICT (order_id) WHERE kind = 'released' DO NOTHING")
            .params(Ids.uuid(), userId, creditApplied, orderId)
            .update();
    if (inserted == 0) return 0;
    db.sql("UPDATE wallets SET credit_mnt = credit_mnt + ?, updated_at = now() WHERE user_id = ?")
        .params(creditApplied, userId)
        .update();
    db.sql("UPDATE orders SET credit_applied = 0 WHERE id = ?").param(orderId).update();
    // Хугацаа дууссан захиалгын нээлттэй нэхэмжлэх хожим төлөгдөж кредитийг давхар ашиглахаас сэргийлнэ
    db.sql("UPDATE payments SET status = 'failed' WHERE order_id = ? AND status = 'pending'").param(orderId).update();
    return creditApplied;
  }

  /** wallet_updated event-ийн payload: balance = төлбөртэй + урамшууллын эрх. */
  public Map<String, Object> walletPayload(String userId) {
    Map<String, Object> w =
        db.sql("SELECT balance, bonus_tokens, credit_mnt, spent_points FROM wallets WHERE user_id = ?")
            .param(userId)
            .query(rows.camel())
            .optional()
            .orElse(null);
    Map<String, Object> m = new LinkedHashMap<>();
    int balance = w == null ? 0 : ((Number) w.get("balance")).intValue();
    int bonus = w == null ? 0 : ((Number) w.get("bonusTokens")).intValue();
    m.put("balance", balance + bonus);
    m.put("bonusTokens", bonus);
    m.put("creditMnt", w == null ? 0 : ((Number) w.get("creditMnt")).intValue());
    m.putAll(BuyNowRules.pointsInfo(w == null ? 0 : ((Number) w.get("spentPoints")).intValue()));
    return m;
  }
}

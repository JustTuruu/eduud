package mn.eduud.orders;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import mn.eduud.common.ApiException;
import mn.eduud.common.Ids;
import mn.eduud.common.Rows;
import mn.eduud.common.auth.AuthAnnotations.CurrentUser;
import mn.eduud.common.auth.AuthUser;
import mn.eduud.payments.PaymentsService;
import mn.eduud.payments.WireService;
import mn.eduud.payments.WireService.WireInvoice;
import mn.eduud.wallet.CreditService;
import mn.eduud.wallet.CreditService.Reservation;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/orders")
public class OrdersController {
  private final JdbcClient db;
  private final Rows rows;
  private final WireService wire;
  private final PaymentsService payments;
  private final CreditService credit;

  public OrdersController(
      JdbcClient db, Rows rows, WireService wire, PaymentsService payments, CreditService credit) {
    this.db = db;
    this.rows = rows;
    this.wire = wire;
    this.payments = payments;
    this.credit = credit;
  }

  /** Prisma: `include: { auction: { select: { id, title, images } } }`. */
  @GetMapping
  public List<Map<String, Object>> myOrders(@CurrentUser AuthUser user) {
    return db.sql(
            "SELECT o.id, o.auction_id, o.winner_id, o.final_price, o.pay_deadline, o.status, o.delivery_info,"
                + " o.prize_place, o.prize_title, o.credit_applied, o.buy_now, o.discount_mnt, o.points_used,"
                + " GREATEST(o.final_price - o.credit_applied, 0) AS amount_due, o.created_at, o.updated_at,"
                + " json_build_object('id', a.id, 'title', a.title, 'images', a.images) AS auction"
                + " FROM orders o JOIN auctions a ON a.id = o.auction_id WHERE o.winner_id = ?"
                + " ORDER BY o.created_at DESC")
        .param(user.id())
        .query(rows.camel())
        .list();
  }

  /**
   * Ялсан барааны төлбөрийг төлөх wire.mn invoice үүсгэнэ. Эхлээд хэрэглэгчийн худалдан авалтын
   * кредитийг (хожигдсон дуудлагаас олсон) захиалгад нөөцөлнө: нэхэмжлэх = эцсийн үнэ - кредит.
   * Нөөц нь захиалгын мөрийг түгжиж хийгдэх тул давхар дуудахад кредит давхар хасагдахгүй.
   * Төлөх дүн 0 болбол wire.mn-гүйгээр ердийн settle замаар шууд "paid" болгоно.
   */
  @PostMapping("/{id}/pay")
  public Map<String, Object> pay(@CurrentUser AuthUser user, @PathVariable UUID id) {
    Map<String, Object> order =
        db.sql(
                "SELECT o.id, o.final_price, o.credit_applied, o.status, a.title FROM orders o"
                    + " JOIN auctions a ON a.id = o.auction_id WHERE o.id = ? AND o.winner_id = ?")
            .params(id.toString(), user.id())
            .query(rows.camel())
            .optional()
            .orElseThrow(() -> ApiException.notFound("Захиалга олдсонгүй"));
    if ("paid".equals(order.get("status"))) throw ApiException.badRequest("Төлбөр аль хэдийн хийгдсэн.");
    if (!"pending".equals(order.get("status"))) throw ApiException.badRequest("Захиалгын хугацаа дууссан.");
    int finalPrice = ((Number) order.get("finalPrice")).intValue();

    // Өмнө үүсгэсэн pending invoice байвал түүнийгээ буцаана (кредитийг дахин нөөцөлхгүй)
    Map<String, Object> pending =
        db.sql(
                "SELECT id, wire_invoice_id, amount_mnt FROM payments WHERE order_id = ? AND status = 'pending'"
                    + " AND wire_invoice_id IS NOT NULL ORDER BY created_at DESC LIMIT 1")
            .param(id.toString())
            .query(rows.camel())
            .optional()
            .orElse(null);
    if (pending != null) {
      Map<String, Object> res = new LinkedHashMap<>();
      res.put("paymentId", pending.get("id"));
      res.put("invoiceId", pending.get("wireInvoiceId"));
      res.put("amountMnt", pending.get("amountMnt"));
      res.put("finalPrice", finalPrice);
      res.put("creditApplied", order.get("creditApplied"));
      return res;
    }

    Reservation r = credit.reserve(id.toString(), user.id());
    if (r == null) throw ApiException.badRequest("Захиалгын хугацаа дууссан.");
    int due = r.dueMnt();

    String paymentId = Ids.uuid();
    db.sql(
            "INSERT INTO payments (id, user_id, kind, order_id, amount_mnt, status)"
                + " VALUES (?, ?, 'order', ?, ?, 'pending')")
        .params(paymentId, user.id(), id.toString(), due)
        .update();

    Map<String, Object> res = new LinkedHashMap<>();
    res.put("paymentId", paymentId);
    res.put("amountMnt", due);
    res.put("finalPrice", finalPrice);
    res.put("creditApplied", r.creditApplied());
    if (due == 0) {
      // Кредит бүх үнийг нөхсөн: wire.mn-гүйгээр ердийн settle (order paid, order_paid event)
      payments.settle(paymentId, Map.of("creditOnly", true));
      res.put("invoiceId", null);
      res.put("status", "paid");
      return res;
    }
    WireInvoice invoice = wire.createInvoice(due, "E-Duud ялалт: " + order.get("title"), paymentId);
    db.sql("UPDATE payments SET wire_invoice_id = ? WHERE id = ?").params(invoice.invoiceId(), paymentId).update();

    res.put("invoiceId", invoice.invoiceId());
    res.put("qrText", invoice.qrText());
    res.put("qrImageUrl", invoice.qrImageUrl());
    res.put("deeplink", invoice.deeplink());
    return res;
  }

  @PostMapping("/{id}/payments/{paymentId}/check")
  public Map<String, Object> check(@CurrentUser AuthUser user, @PathVariable UUID id, @PathVariable UUID paymentId) {
    return payments.checkAndSettle(user.id(), paymentId.toString());
  }
}

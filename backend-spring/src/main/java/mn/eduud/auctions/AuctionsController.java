package mn.eduud.auctions;

import java.util.List;
import java.util.Map;
import java.util.UUID;
import mn.eduud.buynow.BuyNowService;
import mn.eduud.common.ApiException;
import mn.eduud.common.auth.AuthAnnotations.CurrentUser;
import mn.eduud.common.auth.AuthAnnotations.Public;
import mn.eduud.common.auth.AuthUser;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/auctions")
public class AuctionsController {
  private final AuctionsService auctions;
  private final BidService bids;
  private final BuyNowService buyNow;

  public AuctionsController(AuctionsService auctions, BidService bids, BuyNowService buyNow) {
    this.auctions = auctions;
    this.bids = bids;
    this.buyNow = buyNow;
  }

  /** «Шууд авах» body: tierPct = сонгосон хөнгөлөлтийн хувь (байхгүй бол хамгийн сайн, 0 = хөнгөлөлтгүй). */
  public record BuyNowDto(Integer tierPct) {}

  /** Шууд авах боломж, шат бүрийн хөнгөлөлт/төлөх дүн, хэрэглэгчийн оноо. */
  @GetMapping("/{id}/buy-now")
  public Map<String, Object> buyNowQuote(@CurrentUser AuthUser user, @PathVariable UUID id) {
    return buyNow.quote(id.toString(), user.id());
  }

  /** Шууд авна: захиалга үүсгэж буцаана, апп ердийн /orders/{id}/pay замаар төлнө. */
  @PostMapping("/{id}/buy-now")
  @ResponseStatus(HttpStatus.CREATED)
  public Map<String, Object> buyNowPurchase(
      @CurrentUser AuthUser user, @PathVariable UUID id, @RequestBody(required = false) BuyNowDto dto) {
    return buyNow.purchase(id.toString(), user.id(), dto == null ? null : dto.tierPct());
  }

  @Public
  @GetMapping
  public List<Map<String, Object>> list(@RequestParam(required = false) String status) {
    return auctions.list(status);
  }

  @Public
  @GetMapping("/{id}")
  public Map<String, Object> detail(@PathVariable UUID id) {
    return auctions.detail(id.toString());
  }

  /** Дууссан дуудлагад хожигдсон хэрэглэгчид олгосон кредит: {paidTokens, creditMnt}. */
  @GetMapping("/{id}/my-credit")
  public Map<String, Object> myCredit(@CurrentUser AuthUser user, @PathVariable UUID id) {
    return auctions.myCredit(id.toString(), user.id());
  }

  @PostMapping("/{id}/bid")
  public ResponseEntity<Map<String, Object>> bid(
      @CurrentUser AuthUser user,
      @PathVariable UUID id,
      @RequestBody(required = false) Map<String, Object> body) {
    return bids.placeBid(id.toString(), user.id(), parseStep(body));
  }

  /** Body-ийн `step`-ийг бүхэл тоо болгоно; байхгүй бол null, тоо биш бол 400. */
  private static Integer parseStep(Map<String, Object> body) {
    Object v = body == null ? null : body.get("step");
    if (v == null) return null;
    if (v instanceof Integer i) return i;
    throw ApiException.badRequest("Алхам 1–5 ₮ байх ёстой");
  }
}

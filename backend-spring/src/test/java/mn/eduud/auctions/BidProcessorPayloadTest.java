package mn.eduud.auctions;

import static org.junit.jupiter.api.Assertions.assertEquals;

import java.time.Instant;
import java.util.Map;
import org.junit.jupiter.api.Test;

class BidProcessorPayloadTest {
  @Test
  void createdAtМиллисекундтэйФорматтай() {
    assertEquals("2026-11-18T10:04:47.226Z", BidProcessor.formatMillisUtc(Instant.parse("2026-11-18T10:04:47.226Z")));
    // Мс нь 0 үед ч 3 орон хадгалагдана
    assertEquals("2026-11-18T10:04:47.000Z", BidProcessor.formatMillisUtc(Instant.parse("2026-11-18T10:04:47Z")));
  }

  @Test
  void bidPlacedPayloadBidIdБаCreatedAtАгуулна() {
    BidCommand cmd = new BidCommand("bid-1", "auc-1", "u-1", Instant.parse("2026-11-18T10:04:47.100Z").toEpochMilli(), 1);
    var a =
        new BidProcessor.Accepted(
            cmd, 1500, Instant.parse("2026-11-18T10:05:00Z"), false, null, 3, 10, 0, Map.of("id", "u-1"),
            Instant.parse("2026-11-18T10:04:47.226Z"));
    Map<String, Object> p = BidProcessor.placedPayload(a);
    assertEquals("bid-1", p.get("bidId"));
    assertEquals("2026-11-18T10:04:47.226Z", p.get("createdAt"));
    assertEquals("2026-11-18T10:04:47.100Z", p.get("receivedAt"));
    assertEquals(1500, p.get("price"));
  }
}

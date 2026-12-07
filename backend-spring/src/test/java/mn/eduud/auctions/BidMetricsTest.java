package mn.eduud.auctions;

import static org.junit.jupiter.api.Assertions.assertEquals;

import io.micrometer.core.instrument.simple.SimpleMeterRegistry;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

class BidMetricsTest {

  @Test
  @DisplayName("mode/outcome тус бүрийн counter тусдаа нэмэгдэнэ")
  void countsPerModeAndOutcome() {
    // Arrange
    SimpleMeterRegistry registry = new SimpleMeterRegistry();
    BidMetrics metrics = new BidMetrics(registry);

    // Act
    metrics.record("kafka", "queued", System.nanoTime());
    metrics.record("kafka", "queued", System.nanoTime());
    metrics.record("kafka", "error", System.nanoTime());
    metrics.record("direct", "rejected", System.nanoTime());

    // Assert
    assertEquals(2.0, registry.get("bids.received").tags("mode", "kafka", "outcome", "queued").counter().count());
    assertEquals(1.0, registry.get("bids.received").tags("mode", "kafka", "outcome", "error").counter().count());
    assertEquals(1.0, registry.get("bids.received").tags("mode", "direct", "outcome", "rejected").counter().count());
  }

  @Test
  @DisplayName("bids.request timer хугацааг бүртгэнэ")
  void recordsTimer() {
    // Arrange
    SimpleMeterRegistry registry = new SimpleMeterRegistry();
    BidMetrics metrics = new BidMetrics(registry);

    // Act
    metrics.record("direct", "accepted", System.nanoTime() - 5_000_000L);

    // Assert
    var timer = registry.get("bids.request").tags("mode", "direct", "outcome", "accepted").timer();
    assertEquals(1, timer.count());
    assertEquals(true, timer.totalTime(java.util.concurrent.TimeUnit.MILLISECONDS) >= 5.0);
  }
}

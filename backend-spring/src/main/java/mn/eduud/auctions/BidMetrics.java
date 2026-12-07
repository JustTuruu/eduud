package mn.eduud.auctions;

import io.micrometer.core.instrument.Counter;
import io.micrometer.core.instrument.MeterRegistry;
import io.micrometer.core.instrument.Timer;
import java.util.concurrent.TimeUnit;
import org.springframework.stereotype.Component;

/**
 * POST /auctions/:id/bid хүсэлтийн custom метрик (Prometheus-д гарна).
 *
 * <ul>
 *   <li>{@code bids.received{mode,outcome}} — хүлээн авсан саналын тоо</li>
 *   <li>{@code bids.request{mode,outcome}} — хүсэлт боловсруулсан нийт хугацаа (histogram)</li>
 * </ul>
 *
 * mode: kafka | direct; outcome: queued | accepted | rejected | error.
 */
@Component
public class BidMetrics {
  private final MeterRegistry registry;

  public BidMetrics(MeterRegistry registry) {
    this.registry = registry;
  }

  /** Нэг хүсэлтийн үр дүнг бүртгэнэ. startNanos нь System.nanoTime()-аар авсан эхлэх агшин. */
  public void record(String mode, String outcome, long startNanos) {
    // Micrometer ижил нэр/tag-тай meter-ийг cache хийдэг тул дахин register хийхэд хямд
    Counter.builder("bids.received")
        .description("Хүлээн авсан саналын тоо")
        .tag("mode", mode)
        .tag("outcome", outcome)
        .register(registry)
        .increment();
    Timer.builder("bids.request")
        .description("Саналын хүсэлт боловсруулсан хугацаа")
        .tag("mode", mode)
        .tag("outcome", outcome)
        .publishPercentileHistogram()
        .register(registry)
        .record(System.nanoTime() - startNanos, TimeUnit.NANOSECONDS);
  }
}

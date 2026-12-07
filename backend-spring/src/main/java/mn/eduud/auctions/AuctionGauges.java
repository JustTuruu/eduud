package mn.eduud.auctions;

import io.micrometer.core.instrument.Gauge;
import io.micrometer.core.instrument.MeterRegistry;
import io.micrometer.core.instrument.binder.MeterBinder;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Component;

/** `auctions.live` gauge — одоо явагдаж буй (status='live') дуудлагын тоо. */
@Component
public class AuctionGauges implements MeterBinder {
  private static final Logger log = LoggerFactory.getLogger(AuctionGauges.class);

  private final JdbcClient db;

  public AuctionGauges(JdbcClient db) {
    this.db = db;
  }

  @Override
  public void bindTo(MeterRegistry registry) {
    // Prometheus 5 секунд тутамд scrape хийдэг тул энэ count(*) хүсэлт хямд (индекстэй хүснэгт)
    Gauge.builder("auctions.live", this, AuctionGauges::countLive)
        .description("Явагдаж буй дуудлагын тоо")
        .register(registry);
  }

  private double countLive() {
    try {
      Long n = db.sql("SELECT count(*) FROM auctions WHERE status = 'live'").query(Long.class).single();
      return n == null ? Double.NaN : n.doubleValue();
    } catch (Exception e) {
      log.debug("auctions.live уншиж чадсангүй: {}", e.getMessage());
      return Double.NaN;
    }
  }
}

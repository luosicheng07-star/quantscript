// Example 3 — Trading a UTC session (XAUUSD, 15m)
//
// Buy once when the bar timestamp enters the window. Exit at the first
// outside bar. The opening hour is included and the closing hour excluded.
// In this simulation market orders fill at the next available bar open.

mode({ type: "backtest", name: "Example 3 - UTC Session" });
broker({ adapter: "sim", config: {
  initial_capital: 10000,
  execution_strategy: "bar-match-hedging",
  spread: 0
} });

candles({ symbol: "XAUUSD", resolution: "15m", adapter: "parquet" });

const sym = "XAUUSD";
const startHour = input.int(8, "Start hour UTC");
const endHour = input.int(10, "End hour UTC");
const posTag = "EX3UTC";
let previousTime = -1;
let heldSession = -1;

event.onCandle((candle) => {
  // Equal or invalid hours disable the example.
  if (startHour < 0 || startHour > 23 || endHour < 0 || endHour > 23 || startHour == endHour) {
    return;
  }

  // 1. RECONCILE. Only manage positions opened by this example.
  let positions = strategy.positions({ tag: posTag });
  let now = candle.time;
  if (now <= previousTime) { return; }

  // 2. SESSION. Shift the day boundary to the start hour. A window
  // from 22 to 02 then belongs to one session on both sides of midnight.
  let seconds = now - startHour * 3600;
  let session = Math.floor(seconds / 86400);
  let elapsed = seconds - session * 86400;
  let duration = ((endHour - startHour + 24) % 24) * 3600;
  let inside = elapsed < duration;
  let opened = previousTime >= 0 && previousTime < now - elapsed && inside;
  previousTime = now;

  // 3. ACT. If a gap hid the exit, close the old position first.
  if (positions.length > 0) {
    if (!inside || heldSession != session) {
      let flat = trade.closeAll(positions, {
        reason: "UTC session ended",
        tags: ["ex3", "exit"]
      });
      if (flat.closed != positions.length) {
        console.log("Session exit incomplete. Closed " + flat.closed + " of " + positions.length);
      }
    }
    return;
  }

  // Starting mid-session is not an observed crossing. Wait for the next one.
  if (!opened) { return; }
  let result = trade.buy({
    symbol: sym,
    size: { lots: 0.01 },
    comment: posTag + "_BUY",
    reason: "UTC session opened",
    tags: ["ex3", "entry"]
  });
  if (result.success) {
    heldSession = session;
  } else if (result.error.code != "HISTORICAL_BAR") {
    console.log("Session entry rejected. " + result.error.code + " " + result.error.message);
  }
});

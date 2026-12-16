// Pickup deadline rules (Kazakhstan time, UTC+5).
// Day 1 is the day after the package was marked ready. A new day starts at
// 06:00, so 22:00 Monday and 02:00 Tuesday both make Tuesday day 1.
// On the last day clients are warned at 10:00 and 13:00; the deadline is 15:00.
const HOUR = 3600000;
const DAY = 24 * HOUR;
const TZ = 5 * HOUR;
const DAY_START = 6 * HOUR;

const dayNo = (readyMs, nowMs) =>
  Math.floor((nowMs + TZ) / DAY) - Math.floor((readyMs + TZ - DAY_START) / DAY);

const localHour = (nowMs) => Math.floor(((nowMs + TZ) % DAY) / HOUR);

/** What to send at this moment, or null. `key` prevents sending the same one twice. */
function reminderFor(readyMs, nowMs, holdDays) {
  const d = dayNo(readyMs, nowMs);
  const h = localHour(nowMs);
  if (d < 1 || d > holdDays) return null;
  if (d < holdDays) return h < 13 ? { type: 'remind', left: holdDays - d, key: `${d}-10` } : null;
  if (h >= 15) return null;
  return h >= 13 ? { type: 'last2', key: `${d}-13` } : { type: 'last', key: `${d}-10` };
}

/** Weekday of the last pickup day: 0 = Sunday … 6 = Saturday. */
function deadlineWeekday(readyMs, holdDays) {
  const lastDay = Math.floor((readyMs + TZ - DAY_START) / DAY) + holdDays;
  return (lastDay + 4) % 7; // 1 Jan 1970 was a Thursday
}

module.exports = { dayNo, localHour, reminderFor, deadlineWeekday };

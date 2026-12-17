import assert from "node:assert/strict";
import test from "node:test";

import { formatDateTime, formatMoney, formatNumber } from "../lib/locale.ts";

test("Pashto receipts keep the Kabul day across UTC midnight without English AM or PM", () => {
  const stamp = formatDateTime("2026-12-16T19:30:01Z","ps-AF",{timeZone:"Asia/Kabul"});
  assert.match(stamp,/۱۷\/۱۲\/۲۰۲۶/);
  assert.match(stamp,/۰۰:۰۰:۰۱/);
  assert.doesNotMatch(stamp,/[a-z0-9]/i);
});

test("customer numbers use deterministic English and RTL digits", () => {
  assert.equal(formatNumber(1234, "en"), "1,234");
  assert.equal(formatNumber(1234, "fa-AF"), "۱٬۲۳۴");
  assert.equal(formatNumber(1234, "ps-AF"), "۱٬۲۳۴");
});

test("money formatting does not depend on browser Intl support", () => {
  assert.equal(formatMoney("60", "en"), "60 AFN");
  assert.equal(formatMoney("60", "fa-AF"), "۶۰ افغانی");
  assert.equal(formatMoney("60", "ps-AF"), "۶۰ افغانۍ");
  assert.equal(formatMoney("1211.50", "fa-AF"), "۱٬۲۱۱٫۵۰ افغانی");
  assert.equal(formatMoney("1211.50", "en"), "1,211.50 AFN");
});

test("Dari help step counters use localized digits without artificial leading zeroes", () => {
  assert.deepEqual([1, 2].map(step => formatNumber(step, "fa-AF")), ["۱", "۲"]);
});

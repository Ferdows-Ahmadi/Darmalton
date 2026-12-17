// Read-only checks for the exact image. Run on stdin in the private container
// or use node scripts/production/verify_storefront.mjs --public after a switch.
(async () => {
  const deployed = process.argv.includes("--public");
  const apex = "https://darmalton.com";
  const base = deployed ? apex : "http://127.0.0.1:3000";
  function check(condition, label) {
    if (!condition) throw new Error("Failed " + label);
  }
  async function read(path, status = 200) {
    const response = await fetch(base + path, {
      redirect: "manual", signal: AbortSignal.timeout(20000),
    });
    check(response.status === status, path + " returned " + response.status);
    const body = await response.text();
    return { body, headers: response.headers };
  }
  for (const [path, lang, dir] of [
    ["/", "fa-AF", "rtl"], ["/?lang=ps-AF", "ps-AF", "rtl"], ["/?lang=en", "en", "ltr"],
  ]) {
    const { body, headers } = await read(path);
    check(body.includes('<html lang="' + lang + '" dir="' + dir + '"'), path + " locale");
    check(body.includes("ps-hero") && body.includes("ps-home") && !body.includes("ps-mobile-page"), path + " homepage");
    check(body.includes('href="/prescription-help"'), path + " closed intake guide");
    const cards = (body.match(/data-family=/g) || []).length;
    check(cards && body.includes("ps-category-grid"), path + " catalogue");
    for (const key of ["content-security-policy", "strict-transport-security", "x-frame-options", "referrer-policy", "x-content-type-options", "permissions-policy"]) {
      check(headers.has(key), path + " " + key);
    }
    console.log("Homepage", lang, dir, cards, "product cards");
  }
  const app = await read("/app");
  check(app.body.includes("ps-mobile-page") && !app.body.includes("ps-hero"), "/app");
  const shop = await read("/shop");
  const detail = shop.body.match(/href="(\/medicines\/[0-9a-f-]{36})"/);
  check(detail && shop.body.includes("data-family="), "shop");
  const pack = await read(detail[1]);
  check(pack.body.includes("<h1") && pack.body.includes("ps-store"), "medicine detail");
  const staff = await read("/staff", 307);
  const location = new URL(staff.headers.get("location"), base);
  check(location.origin === apex && location.pathname === "/staff/login", "anonymous staff redirect");
  for (const path of ["/login", "/staff/login"]) {
    const { headers } = await read(path);
    check(headers.get("x-robots-tag")?.includes("noindex") && headers.get("cache-control")?.includes("no-store"), path + " privacy");
  }
  for (const path of ["/downloads", "/downloads/marker.apk"]) {
    const { headers } = await read(path, 404);
    check(headers.get("cache-control")?.includes("no-store"), "downloads");
  }
  check((await read("/licenses/persian-shop.txt")).body.includes("Hesam Peyvandi"), "MIT notice");
  console.log("App preview, shop, pack, privacy, staff boundary, download safeguards and license passed.");
  if (deployed) {
    const www = await fetch("https://www.darmalton.com/", { redirect: "manual", signal: AbortSignal.timeout(20000) });
    check([301, 302, 307, 308].includes(www.status) && new URL(www.headers.get("location")).href === apex + "/", "www redirect");
    const health = await fetch("https://api.darmalton.com/api/v1/health/", { redirect: "error", signal: AbortSignal.timeout(20000) });
    check(health.ok && (await health.json()).status === "ok", "public API health");
    console.log("Public redirect and API health passed.");
  }
})().catch(error => {
  console.error(error.message);
  process.exitCode = 1;
});

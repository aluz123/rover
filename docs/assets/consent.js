// Cookie consent + Google Analytics 4. GA (cookies, IP) loads only after the visitor clicks Accept.
// The choice is remembered on this device; "Cookie settings" in the footer reopens the banner.
(() => {
  const GA_ID = "G-53ZLX21GMS";   // e.g. "G-ABC123XYZ" (set once the Google Analytics property exists)
  if (!GA_ID) { document.querySelectorAll("[data-cookie-settings]").forEach(a => a.hidden = true); return; }
  const KEY = "rover-consent";
  const get = () => { try { return localStorage.getItem(KEY); } catch (e) { return null; } };
  const set = v => { try { localStorage.setItem(KEY, v); } catch (e) {} };
  let loaded = false;
  const loadGA = () => {
    if (loaded) return; loaded = true;
    window.dataLayer = window.dataLayer || []; window.gtag = function () { dataLayer.push(arguments); };
    gtag("js", new Date()); gtag("config", GA_ID);
    const s = document.createElement("script"); s.async = true; s.src = "https://www.googletagmanager.com/gtag/js?id=" + GA_ID; document.head.appendChild(s);
  };
  const clearGA = () => document.cookie.split(";").map(c => c.split("=")[0].trim()).filter(n => n.startsWith("_ga"))
    .forEach(n => { document.cookie = n + "=; Max-Age=0; path=/; domain=.getrover.dev"; document.cookie = n + "=; Max-Age=0; path=/"; });
  const bar = document.createElement("div");
  bar.setAttribute("role", "dialog"); bar.setAttribute("aria-label", "Cookie choices"); bar.hidden = true;
  bar.style.cssText = "position:fixed;left:16px;right:16px;bottom:16px;z-index:50;max-width:620px;margin:0 auto;padding:16px 18px;border-radius:16px;background:#1d1a33;color:#ece9ff;box-shadow:0 0 0 1px rgba(255,255,255,.12),0 20px 60px rgba(0,0,0,.6);font:14px/1.5 system-ui,sans-serif;display:flex;gap:14px;align-items:center;flex-wrap:wrap";
  bar.innerHTML = '<span style="flex:1 1 260px">We use cookies to understand how people find and use Rover, so we can make it better. <a href="/privacy#cookies" style="color:#ffa766">Learn more</a></span>' +
    '<span style="display:flex;gap:8px"><button data-c="reject" style="cursor:pointer;padding:8px 14px;border-radius:10px;border:0;background:rgba(255,255,255,.08);color:#ece9ff;font:inherit">Reject</button>' +
    '<button data-c="accept" style="cursor:pointer;padding:8px 14px;border-radius:10px;border:0;background:#ff8a3d;color:#1a0d05;font:inherit;font-weight:600">Accept</button></span>';
  bar.addEventListener("click", e => {
    const c = e.target.getAttribute && e.target.getAttribute("data-c"); if (!c) return;
    set(c); bar.hidden = true;
    if (c === "accept") loadGA(); else { clearGA(); if (loaded) location.reload(); }
  });
  document.addEventListener("DOMContentLoaded", () => {
    document.body.appendChild(bar);
    const c = get();
    if (c === "accept") loadGA(); else if (c !== "reject") bar.hidden = false;
    document.querySelectorAll("[data-cookie-settings]").forEach(a => a.addEventListener("click", e => { e.preventDefault(); bar.hidden = false; }));
  });
})();

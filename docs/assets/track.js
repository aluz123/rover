// Rover site funnel: anonymous counters (no cookies, no storage, no IDs). See /privacy.
(() => {
  const API = "https://2vuj57yjf66jxtzuyyipubfpui0niiey.lambda-url.us-east-1.on.aws/event";
  const q = new URLSearchParams(location.search);
  let src = q.get("utm_source") || q.get("ref") || "";
  if (!src) { try { const h = new URL(document.referrer).hostname.replace(/^www\./, ""); src = h === "getrover.dev" ? "site" : h; } catch (e) { src = "direct"; } }
  const t = e => { try { navigator.sendBeacon(API, new Blob([JSON.stringify({ e, src })], { type: "text/plain" })); } catch (err) {} };
  window.roverTrack = t;
  t(location.pathname.startsWith("/pro") ? "view_pro" : "view_home");
  document.addEventListener("click", ev => {
    const a = ev.target.closest("a"); if (!a) return;
    const h = a.getAttribute("href") || "";
    if (a.hasAttribute("data-download")) t("download_open");
    else if (h.includes("/api/checkout")) t("checkout");
    else if (h === "/pro" || h.startsWith("/pro#") || h.startsWith("/pro?")) t("pro_click");
    else if (a.hasAttribute("data-repo") || h.includes("github.com/aluz123/rover")) t("github");
  }, true);
})();

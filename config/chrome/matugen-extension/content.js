const STYLE_ID = "matugen-chrome-style";

function getMatchingCss(theme, hostname) {
  if (!theme || !theme.sites || !hostname) {
    return "";
  }
  const host = hostname.toLowerCase();
  const matchedDomains = Object.keys(theme.sites).filter((domain) => {
    const d = domain.toLowerCase();
    return host === d || host.endsWith("." + d);
  });

  if (matchedDomains.length === 0) {
    return "";
  }

  // Apply parent domains before more-specific subdomains (e.g. youtube.com before music.youtube.com)
  matchedDomains.sort((a, b) => a.length - b.length);

  const parts = [];
  if (theme.palette) {
    parts.push(theme.palette);
  }
  for (const domain of matchedDomains) {
    parts.push(theme.sites[domain]);
  }
  return parts.join("\n\n");
}

function applyTheme(theme) {
  const css = getMatchingCss(theme, window.location.hostname);
  let styleEl = document.getElementById(STYLE_ID);

  if (!css) {
    if (styleEl) {
      styleEl.remove();
    }
    return;
  }

  if (!styleEl) {
    styleEl = document.createElement("style");
    styleEl.id = STYLE_ID;
    const target = document.head || document.documentElement;
    if (target) {
      target.appendChild(styleEl);
    }
  }

  if (styleEl.textContent !== css) {
    styleEl.textContent = css;
  }
}

chrome.storage.local.get("matugenTheme", (data) => {
  if (data && data.matugenTheme) {
    applyTheme(data.matugenTheme);
  } else {
    try {
      chrome.runtime.sendMessage({ type: "ensure_connected" });
    } catch (_) {
      // Service worker may still be waking up.
    }
  }
});

chrome.storage.onChanged.addListener((changes, areaName) => {
  if (areaName === "local" && changes.matugenTheme) {
    applyTheme(changes.matugenTheme.newValue);
  }
});

// Keep style attached if a SPA replaces <head> or runs before document.head exists
document.addEventListener("DOMContentLoaded", () => {
  const existing = document.getElementById(STYLE_ID);
  if (existing && document.head && existing.parentNode !== document.head) {
    document.head.appendChild(existing);
  } else if (!existing) {
    chrome.storage.local.get("matugenTheme", (data) => {
      if (data && data.matugenTheme) {
        applyTheme(data.matugenTheme);
      }
    });
  }
});

const HOST_NAME = "matugen_chrome";
const KEEPALIVE_ALARM = "matugen_chrome_keepalive";

let port = null;
let reconnectTimer = null;

function connectHost() {
  if (port) {
    return;
  }
  try {
    port = chrome.runtime.connectNative(HOST_NAME);
  } catch (err) {
    console.warn("[MatugenChrome] connectNative failed:", err);
    scheduleReconnect();
    return;
  }

  port.onMessage.addListener((msg) => {
    if (msg && msg.type === "theme_update") {
      chrome.storage.local.set({ matugenTheme: msg });
    }
  });

  port.onDisconnect.addListener(() => {
    const err = chrome.runtime.lastError;
    if (err) {
      console.warn("[MatugenChrome] native host disconnected:", err.message);
    }
    port = null;
    scheduleReconnect();
  });

  try {
    port.postMessage({ type: "get_theme" });
  } catch (_) {
    // Host also pushes initial theme automatically on startup.
  }
}

function scheduleReconnect() {
  if (reconnectTimer) {
    return;
  }
  reconnectTimer = setTimeout(() => {
    reconnectTimer = null;
    connectHost();
  }, 2000);
}

chrome.runtime.onInstalled.addListener(() => {
  chrome.alarms.create(KEEPALIVE_ALARM, { periodInMinutes: 0.5 });
  connectHost();
});

chrome.runtime.onStartup.addListener(() => {
  chrome.alarms.create(KEEPALIVE_ALARM, { periodInMinutes: 0.5 });
  connectHost();
});

chrome.alarms.onAlarm.addListener((alarm) => {
  if (alarm.name === KEEPALIVE_ALARM) {
    connectHost();
    if (port) {
      try {
        port.postMessage({ type: "get_theme" });
      } catch (_) {
        port = null;
        connectHost();
      }
    }
  }
});

chrome.runtime.onMessage.addListener((msg, _sender, sendResponse) => {
  if (msg && msg.type === "ensure_connected") {
    connectHost();
    sendResponse({ ok: true });
  }
});

connectHost();

// ==UserScript==
// @name        YouTube Music WebNowPlaying 3.1.0 Fix
// @namespace   nixos-dotfiles
// @match       https://music.youtube.com/*
// @grant       none
// @version     2.0
// @run-at      document-idle
// @description Fixes WebNowPlaying 3.1.0 on 2026 YouTube Music: restores playerApi, exposes live shuffle-on state, and fixes repeat/shuffle click forwarding.
// ==/UserScript==

(() => {
  'use strict';

  const patch = () => {
    const bar = document.querySelector('ytmusic-player-bar');
    const mp = document.getElementById('movie_player');

    // 1. Restore ytmusic-player-bar.playerApi & isReady() for WebNowPlaying 3.1.0
    if (bar && mp && !bar.playerApi) {
      Object.defineProperty(bar, 'playerApi', {
        get: () => document.getElementById('movie_player'),
        configurable: true,
      });
    }
    if (mp && typeof mp.isReady !== 'function') {
      mp.isReady = () => true;
    }

    // 2. Patch WebNowPlaying's YouTubeMusic site object directly
    //    - info.shuffle: read real `shuffle-on` attribute on ytmusic-player-bar
    //    - events.setRepeat: click the real inner repeat <button> once per toggle-repeat
    //      (works around wnpcli v3.0.0-alpha.6 always sending setRepeat(1))
    //    - events.setShuffle: toggle inner shuffle <button> only when state differs
    const ytm = window._wnp && window._wnp.YouTubeMusic;
    if (ytm && !ytm.__ytmFixPatched) {
      ytm.__ytmFixPatched = true;
      ytm.info.shuffle = () =>
        !!document.querySelector('ytmusic-player-bar')?.hasAttribute('shuffle-on');
      ytm.events.setRepeat = () => {
        document.querySelector('ytmusic-player-bar .repeat button')?.click();
      };
      ytm.events.setShuffle = (target) => {
        const cur = !!document
          .querySelector('ytmusic-player-bar')
          ?.hasAttribute('shuffle-on');
        if (typeof target === 'boolean' && target === cur) return;
        document.querySelector('ytmusic-player-bar .shuffle button')?.click();
      };
    }

    // 3. Fallback inner-button click forwarding on .repeat / .shuffle wrappers
    for (const sel of ['.repeat', '.shuffle']) {
      for (const el of document.querySelectorAll(sel)) {
        if (!el.__wnpClickPatched) {
          el.__wnpClickPatched = true;
          el.click = () => {
            const btn = document.querySelector(`ytmusic-player-bar ${sel} button`);
            if (btn) btn.click();
          };
        }
      }
    }
  };

  patch();
  const obs = new MutationObserver(patch);
  obs.observe(document.documentElement, { childList: true, subtree: true });
  // Poll briefly in case WebNowPlaying injects window._wnp after initial DOM mutations settle
  let tries = 0;
  const timer = setInterval(() => {
    patch();
    if ((window._wnp && window._wnp.YouTubeMusic && window._wnp.YouTubeMusic.__ytmFixPatched) || ++tries > 40) {
      clearInterval(timer);
    }
  }, 250);
})();

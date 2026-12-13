import Foundation

/// JavaScript bridge injected into `music.youtube.com` to observe live metadata/playback state
/// and execute native player commands with minimal overhead.
public enum YouTubeMusicBridgeScript {
    public static let messageHandlerName = "lumaPlayer"

    public static let source: String = #"""
    (function() {
      if (window.__lumaInstalled) return;
      window.__lumaInstalled = true;

      // Subtle native dark scrollbars & cleaner embedded layout
      function injectStyles() {
        if (document.getElementById('luma-injected-style')) return;
        const style = document.createElement('style');
        style.id = 'luma-injected-style';
        style.textContent = `
          ::-webkit-scrollbar { width: 6px; height: 6px; }
          ::-webkit-scrollbar-track { background: transparent; }
          ::-webkit-scrollbar-thumb { background: rgba(255,255,255,0.16); border-radius: 3px; }
          ::-webkit-scrollbar-thumb:hover { background: rgba(255,255,255,0.28); }
          ytmusic-mealbar-promo-renderer,
          tp-yt-paper-dialog ytm-upsell-dialog-renderer { display: none !important; }
        `;
        (document.head || document.documentElement).appendChild(style);
      }
      injectStyles();

      function getVideo() {
        return document.querySelector('video.video-stream') || document.querySelector('video');
      }

      function getText(selector) {
        const el = document.querySelector(selector);
        return el ? (el.textContent || '').trim() : '';
      }

      function readState() {
        const video = getVideo();
        const ms = (navigator.mediaSession && navigator.mediaSession.metadata) || null;

        let title = (ms && ms.title) ? ms.title : getText('ytmusic-player-bar .title');
        let artist = (ms && ms.artist) ? ms.artist : '';
        let album = (ms && ms.album) ? ms.album : '';

        if (!artist) {
          const byline = document.querySelector('ytmusic-player-bar .byline');
          if (byline) {
            const firstLink = byline.querySelector('a');
            artist = firstLink ? (firstLink.textContent || '').trim() : (byline.textContent || '').split('•')[0].trim();
          }
        }

        let artworkURL = null;
        if (ms && ms.artwork && ms.artwork.length > 0) {
          artworkURL = ms.artwork[ms.artwork.length - 1].src || null;
        }
        if (!artworkURL) {
          const img = document.querySelector('ytmusic-player-bar img.image');
          if (img && img.src) artworkURL = img.src;
        }

        const isPlaying = video ? (!video.paused && !video.ended && video.readyState > 1) : false;
        const currentTime = video && isFinite(video.currentTime) ? video.currentTime : 0;
        const duration = video && isFinite(video.duration) ? video.duration : 0;
        const volume = video && isFinite(video.volume) ? video.volume : 1;
        const isMuted = video ? Boolean(video.muted) : false;

        // Like state
        const likeBtn = document.querySelector('ytmusic-player-bar ytmusic-like-button-renderer #button-shape-like button')
          || document.querySelector('ytmusic-player-bar .like button');
        const isLiked = likeBtn ? likeBtn.getAttribute('aria-pressed') === 'true' : false;

        // Shuffle state
        const barEl = document.querySelector('ytmusic-player-bar');
        const shuffleBtn = document.querySelector('ytmusic-player-bar .shuffle button')
          || document.querySelector('ytmusic-player-bar tp-yt-paper-icon-button.shuffle')
          || document.querySelector('ytmusic-player-bar .shuffle')
          || document.querySelector('ytmusic-player-bar button[aria-label*="Shuffle" i]')
          || document.querySelector('ytmusic-player-bar button[aria-label*="Karıştır" i]');
        const isShuffled = Boolean(
          (barEl && (barEl.hasAttribute('shuffle-active') || barEl.getAttribute('shuffle-mode') === 'ON')) ||
          (shuffleBtn && (
            shuffleBtn.getAttribute('aria-pressed') === 'true' ||
            shuffleBtn.hasAttribute('active') ||
            shuffleBtn.classList.contains('active')
          ))
        );

        // Repeat state
        let repeatMode = 'off';
        const repeatBtn = document.querySelector('ytmusic-player-bar .repeat button')
          || document.querySelector('ytmusic-player-bar .repeat');
        if (repeatBtn) {
          const label = ((repeatBtn.getAttribute('aria-label') || '') + ' ' + (repeatBtn.getAttribute('title') || '')).toLowerCase();
          const bar = document.querySelector('ytmusic-player-bar');
          const attr = bar ? (bar.getAttribute('repeat-mode') || '').toUpperCase() : '';
          if (attr === 'ONE' || label.includes('repeat one') || label.includes('tekrarla (1)')) {
            repeatMode = 'one';
          } else if (attr === 'ALL' || label.includes('repeat all') || label.includes('tümünü tekrarla')) {
            repeatMode = 'all';
          }
        }

        return {
          title: title || '',
          artist: artist || '',
          album: album || '',
          artworkURL: artworkURL,
          isPlaying: isPlaying,
          currentTime: currentTime,
          duration: duration,
          volume: volume,
          isMuted: isMuted,
          isLiked: isLiked,
          isShuffled: isShuffled,
          repeatMode: repeatMode
        };
      }

      let lastSerialized = '';
      function pushState(force) {
        try {
          const state = readState();
          const serialized = JSON.stringify(state);
          if (force || serialized !== lastSerialized) {
            lastSerialized = serialized;
            if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.lumaPlayer) {
              window.webkit.messageHandlers.lumaPlayer.postMessage(state);
            }
          }
        } catch (_) {}
      }

      function attachVideoListeners() {
        const video = getVideo();
        if (!video || video.__lumaBound) return;
        video.__lumaBound = true;
        ['play', 'pause', 'ended', 'loadedmetadata', 'volumechange', 'seeked'].forEach(evt => {
          video.addEventListener(evt, () => pushState(true), { passive: true });
        });
      }

      function bindMediaSessionHandlers() {
        if (!navigator.mediaSession || !navigator.mediaSession.setActionHandler) return;
        const handlers = {
          play: () => window.__luma.play(),
          pause: () => window.__luma.pause(),
          nexttrack: () => window.__luma.next(),
          previoustrack: () => window.__luma.previous(),
          seekto: (details) => {
            if (details && isFinite(details.seekTime)) window.__luma.seek(details.seekTime);
          }
        };
        Object.keys(handlers).forEach((action) => {
          try { navigator.mediaSession.setActionHandler(action, handlers[action]); } catch (_) {}
        });
      }

      setInterval(() => {
        injectStyles();
        attachVideoListeners();
        bindMediaSessionHandlers();
        pushState(false);
      }, 500);

      function clickFirst(selectors) {
        for (const sel of selectors) {
          const el = document.querySelector(sel);
          if (el) { el.click(); return true; }
        }
        return false;
      }

      let lastActionAt = {};
      function canRunDebounced(name, minGapMs) {
        const now = Date.now();
        if (lastActionAt[name] && (now - lastActionAt[name]) < minGapMs) return false;
        lastActionAt[name] = now;
        return true;
      }

      window.__luma = {
        play: function() {
          const v = getVideo();
          if (v && !v.paused && !v.ended) return;
          if (!clickFirst(['ytmusic-player-bar #play-pause-button', '.play-pause-button'])) {
            if (v) v.play();
          }
          setTimeout(() => pushState(true), 30);
          setTimeout(() => pushState(true), 220);
        },
        pause: function() {
          const v = getVideo();
          if (v && v.paused) return;
          if (!clickFirst(['ytmusic-player-bar #play-pause-button', '.play-pause-button'])) {
            if (v) v.pause();
          }
          setTimeout(() => pushState(true), 30);
          setTimeout(() => pushState(true), 220);
        },
        playPause: function() {
          if (!canRunDebounced('playPause', 220)) return;
          if (!clickFirst(['ytmusic-player-bar #play-pause-button', '.play-pause-button'])) {
            const v = getVideo();
            if (v) { v.paused ? v.play() : v.pause(); }
          }
          setTimeout(() => pushState(true), 30);
          setTimeout(() => pushState(true), 220);
        },
        next: function() {
          if (!canRunDebounced('next', 280)) return;
          clickFirst(['ytmusic-player-bar .next-button', '.next-button']);
          setTimeout(() => pushState(true), 60);
          setTimeout(() => pushState(true), 320);
        },
        previous: function() {
          if (!canRunDebounced('previous', 280)) return;
          clickFirst(['ytmusic-player-bar .previous-button', '.previous-button']);
          setTimeout(() => pushState(true), 60);
          setTimeout(() => pushState(true), 320);
        },
        seek: function(seconds) {
          const v = getVideo();
          if (v && isFinite(seconds)) {
            v.currentTime = Math.max(0, Math.min(seconds, v.duration || seconds));
            pushState(true);
          }
        },
        setVolume: function(val) {
          const v = getVideo();
          if (v && isFinite(val)) {
            const clamped = Math.max(0, Math.min(1, val));
            v.volume = clamped;
            v.muted = clamped === 0;
            pushState(true);
          }
        },
        toggleMute: function() {
          const v = getVideo();
          if (v) {
            v.muted = !v.muted;
            pushState(true);
          }
        },
        toggleLike: function() {
          clickFirst([
            'ytmusic-player-bar ytmusic-like-button-renderer #button-shape-like button',
            'ytmusic-player-bar .like button',
            'ytmusic-player-bar .like'
          ]);
          setTimeout(() => pushState(true), 35);
          setTimeout(() => pushState(true), 240);
        },
        toggleShuffle: function() {
          clickFirst([
            'ytmusic-player-bar .shuffle button',
            'ytmusic-player-bar tp-yt-paper-icon-button.shuffle',
            'ytmusic-player-bar .shuffle',
            'ytmusic-player-bar button[aria-label*="Shuffle" i]',
            'ytmusic-player-bar button[aria-label*="Karıştır" i]'
          ]);
          setTimeout(() => pushState(true), 35);
          setTimeout(() => pushState(true), 240);
        },
        cycleRepeat: function() {
          clickFirst(['ytmusic-player-bar .repeat button', 'ytmusic-player-bar .repeat']);
          setTimeout(() => pushState(true), 35);
          setTimeout(() => pushState(true), 240);
        },
        focusSearch: function() {
          const input = document.querySelector('ytmusic-search-box input');
          if (input) {
            input.click();
            input.focus();
          } else {
            clickFirst(['ytmusic-search-box .search-icon', 'ytmusic-search-box']);
          }
        },
        goHome: function() {
          if (window.location.href.indexOf('music.youtube.com') === -1) {
            window.location.href = 'https://music.youtube.com';
          } else {
            clickFirst(['ytmusic-nav-bar a.ytmusic-logo', 'a[href="/"]']);
          }
        }
      };

      pushState(true);
    })();
    """#
}

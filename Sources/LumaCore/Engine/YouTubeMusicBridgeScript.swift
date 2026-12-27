import Foundation

/// JavaScript bridge injected into `music.youtube.com` to observe live metadata/playback state
/// and execute native player commands with minimal overhead.
public enum YouTubeMusicBridgeScript {
    public static let messageHandlerName = "lumaPlayer"

    /// Injected at document start before YouTube Music initializes its MediaSession.
    /// Suppresses `seekforward` / `seekbackward` handlers so macOS Control Center always displays
    /// Track Skip (Previous / Next) controls instead of 10-second podcast seek buttons.
    public static let documentStartSource: String = #"""
    (function() {
      if (window.__lumaEarlyInstalled) return;
      window.__lumaEarlyInstalled = true;

      if (typeof MediaSession !== 'undefined' && MediaSession.prototype && MediaSession.prototype.setActionHandler) {
        const originalSetActionHandler = MediaSession.prototype.setActionHandler;
        window.__lumaOriginalSetActionHandler = originalSetActionHandler;

        MediaSession.prototype.setActionHandler = function(action, handler) {
          if (action === 'seekforward' || action === 'seekbackward') {
            return originalSetActionHandler.call(this, action, null);
          }
          if (!window.__lumaSettingMediaSession && window.__luma && (
            action === 'play' ||
            action === 'pause' ||
            action === 'nexttrack' ||
            action === 'previoustrack'
          )) {
            return;
          }
          return originalSetActionHandler.call(this, action, handler);
        };
      }
    })();
    """#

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
          :root { color-scheme: dark !important; }
          ::-webkit-scrollbar { width: 6px; height: 0px; }
          ::-webkit-scrollbar-track { background: transparent !important; }
          ::-webkit-scrollbar-corner { background: transparent !important; }
          ::-webkit-scrollbar-thumb { background: rgba(255,255,255,0.18); border-radius: 3px; }
          ::-webkit-scrollbar-thumb:hover { background: rgba(255,255,255,0.32); }
          ytmusic-carousel #items::-webkit-scrollbar,
          ytmusic-carousel-shelf-renderer #items::-webkit-scrollbar,
          ytmusic-chip-cloud-renderer #chips::-webkit-scrollbar,
          #items.ytmusic-carousel::-webkit-scrollbar {
            display: none !important;
            width: 0 !important;
            height: 0 !important;
          }
          ytmusic-carousel #items,
          ytmusic-carousel-shelf-renderer #items,
          ytmusic-chip-cloud-renderer #chips {
            scrollbar-width: none !important;
          }
          ytmusic-mealbar-promo-renderer,
          tp-yt-paper-dialog ytm-upsell-dialog-renderer { display: none !important; }
        `;
        (document.head || document.documentElement).appendChild(style);
      }
      injectStyles();

      function getVideo() {
        return document.querySelector('video.video-stream') || document.querySelector('video');
      }

      function getMoviePlayer() {
        return document.getElementById('movie_player') || document.querySelector('#movie_player');
      }

      // Track user-chosen volume so YouTube Music never resets it to 100% on visibilitychange or track load.
      let desiredVolume = null;
      let desiredMuted = null;

      function applyVolumeToPlayer(fraction, muted) {
        const clamped = Math.max(0, Math.min(1, fraction));
        const pct = Math.round(clamped * 100);
        const player = getMoviePlayer();
        const v = getVideo();

        if (player) {
          if (typeof player.setVolume === 'function') {
            try { player.setVolume(pct); } catch (_) {}
          }
          if (muted || pct === 0) {
            if (typeof player.mute === 'function') {
              try { player.mute(); } catch (_) {}
            }
          } else {
            if (typeof player.unMute === 'function') {
              try { player.unMute(); } catch (_) {}
            }
          }
        }

        // Keep YouTube Music's own Browse-mode sliders synchronized
        document.querySelectorAll('ytmusic-player-bar #volume-slider, ytmusic-player-bar #expand-volume-slider').forEach((slider) => {
          try {
            if (Number(slider.value) !== pct) {
              slider.value = pct;
              slider.dispatchEvent(new Event('change', { bubbles: true }));
            }
          } catch (_) {}
        });

        if (v) {
          // Only override raw video.volume if movie_player API isn't present or drifted far off
          if (!player || typeof player.setVolume !== 'function') {
            v.volume = clamped;
          }
          v.muted = Boolean(muted || pct === 0);
        }
      }

      function enforceDesiredVolume() {
        if (desiredVolume === null) return;
        const player = getMoviePlayer();
        const v = getVideo();
        const pct = Math.round(desiredVolume * 100);

        if (player && typeof player.getVolume === 'function') {
          const currentPct = Number(player.getVolume());
          const currentMuted = typeof player.isMuted === 'function' ? Boolean(player.isMuted()) : false;
          if (Math.abs(currentPct - pct) > 2 || (desiredMuted !== null && currentMuted !== desiredMuted)) {
            applyVolumeToPlayer(desiredVolume, desiredMuted === true);
          }
        } else if (v) {
          if (Math.abs(v.volume - desiredVolume) > 0.02 || (desiredMuted !== null && v.muted !== desiredMuted)) {
            v.volume = desiredVolume;
            if (desiredMuted !== null) v.muted = desiredMuted;
          }
        }
      }

      function bindBrowseVolumeSliders() {
        document.querySelectorAll('ytmusic-player-bar #volume-slider, ytmusic-player-bar #expand-volume-slider').forEach((slider) => {
          if (slider.__lumaVolBound) return;
          slider.__lumaVolBound = true;
          const syncFromBrowse = () => {
            const val = Number(slider.value);
            if (isFinite(val)) {
              desiredVolume = Math.max(0, Math.min(1, val / 100));
              desiredMuted = desiredVolume === 0;
              pushState(true);
            }
          };
          slider.addEventListener('immediate-value-changed', syncFromBrowse, { passive: true });
          slider.addEventListener('change', syncFromBrowse, { passive: true });
        });

        document.querySelectorAll('ytmusic-player-bar .volume').forEach((muteBtn) => {
          if (muteBtn.__lumaMuteBound) return;
          muteBtn.__lumaMuteBound = true;
          muteBtn.addEventListener('click', () => {
            setTimeout(() => {
              const player = getMoviePlayer();
              const v = getVideo();
              desiredMuted = (player && typeof player.isMuted === 'function')
                ? Boolean(player.isMuted())
                : (v ? Boolean(v.muted) : false);
              pushState(true);
            }, 60);
          }, { passive: true });
        });
      }

      document.addEventListener('visibilitychange', () => {
        setTimeout(enforceDesiredVolume, 40);
        setTimeout(enforceDesiredVolume, 250);
      });
      window.addEventListener('blur', () => {
        setTimeout(enforceDesiredVolume, 40);
      });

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

        const player = getMoviePlayer();
        let volume = video && isFinite(video.volume) ? video.volume : 1;
        let isMuted = video ? Boolean(video.muted) : false;
        if (player && typeof player.getVolume === 'function') {
          const pVol = Number(player.getVolume());
          if (isFinite(pVol)) volume = Math.max(0, Math.min(1, pVol / 100));
        }
        if (player && typeof player.isMuted === 'function') {
          isMuted = Boolean(player.isMuted());
        }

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
          video.addEventListener(evt, () => {
            if (evt === 'play' || evt === 'loadedmetadata' || evt === 'volumechange') {
              enforceDesiredVolume();
            }
            pushState(true);
          }, { passive: true });
        });
      }

      function bindMediaSessionHandlers() {
        if (!navigator.mediaSession || !navigator.mediaSession.setActionHandler) return;
        const setHandler = window.__lumaOriginalSetActionHandler
          ? (action, fn) => window.__lumaOriginalSetActionHandler.call(navigator.mediaSession, action, fn)
          : (action, fn) => navigator.mediaSession.setActionHandler(action, fn);

        const handlers = {
          play: () => window.__luma.play(),
          pause: () => window.__luma.pause(),
          nexttrack: () => window.__luma.next(),
          previoustrack: () => window.__luma.previous(),
          seekto: (details) => {
            if (details && isFinite(details.seekTime)) window.__luma.seek(details.seekTime);
          },
          seekforward: null,
          seekbackward: null
        };
        window.__lumaSettingMediaSession = true;
        try {
          Object.keys(handlers).forEach((action) => {
            try { setHandler(action, handlers[action]); } catch (_) {}
          });
        } finally {
          window.__lumaSettingMediaSession = false;
        }
      }

      setInterval(() => {
        injectStyles();
        attachVideoListeners();
        bindBrowseVolumeSliders();
        bindMediaSessionHandlers();
        enforceDesiredVolume();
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
          if (!isFinite(val)) return;
          const clamped = Math.max(0, Math.min(1, val));
          desiredVolume = clamped;
          desiredMuted = clamped === 0;
          applyVolumeToPlayer(clamped, desiredMuted);
          pushState(true);
        },
        toggleMute: function() {
          const player = getMoviePlayer();
          const v = getVideo();
          const currentlyMuted = (player && typeof player.isMuted === 'function')
            ? Boolean(player.isMuted())
            : (v ? Boolean(v.muted) : false);
          const nextMuted = !currentlyMuted;
          desiredMuted = nextMuted;
          if (desiredVolume === null) {
            const pVol = (player && typeof player.getVolume === 'function') ? Number(player.getVolume()) / 100 : (v ? v.volume : 1);
            desiredVolume = isFinite(pVol) ? Math.max(0, Math.min(1, pVol)) : 1;
          }
          if (player) {
            if (nextMuted && typeof player.mute === 'function') {
              try { player.mute(); } catch (_) {}
            } else if (!nextMuted && typeof player.unMute === 'function') {
              try { player.unMute(); } catch (_) {}
              if (desiredVolume > 0 && typeof player.setVolume === 'function') {
                try { player.setVolume(Math.round(desiredVolume * 100)); } catch (_) {}
              }
            }
          }
          if (v) {
            v.muted = nextMuted;
          }
          pushState(true);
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

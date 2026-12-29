(function () {
  const SW_URL = '/isp-app/isp_push_sw.js';
  const SW_SCOPE = '/isp-app/isp-push/';

  function detectIos() {
    const ua = navigator.userAgent || '';
    if (/iPad|iPhone|iPod/.test(ua)) return true;
    return navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1;
  }

  function detectStandalone() {
    if (window.matchMedia && window.matchMedia('(display-mode: standalone)').matches) {
      return true;
    }
    return window.navigator.standalone === true;
  }

  function isSupported() {
    return (
      typeof window !== 'undefined' &&
      'serviceWorker' in navigator &&
      'PushManager' in window &&
      'Notification' in window
    );
  }

  function urlBase64ToUint8Array(base64String) {
    const padding = '='.repeat((4 - (base64String.length % 4)) % 4);
    const base64 = (base64String + padding).replace(/-/g, '+').replace(/_/g, '/');
    const rawData = window.atob(base64);
    const outputArray = new Uint8Array(rawData.length);
    for (let i = 0; i < rawData.length; ++i) {
      outputArray[i] = rawData.charCodeAt(i);
    }
    return outputArray;
  }

  async function waitForActive(reg) {
    if (reg.active) return reg;
    const sw = reg.installing || reg.waiting;
    if (!sw) return reg;
    await new Promise((resolve) => {
      const done = () => resolve();
      sw.addEventListener('statechange', () => {
        if (sw.state === 'activated' || sw.state === 'redundant') done();
      });
      setTimeout(done, 4000);
    });
    return reg;
  }

  window.ispWebPush = {
    async getStatus() {
      const isIos = detectIos();
      const isStandalone = detectStandalone();
      const supported = isSupported();
      const permission = supported ? Notification.permission : 'default';
      let subscribed = false;
      let endpoint = null;

      if (supported) {
        try {
          const reg = await navigator.serviceWorker.getRegistration(SW_SCOPE);
          if (reg) {
            const sub = await reg.pushManager.getSubscription();
            if (sub) {
              subscribed = true;
              endpoint = sub.endpoint || null;
            }
          }
        } catch (_) {}
      }

      return JSON.stringify({
        supported,
        isIos,
        isStandalone,
        permission,
        subscribed,
        endpoint,
      });
    },

    async subscribe(vapidPublicKey) {
      const isIos = detectIos();
      const isStandalone = detectStandalone();
      if (isIos && !isStandalone) {
        return JSON.stringify({ error: 'ios_needs_homescreen' });
      }
      if (!isSupported()) {
        return JSON.stringify({ error: 'unsupported' });
      }
      if (!vapidPublicKey) {
        return JSON.stringify({ error: 'missing_key' });
      }

      try {
        const perm = await Notification.requestPermission();
        if (perm !== 'granted') {
          return JSON.stringify({ error: 'denied' });
        }

        const reg = await navigator.serviceWorker.register(SW_URL, { scope: SW_SCOPE });
        await waitForActive(reg);

        let sub = await reg.pushManager.getSubscription();
        if (!sub) {
          sub = await reg.pushManager.subscribe({
            userVisibleOnly: true,
            applicationServerKey: urlBase64ToUint8Array(vapidPublicKey),
          });
        }
        const json = sub.toJSON();
        return JSON.stringify({
          endpoint: json.endpoint,
          p256dh: json.keys && json.keys.p256dh,
          auth: json.keys && json.keys.auth,
        });
      } catch (err) {
        return JSON.stringify({
          error: (err && err.message) ? String(err.message) : 'subscribe_failed',
        });
      }
    },

    async unsubscribe() {
      if (!isSupported()) {
        return JSON.stringify({ endpoint: null });
      }
      try {
        const reg = await navigator.serviceWorker.getRegistration(SW_SCOPE);
        if (!reg) return JSON.stringify({ endpoint: null });
        const sub = await reg.pushManager.getSubscription();
        if (!sub) return JSON.stringify({ endpoint: null });
        const endpoint = sub.endpoint || null;
        await sub.unsubscribe();
        return JSON.stringify({ endpoint });
      } catch (_) {
        return JSON.stringify({ endpoint: null });
      }
    },
  };
})();

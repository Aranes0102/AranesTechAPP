'use strict';

const crypto = require('crypto');

const ALLOWED_ROLES = new Set(['super-admin', 'admin', 'staff']);
const PIN_GPS_PRIVILEGES = ['taskmap', 'schedule', 'harvest'];
const TOKEN_TTL_MS = 90 * 24 * 60 * 60 * 1000;
const STALE_GPS_MS = 5 * 60 * 1000;
const EXPIRE_GPS_MS = 30 * 60 * 1000;
const GPS_PERSIST_INTERVAL_MS = 60 * 1000;
const MAX_ROUTE_POINTS = 120;
const KV_REVOCATIONS_KEY = 'isp-app-revocations';
const KV_GPS_KEY = 'isp-staff-gps';
const KV_NETMAP_KEY = 'netmap-nodes';
const GOOGLE_HANDOFF_TTL_MS = 5 * 60 * 1000;
const GOOGLE_EXCHANGE_TTL_MS = 3 * 60 * 1000;
const MAX_REVOKED_JTIS = 500;
const PUBLIC_ISP_APP_PATHS = new Set([
  '/api/isp-app/login',
  '/api/isp-app/google/config',
  '/api/isp-app/google/init',
  '/api/isp-app/google/poll',
  '/api/isp-app/google/exchange',
]);

function toBase64Url(input) {
  return Buffer.from(input)
    .toString('base64')
    .replace(/\+/g, '-')
    .replace(/\//g, '_')
    .replace(/=+$/g, '');
}

function fromBase64Url(str) {
  const normalized = String(str || '').replace(/-/g, '+').replace(/_/g, '/');
  const pad = normalized.length % 4;
  return Buffer.from(pad ? normalized + '='.repeat(4 - pad) : normalized, 'base64');
}

function passwordFingerprint(passwordHash) {
  return crypto
    .createHash('sha256')
    .update(String(passwordHash || ''))
    .digest('hex')
    .slice(0, 16);
}

function sanitizeUser(u) {
  return {
    id: u.id || u.username,
    username: u.username,
    fullName: u.fullName || '',
    role: u.role,
    owner: u.owner || null,
    staffRole: u.staffRole || '',
    privileges: Array.isArray(u.privileges) ? u.privileges.slice() : [],
    routerPrivileges: Array.isArray(u.routerPrivileges) ? u.routerPrivileges.slice() : [],
  };
}

function hasAnyPrivilege(user, keys) {
  if (!user) return false;
  if (user.role === 'admin' || user.role === 'super-admin') return true;
  if (user.role !== 'staff') return false;
  const privs = Array.isArray(user.privileges) ? user.privileges : [];
  return keys.some((k) => privs.includes(k));
}

function parseStrictCoord(raw) {
  const trimmed = String(raw ?? '').trim();
  if (!trimmed) return { ok: true, value: '' };
  if (trimmed.length > 64) return { ok: false, error: 'Invalid na Map Coordinate.' };
  const m = trimmed.match(/^(-?\d{1,3}(?:\.\d+)?)\s*,\s*(-?\d{1,3}(?:\.\d+)?)$/);
  if (!m) {
    return {
      ok: false,
      error: 'Ang Map Coordinate ay dapat "latitude,longitude" (hal. 13.659455,123.49889).',
    };
  }
  const lat = Number(m[1]);
  const lng = Number(m[2]);
  if (!Number.isFinite(lat) || !Number.isFinite(lng) || lat < -90 || lat > 90 || lng < -180 || lng > 180) {
    return { ok: false, error: 'Wala sa tamang range ang latitude/longitude.' };
  }
  return { ok: true, value: `${lat},${lng}` };
}

function sanitizeRoutePoints(raw) {
  if (!Array.isArray(raw)) return [];
  const out = [];
  const step = raw.length > MAX_ROUTE_POINTS ? raw.length / MAX_ROUTE_POINTS : 1;
  for (let i = 0; i < MAX_ROUTE_POINTS; i += 1) {
    const idx = Math.floor(i * step);
    if (idx >= raw.length) break;
    const pt = raw[idx];
    if (!Array.isArray(pt) || pt.length < 2) continue;
    const lat = Number(pt[0]);
    const lng = Number(pt[1]);
    if (!Number.isFinite(lat) || !Number.isFinite(lng)) continue;
    if (lat < -90 || lat > 90 || lng < -180 || lng > 180) continue;
    out.push([Number(lat.toFixed(6)), Number(lng.toFixed(6))]);
  }
  if (raw.length > 1) {
    const last = raw[raw.length - 1];
    if (Array.isArray(last) && last.length >= 2) {
      const lat = Number(last[0]);
      const lng = Number(last[1]);
      if (Number.isFinite(lat) && Number.isFinite(lng) && lat >= -90 && lat <= 90 && lng >= -180 && lng <= 180) {
        const rounded = [Number(lat.toFixed(6)), Number(lng.toFixed(6))];
        const prev = out[out.length - 1];
        if (!prev || prev[0] !== rounded[0] || prev[1] !== rounded[1]) {
          if (out.length >= MAX_ROUTE_POINTS) out[out.length - 1] = rounded;
          else out.push(rounded);
        }
      }
    }
  }
  return out;
}

function isFiniteCoord(lat, lng) {
  const nLat = Number(lat);
  const nLng = Number(lng);
  return (
    Number.isFinite(nLat) &&
    Number.isFinite(nLng) &&
    nLat >= -90 &&
    nLat <= 90 &&
    nLng >= -180 &&
    nLng <= 180
  );
}

function withTimeout(promise, ms) {
  return new Promise((resolve, reject) => {
    let settled = false;
    const timer = setTimeout(() => {
      if (settled) return;
      settled = true;
      reject(new Error('timeout'));
    }, ms);
    Promise.resolve(promise).then(
      (val) => {
        if (settled) return;
        settled = true;
        clearTimeout(timer);
        resolve(val);
      },
      (err) => {
        if (settled) return;
        settled = true;
        clearTimeout(timer);
        reject(err);
      }
    );
  });
}

function parseMikrotikDurationMs(raw) {
  const s = String(raw || '').trim();
  if (!s) return null;
  const msMatch = s.match(/^(\d+(?:\.\d+)?)ms$/i);
  if (msMatch) return Math.round(Number(msMatch[1]));
  const usMatch = s.match(/^(\d+(?:\.\d+)?)us$/i);
  if (usMatch) return Math.round(Number(usMatch[1]) / 1000);
  const secMatch = s.match(/^(\d+(?:\.\d+)?)s$/i);
  if (secMatch) return Math.round(Number(secMatch[1]) * 1000);
  // RouterOS format e.g. "00:00:00.024" or "24ms500us"
  const combo = s.match(/^(?:(\d+)ms)?(?:(\d+)us)?$/i);
  if (combo && (combo[1] || combo[2])) {
    return Math.round(Number(combo[1] || 0) + Number(combo[2] || 0) / 1000);
  }
  const hms = s.match(/^(?:(\d+):)?(\d+):(\d+(?:\.\d+)?)$/);
  if (hms) {
    const h = Number(hms[1] || 0);
    const m = Number(hms[2] || 0);
    const sec = Number(hms[3] || 0);
    return Math.round((h * 3600 + m * 60 + sec) * 1000);
  }
  const num = Number(s);
  return Number.isFinite(num) ? Math.round(num) : null;
}

function parseMikrotikPing(res) {
  if (!res || !res.success) {
    return {
      ok: false,
      sent: 0,
      received: 0,
      lossPct: 100,
      avgMs: null,
      error: String((res && res.error) || 'Ping failed'),
    };
  }
  const rows = Array.isArray(res.data) ? res.data : [];
  if (!rows.length) {
    return { ok: false, sent: 0, received: 0, lossPct: 100, avgMs: null, error: 'No reply' };
  }
  const last = rows[rows.length - 1] || {};
  const sent = Number(last.sent) || rows.length;
  const received = last.received !== undefined
    ? Number(last.received) || 0
    : rows.filter((r) => r && r.time && !/timeout/i.test(String(r.status || ''))).length;
  const lossPct = last['packet-loss'] !== undefined
    ? Number(last['packet-loss'])
    : (sent > 0 ? Math.round(((sent - received) / sent) * 100) : 100);
  let avgMs = parseMikrotikDurationMs(last['avg-rtt']);
  if (avgMs === null) {
    const samples = rows
      .map((r) => parseMikrotikDurationMs(r && r.time))
      .filter((v) => v !== null);
    if (samples.length) {
      avgMs = Math.round(samples.reduce((a, b) => a + b, 0) / samples.length);
    }
  }
  return {
    ok: received > 0,
    sent,
    received,
    lossPct: Number.isFinite(lossPct) ? Math.max(0, Math.min(100, lossPct)) : 100,
    avgMs,
    error: received > 0 ? '' : 'Request timeout',
  };
}

function deriveSubnet24(ip) {
  const s = String(ip || '').trim();
  const m = s.match(/^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/);
  if (!m) return '';
  const nums = [Number(m[1]), Number(m[2]), Number(m[3]), Number(m[4])];
  if (nums.some((n) => n < 0 || n > 255)) return '';
  return `${nums[0]}.${nums[1]}.${nums[2]}.0/24`;
}

function buildDiagnoseVerdict({ router, wan, vendoPing, nodemcu, hosts, hasVendo }) {
  if (!router || !router.online) {
    return {
      severity: 'critical',
      derivedStatus: 'router_down',
      verdict: 'Hindi maabot ang Router (offline o walang internet ang main router).',
    };
  }
  if (wan && wan.checked && !wan.ok) {
    return {
      severity: 'critical',
      derivedStatus: 'no_internet',
      verdict: 'Online ang Router pero WALANG INTERNET (ISP/WAN down).',
    };
  }
  if (hasVendo && (!nodemcu || !nodemcu.alive)) {
    const hostCount = (hosts && hosts.hostCount) || 0;
    const activeCount = (hosts && hosts.activeCount) || 0;
    if (activeCount > 0 || hostCount > 0) {
      return {
        severity: 'warn',
        derivedStatus: 'warning',
        verdict: `Gumagana ang linya/antenna (may ${hostCount} hosts, ${activeCount} active) — Vendo / NodeMCU lang ang problema.`,
      };
    }
    if (vendoPing && vendoPing.checked && vendoPing.ok) {
      const msTxt = vendoPing.avgMs !== null ? ` (${vendoPing.avgMs}ms)` : '';
      return {
        severity: 'warn',
        derivedStatus: 'warning',
        verdict: `Na-ping ang Vendo${msTxt} pero hindi sumasagot ang NodeMCU — subukang i-restart.`,
      };
    }
    return {
      severity: 'critical',
      derivedStatus: 'offline',
      verdict: 'Walang sagot ang Vendo at walang hosts sa linya — posibleng putol ang cable, patay ang switch/antenna, o brownout.',
    };
  }
  const cpuLoad = router.cpuLoad !== null && router.cpuLoad !== undefined ? router.cpuLoad : 0;
  const latencyMs = router.latencyMs !== null && router.latencyMs !== undefined ? router.latencyMs : 0;
  const wanLoss = (wan && wan.checked) ? (wan.lossPct || 0) : 0;
  if (cpuLoad >= 85 || latencyMs >= 1500 || wanLoss >= 34) {
    return {
      severity: 'warn',
      derivedStatus: 'warning',
      verdict: `Online pero mahina/mabagal ang Router (CPU ${cpuLoad}%, ${latencyMs}ms, WAN loss ${wanLoss}%).`,
    };
  }
  return {
    severity: 'ok',
    derivedStatus: 'online',
    verdict: hasVendo ? 'OK ang Router, Internet, at Vendo.' : 'OK ang Router at Internet.',
  };
}

function getOwnerNetmapNodes(netmapAll, owner) {
  if (!netmapAll || !owner) return [];
  const raw = netmapAll[owner];
  if (Array.isArray(raw)) return raw;
  return (raw && Array.isArray(raw.nodes)) ? raw.nodes : [];
}

function findNetmapNodeForCustomer(nodes, customer, { allowPiso = true } = {}) {
  if (!Array.isArray(nodes) || !customer) return null;
  const linkRef = String(customer.linkRef || '').trim();
  if (!linkRef) return null;
  const routerId = String(customer.routerId || '').trim();
  const valid = nodes.filter((n) => n && isFiniteCoord(n.lat, n.lng));

  if (customer.customerType === 'vendo') {
    return (
      valid.find((n) => n.type !== 'piso' && String(n.routerId || '').trim() === routerId && String(n.vendoDeviceId || '').trim() === linkRef) ||
      valid.find((n) => n.type !== 'piso' && String(n.vendoDeviceId || '').trim() === linkRef) ||
      (allowPiso ? valid.find((n) => String(n.routerId || '').trim() === routerId && String(n.vendoDeviceId || '').trim() === linkRef) : null) ||
      (allowPiso ? valid.find((n) => String(n.vendoDeviceId || '').trim() === linkRef) : null) ||
      null
    );
  }

  if (customer.customerType === 'pppoe') {
    return (
      valid.find((n) => n.type === 'pppoe' && String(n.routerId || '').trim() === routerId && String(n.pppoeName || '').trim() === linkRef) ||
      valid.find((n) => n.type === 'pppoe' && String(n.pppoeName || '').trim() === linkRef) ||
      null
    );
  }

  return null;
}

function createIspAppSupport(opts) {
  const {
    tokenSecret,
    bcrypt,
    dbStore,
    loadUsers,
    saveUsers,
    staffPayBook,
    staffPaySave,
    currentUser,
    routerListOwner,
    routerAllowed,
    ownedRouterEntry,
    ownedRouterConfig,
    runInRouter,
    apiCall,
    juanfiRouterFetch,
    loadJuanfiStore,
    loadJuanfiOffline,
    saveJuanfiOffline,
    ipInBlock,
    vendoOfflineMinutes = 30,
    routerIdForEntry,
    isValidCoord,
    getStaffTabs,
    pushService = null,
    soaService = null,
    googleAuth = null,
    hanapinSaGoogle = null,
    now = () => Date.now(),
  } = opts;

  if (!tokenSecret) throw new Error('createIspAppSupport requires tokenSecret');

  const secretKey = String(tokenSecret);
  let gpsStore = null;
  let lastPersistAt = 0;
  const googleHandoffs = new Map();
  const googleExchangeCodes = new Map();

  function pruneGoogleMaps() {
    const ts = now();
    for (const [k, v] of googleHandoffs) {
      if (!v || ts >= v.expiresAt) googleHandoffs.delete(k);
    }
    for (const [k, v] of googleExchangeCodes) {
      if (!v || ts >= v.expiresAt) googleExchangeCodes.delete(k);
    }
  }

  function isGoogleReady() {
    return !!(googleAuth && typeof googleAuth.googleReady === 'function' && googleAuth.googleReady());
  }

  function validateGoogleIspUser(googleProfile) {
    if (!googleProfile || !googleProfile.sub || !googleProfile.email) {
      return { ok: false, error: 'Kulang ang impormasyon galing sa Google.' };
    }
    const users = loadUsers();
    let u = null;
    if (typeof hanapinSaGoogle === 'function') {
      u = hanapinSaGoogle(users, googleProfile);
    } else {
      const subStr = String(googleProfile.sub);
      const emailLower = String(googleProfile.email).toLowerCase();
      u =
        users.find((x) => x && x.role !== 'customer' && x.role !== 'suki' && x.googleSub && String(x.googleSub) === subStr) ||
        users.find((x) => x && x.role !== 'customer' && x.role !== 'suki' && x.email && String(x.email).toLowerCase() === emailLower) ||
        null;
    }
    if (!u) {
      return {
        ok: false,
        error: 'Walang Admin/Staff account na nakatali sa Google na ito. Mag-login muna gamit ang username at password o i-link ang email sa Dashboard.',
      };
    }
    if (!ALLOWED_ROLES.has(u.role)) {
      return {
        ok: false,
        error: 'Para sa Admin at Staff lang ang AranesTech ISP app.',
      };
    }
    if (u.status === 'pending') {
      return {
        ok: false,
        error: 'Naka-pending pa ang account mo — hintayin ang approval ng admin.',
      };
    }
    if (u.status === 'disabled') {
      return {
        ok: false,
        error: 'Na-disable ang account mo. Makipag-ugnayan sa admin.',
      };
    }
    if (!u.googleSub && googleProfile.sub) {
      u.googleSub = String(googleProfile.sub);
      if (typeof saveUsers === 'function') saveUsers(users);
    }
    return { ok: true, user: u };
  }

  function completeGoogleCallback({ handoffId = '', googleProfile }) {
    pruneGoogleMaps();
    const res = validateGoogleIspUser(googleProfile);
    const cleanHandoff = String(handoffId || '').trim();
    const entry = cleanHandoff ? googleHandoffs.get(cleanHandoff) : null;
    if (!res.ok) {
      if (entry) {
        entry.status = 'error';
        entry.error = res.error;
      }
      return { ok: false, code: '', error: res.error };
    }
    const code = crypto.randomBytes(24).toString('hex');
    googleExchangeCodes.set(code, {
      username: res.user.username,
      expiresAt: now() + GOOGLE_EXCHANGE_TTL_MS,
    });
    if (entry) {
      entry.status = 'ready';
      entry.code = code;
      entry.error = '';
    }
    return { ok: true, code, error: '' };
  }

  function failGoogleHandoff(handoffId, errorMessage) {
    pruneGoogleMaps();
    const cleanHandoff = String(handoffId || '').trim();
    const entry = cleanHandoff ? googleHandoffs.get(cleanHandoff) : null;
    if (entry) {
      entry.status = 'error';
      entry.error = String(errorMessage || 'Nabigo ang pag-sign in sa Google.');
    }
  }

  function loadRevocations() {
    const raw = dbStore.loadJSON(KV_REVOCATIONS_KEY, {});
    return raw && typeof raw === 'object' ? raw : {};
  }

  function saveRevocations(map) {
    dbStore.saveJSON(KV_REVOCATIONS_KEY, map);
  }

  function ensureGpsStore() {
    if (gpsStore !== null) return gpsStore;
    const raw = dbStore.loadJSON(KV_GPS_KEY, {});
    gpsStore = raw && typeof raw === 'object' ? raw : {};
    return gpsStore;
  }

  function persistGpsStore(force = false) {
    const ts = now();
    if (!force && ts - lastPersistAt < GPS_PERSIST_INTERVAL_MS) return;
    dbStore.saveJSON(KV_GPS_KEY, ensureGpsStore());
    lastPersistAt = ts;
  }

  function signToken(payloadObj) {
    const payload = toBase64Url(JSON.stringify(payloadObj));
    const sig = toBase64Url(
      crypto.createHmac('sha256', secretKey).update(payload).digest()
    );
    return `${payload}.${sig}`;
  }

  function verifyToken(token) {
    if (typeof token !== 'string') return null;
    const parts = token.split('.');
    if (parts.length !== 2) return null;
    const [payload, sig] = parts;
    const expected = crypto.createHmac('sha256', secretKey).update(payload).digest();
    let provided;
    try {
      provided = fromBase64Url(sig);
    } catch (_e) {
      return null;
    }
    if (provided.length !== expected.length) return null;
    if (!crypto.timingSafeEqual(provided, expected)) return null;
    let data;
    try {
      data = JSON.parse(fromBase64Url(payload).toString('utf8'));
    } catch (_e) {
      return null;
    }
    if (!data || data.typ !== 'isp-app' || typeof data.u !== 'string') return null;
    if (data.perm !== true) {
      if (!Number.isFinite(Number(data.exp)) || Number(data.exp) <= now()) return null;
    }
    if (!Number.isFinite(Number(data.iat))) return null;
    return data;
  }

  function issueTokenForUser(u) {
    const iat = now();
    return signToken({
      typ: 'isp-app',
      u: u.username,
      pf: passwordFingerprint(u.passwordHash),
      jti: crypto.randomBytes(12).toString('hex'),
      perm: true,
      iat,
    });
  }

  function authMiddleware(req, res, next) {
    const authHeader = String((req.headers && req.headers.authorization) || '');
    if (authHeader.startsWith('Bearer ')) {
      const token = authHeader.slice(7).trim();
      const claims = verifyToken(token);
      if (claims) {
        const users = loadUsers();
        const u = users.find((x) => x.username === claims.u);
        const revocations = loadRevocations();
        const revokedBefore = Number(revocations[claims.u] || 0);
        const revokedJtis = revocations.__jti && typeof revocations.__jti === 'object' ? revocations.__jti : null;
        const jtiRevoked = !!(claims.jti && revokedJtis && revokedJtis[claims.jti]);
        const validUser =
          u &&
          ALLOWED_ROLES.has(u.role) &&
          u.status !== 'pending' &&
          u.status !== 'disabled' &&
          passwordFingerprint(u.passwordHash) === claims.pf &&
          Number(claims.iat) > revokedBefore &&
          !jtiRevoked;
        if (validUser) {
          req.ispAppUser = {
            username: u.username,
            role: u.role,
            owner: u.owner || null,
            fullName: u.fullName || '',
            staffRole: u.staffRole || '',
            privileges: Array.isArray(u.privileges) ? u.privileges.slice() : [],
            routerPrivileges: Array.isArray(u.routerPrivileges) ? u.routerPrivileges.slice() : [],
          };
          req.ispAppToken = token;
          req.ispAppClaims = claims;
        }
      } else if (String(req.path || '').startsWith('/api/isp-app/') && !PUBLIC_ISP_APP_PATHS.has(req.path)) {
        return res.status(401).json({ success: false, error: 'Invalid o expired na session token.' });
      }
    }

    // 2A split permission guard: when called via ISP App Bearer token,
    // staff MUST have the 'harvest' privilege to submit a harvest log.
    if (
      req.ispAppUser &&
      req.ispAppUser.role === 'staff' &&
      req.method === 'POST' &&
      /^\/api\/customers\/[^/]+\/harvest\/?$/.test(String(req.path || '')) &&
      !hasAnyPrivilege(req.ispAppUser, ['harvest'])
    ) {
      return res.status(403).json({
        success: false,
        error: 'Walang pahintulot mag-record ng harvest.',
      });
    }

    return next();
  }

  function requireIspAppUser(req, res, next) {
    const u = currentUser(req);
    if (!u || !ALLOWED_ROLES.has(u.role)) {
      return res.status(401).json({ success: false, error: 'Kailangan mag-login.' });
    }
    return next();
  }

  function requirePinPermission(req, res, next) {
    const u = currentUser(req);
    if (!u || !ALLOWED_ROLES.has(u.role)) {
      return res.status(401).json({ success: false, error: 'Kailangan mag-login.' });
    }
    if (!hasAnyPrivilege(u, PIN_GPS_PRIVILEGES)) {
      return res.status(403).json({
        success: false,
        error: 'Walang pahintulot mag-update ng GPS coordinate.',
      });
    }
    return next();
  }

  function registerRoutes(app) {
    app.post('/api/isp-app/login', (req, res) => {
      const { username, password } = req.body || {};
      if (typeof username !== 'string' || typeof password !== 'string' || !username.trim() || !password) {
        return res.status(400).json({ success: false, error: 'Kailangan ng username at password.' });
      }
      const cleanUsername = username.trim();
      const u = loadUsers().find((x) => x.username === cleanUsername);
      if (!u || !bcrypt.compareSync(password, u.passwordHash)) {
        return res.status(401).json({ success: false, error: 'Mali ang username o password.' });
      }
      if (!ALLOWED_ROLES.has(u.role)) {
        return res.status(403).json({
          success: false,
          error: 'Para sa Admin at Staff lang ang AranesTech ISP app.',
        });
      }
      if (u.status === 'pending') {
        return res.status(403).json({
          success: false,
          error: 'Naka-pending pa ang account mo — hintayin ang approval ng admin.',
        });
      }
      if (u.status === 'disabled') {
        return res.status(403).json({
          success: false,
          error: 'Na-disable ang account mo. Makipag-ugnayan sa admin.',
        });
      }
      const token = issueTokenForUser(u);
      return res.json({
        success: true,
        error: '',
        data: {
          token,
          user: sanitizeUser(u),
          staffTabs: typeof getStaffTabs === 'function' ? getStaffTabs() : [],
        },
      });
    });

    app.get('/api/isp-app/google/config', (_req, res) => {
      return res.json({
        success: true,
        error: '',
        data: { enabled: isGoogleReady() },
      });
    });

    app.post('/api/isp-app/google/init', (_req, res) => {
      if (!isGoogleReady()) {
        return res.status(503).json({
          success: false,
          error: 'Hindi pa naka-setup ang Google Sign-In sa server.',
        });
      }
      pruneGoogleMaps();
      const handoffId = crypto.randomBytes(16).toString('hex');
      const pollSecret = crypto.randomBytes(24).toString('hex');
      googleHandoffs.set(handoffId, {
        pollSecret,
        status: 'pending',
        code: '',
        error: '',
        expiresAt: now() + GOOGLE_HANDOFF_TTL_MS,
      });
      return res.json({
        success: true,
        error: '',
        data: {
          handoffId,
          pollSecret,
          startUrl: `/api/auth/google/start?mode=isp-app-native&handoff=${handoffId}`,
        },
      });
    });

    app.post('/api/isp-app/google/poll', (req, res) => {
      pruneGoogleMaps();
      const handoffId = String((req.body && req.body.handoffId) || '').trim();
      const pollSecret = String((req.body && req.body.pollSecret) || '').trim();
      if (!handoffId || !pollSecret) {
        return res.status(400).json({ success: false, error: 'Kulang ang handoff details.' });
      }
      const entry = googleHandoffs.get(handoffId);
      if (!entry) {
        return res.status(410).json({ success: false, error: 'Nag-expire ang Google Sign-In session. Subukan ulit.' });
      }
      const expectedBuf = Buffer.from(entry.pollSecret);
      const providedBuf = Buffer.from(pollSecret);
      if (expectedBuf.length !== providedBuf.length || !crypto.timingSafeEqual(expectedBuf, providedBuf)) {
        return res.status(401).json({ success: false, error: 'Invalid na poll secret.' });
      }
      if (entry.status === 'pending') {
        return res.json({ success: true, error: '', data: { status: 'pending' } });
      }
      googleHandoffs.delete(handoffId);
      if (entry.status === 'error') {
        return res.json({
          success: true,
          error: '',
          data: { status: 'error', error: entry.error || 'Nabigo ang pag-sign in sa Google.' },
        });
      }
      const codeEntry = entry.code ? googleExchangeCodes.get(entry.code) : null;
      if (entry.code) googleExchangeCodes.delete(entry.code);
      if (!codeEntry) {
        return res.json({
          success: true,
          error: '',
          data: { status: 'error', error: 'Nag-expire ang Google sign-in code. Subukan ulit.' },
        });
      }
      const u = loadUsers().find((x) => x.username === codeEntry.username);
      if (!u || !ALLOWED_ROLES.has(u.role) || u.status === 'pending' || u.status === 'disabled') {
        return res.json({
          success: true,
          error: '',
          data: { status: 'error', error: 'Hindi pinapayagan o disabled ang account.' },
        });
      }
      const token = issueTokenForUser(u);
      return res.json({
        success: true,
        error: '',
        data: {
          status: 'authenticated',
          token,
          user: sanitizeUser(u),
          staffTabs: typeof getStaffTabs === 'function' ? getStaffTabs() : [],
        },
      });
    });

    app.post('/api/isp-app/google/exchange', (req, res) => {
      pruneGoogleMaps();
      const code = String((req.body && req.body.code) || '').trim();
      if (!code) {
        return res.status(400).json({ success: false, error: 'Walang Google sign-in code.' });
      }
      const codeEntry = googleExchangeCodes.get(code);
      googleExchangeCodes.delete(code);
      if (!codeEntry) {
        return res.status(401).json({ success: false, error: 'Invalid o nag-expire na ang Google sign-in code.' });
      }
      const u = loadUsers().find((x) => x.username === codeEntry.username);
      if (!u || !ALLOWED_ROLES.has(u.role)) {
        return res.status(403).json({
          success: false,
          error: 'Para sa Admin at Staff lang ang AranesTech ISP app.',
        });
      }
      if (u.status === 'pending') {
        return res.status(403).json({
          success: false,
          error: 'Naka-pending pa ang account mo — hintayin ang approval ng admin.',
        });
      }
      if (u.status === 'disabled') {
        return res.status(403).json({
          success: false,
          error: 'Na-disable ang account mo. Makipag-ugnayan sa admin.',
        });
      }
      const token = issueTokenForUser(u);
      return res.json({
        success: true,
        error: '',
        data: {
          token,
          user: sanitizeUser(u),
          staffTabs: typeof getStaffTabs === 'function' ? getStaffTabs() : [],
        },
      });
    });

    app.post('/api/isp-app/logout', requireIspAppUser, (req, res) => {
      const u = currentUser(req);
      const revocations = loadRevocations();
      if (req.ispAppClaims && req.ispAppClaims.jti) {
        const jtis = (revocations.__jti && typeof revocations.__jti === 'object') ? Object.assign({}, revocations.__jti) : {};
        jtis[req.ispAppClaims.jti] = now();
        const entries = Object.entries(jtis);
        if (entries.length > MAX_REVOKED_JTIS) {
          entries.sort((a, b) => Number(a[1]) - Number(b[1]));
          const trimmed = entries.slice(entries.length - MAX_REVOKED_JTIS);
          revocations.__jti = Object.fromEntries(trimmed);
        } else {
          revocations.__jti = jtis;
        }
      } else {
        // +1 guarantees any legacy token issued within the same millisecond is also invalidated.
        revocations[u.username] = now() + 1;
      }
      saveRevocations(revocations);

      const owner = routerListOwner(req);
      const store = ensureGpsStore();
      if (owner && store[owner] && store[owner][u.username]) {
        store[owner][u.username] = Object.assign({}, store[owner][u.username], {
          sharing: false,
          stoppedAt: new Date(now()).toISOString(),
          targetKind: '',
          targetId: '',
          targetLabel: '',
          destinationLat: null,
          destinationLng: null,
          routePoints: [],
        });
        persistGpsStore(true);
      }

      return res.json({ success: true, error: '' });
    });

    app.get('/api/isp-app/me', requireIspAppUser, (req, res) => {
      const cu = currentUser(req);
      const full = loadUsers().find((x) => x.username === cu.username);
      if (!full) {
        return res.status(401).json({ success: false, error: 'Hindi mahanap ang account.' });
      }
      const data = {
        user: sanitizeUser(full),
        staffTabs: typeof getStaffTabs === 'function' ? getStaffTabs() : [],
        permanent: true,
      };
      if (req.ispAppClaims && req.ispAppClaims.perm !== true) {
        data.refreshedToken = issueTokenForUser(full);
      }
      return res.json({
        success: true,
        error: '',
        data,
      });
    });

    app.post('/api/isp-app/gps/ping', requireIspAppUser, (req, res) => {
      const u = currentUser(req);
      const owner = routerListOwner(req);
      if (!owner) return res.status(401).json({ success: false, error: 'Kailangan mag-login.' });

      const b = req.body || {};
      if (!isFiniteCoord(b.lat, b.lng)) {
        return res.status(400).json({ success: false, error: 'Invalid na GPS coordinates.' });
      }
      const lat = Number(b.lat);
      const lng = Number(b.lng);
      const heading = Number.isFinite(Number(b.heading)) ? Number(b.heading) : null;
      const speed = Number.isFinite(Number(b.speed)) ? Math.max(0, Number(b.speed)) : null;
      const accuracy = Number.isFinite(Number(b.accuracy)) ? Math.max(0, Number(b.accuracy)) : null;

      let destinationLat = null;
      let destinationLng = null;
      if (b.destinationLat !== undefined && b.destinationLat !== null && b.destinationLng !== undefined && b.destinationLng !== null) {
        if (isFiniteCoord(b.destinationLat, b.destinationLng)) {
          destinationLat = Number(b.destinationLat);
          destinationLng = Number(b.destinationLng);
        }
      }

      const full = loadUsers().find((x) => x.username === u.username);
      const ts = now();
      const record = {
        username: u.username,
        fullName: (full && full.fullName) || u.fullName || u.username,
        role: u.role,
        staffRole: (full && full.staffRole) || u.staffRole || '',
        lat,
        lng,
        heading,
        speed,
        accuracy,
        sharing: true,
        targetKind: String(b.targetKind || '').slice(0, 32),
        targetId: String(b.targetId || '').slice(0, 80),
        targetLabel: String(b.targetLabel || '').slice(0, 120),
        destinationLat,
        destinationLng,
        routePoints: sanitizeRoutePoints(b.routePoints),
        updatedAtMs: ts,
        updatedAt: new Date(ts).toISOString(),
      };

      const store = ensureGpsStore();
      if (!store[owner] || typeof store[owner] !== 'object') store[owner] = {};
      store[owner][u.username] = record;
      persistGpsStore(false);

      return res.json({ success: true, error: '', data: record });
    });

    app.post('/api/isp-app/gps/stop', requireIspAppUser, (req, res) => {
      const u = currentUser(req);
      const owner = routerListOwner(req);
      const store = ensureGpsStore();
      const ts = now();
      if (owner && store[owner] && store[owner][u.username]) {
        store[owner][u.username] = Object.assign({}, store[owner][u.username], {
          sharing: false,
          stoppedAt: new Date(ts).toISOString(),
          targetKind: '',
          targetId: '',
          targetLabel: '',
          destinationLat: null,
          destinationLng: null,
          routePoints: [],
          updatedAtMs: ts,
          updatedAt: new Date(ts).toISOString(),
        });
        persistGpsStore(true);
      }
      return res.json({ success: true, error: '' });
    });

    app.get('/api/isp-app/gps/live', requireIspAppUser, (req, res) => {
      const u = currentUser(req);
      const owner = routerListOwner(req);
      if (!owner) return res.status(401).json({ success: false, error: 'Kailangan mag-login.' });

      const store = ensureGpsStore();
      const bucket = store[owner] && typeof store[owner] === 'object' ? store[owner] : {};
      const ts = now();

      const formatEntry = (rec) => {
        const ageMs = Math.max(0, ts - Number(rec.updatedAtMs || 0));
        return Object.assign({}, rec, {
          stale: ageMs > STALE_GPS_MS,
          ageSeconds: Math.round(ageMs / 1000),
        });
      };

      // 1B: Staff only ever receives their own GPS record.
      if (u.role === 'staff') {
        const own = bucket[u.username];
        if (!own || ts - Number(own.updatedAtMs || 0) > EXPIRE_GPS_MS) {
          return res.json({ success: true, error: '', data: [] });
        }
        return res.json({ success: true, error: '', data: [formatEntry(own)] });
      }

      const list = Object.values(bucket)
        .filter((rec) => rec && ts - Number(rec.updatedAtMs || 0) <= EXPIRE_GPS_MS)
        .map(formatEntry)
        .sort((a, b) => Number(b.updatedAtMs || 0) - Number(a.updatedAtMs || 0));

      return res.json({ success: true, error: '', data: list });
    });

    app.post('/api/isp-app/customers/:username/coord', requirePinPermission, (req, res) => {
      const owner = routerListOwner(req);
      const parsed = parseStrictCoord((req.body || {}).mapCoord);
      if (!parsed.ok) {
        return res.status(400).json({ success: false, error: parsed.error });
      }
      if (typeof isValidCoord === 'function' && !isValidCoord(parsed.value)) {
        return res.status(400).json({ success: false, error: 'Invalid na Map Coordinate.' });
      }
      const users = loadUsers();
      const c = users.find(
        (x) =>
          x.username === req.params.username &&
          x.role === 'customer' &&
          x.owner === owner
      );
      if (!c) {
        return res.status(404).json({ success: false, error: 'Walang customer na ganito.' });
      }
      if (typeof routerAllowed === 'function' && !routerAllowed(req, c.routerId)) {
        return res.status(403).json({ success: false, error: 'Walang pahintulot sa router ng customer na ito.' });
      }
      if (parsed.value) {
        const netmapAll = dbStore.loadJSON(KV_NETMAP_KEY, {});
        const nodes = getOwnerNetmapNodes(netmapAll, owner);
        const matchedNode = findNetmapNodeForCustomer(nodes, c, { allowPiso: false });
        if (matchedNode) {
          const [latStr, lngStr] = parsed.value.split(',');
          matchedNode.lat = Number(latStr);
          matchedNode.lng = Number(lngStr);
          matchedNode.updatedAt = new Date(now()).toISOString();
          dbStore.saveJSON(KV_NETMAP_KEY, netmapAll);
          // Avoid duplicating pins on Web Dashboard Netmap when customer.mapCoord was blank.
          if (String(c.mapCoord || '').trim()) {
            c.mapCoord = parsed.value;
            saveUsers(users);
          }
          return res.json({
            success: true,
            error: '',
            data: { username: c.username, mapCoord: parsed.value, syncedNetmap: true },
          });
        }
      }
      c.mapCoord = parsed.value;
      saveUsers(users);
      return res.json({
        success: true,
        error: '',
        data: { username: c.username, mapCoord: c.mapCoord },
      });
    });

    app.post('/api/isp-app/jobs/:jobId/coord', requirePinPermission, (req, res) => {
      const u = currentUser(req);
      const owner = routerListOwner(req);
      const parsed = parseStrictCoord((req.body || {}).mapCoord);
      if (!parsed.ok) {
        return res.status(400).json({ success: false, error: parsed.error });
      }
      const book = staffPayBook(owner);
      const job = (book.jobs || []).find((j) => String(j.id) === String(req.params.jobId));
      if (!job) {
        return res.status(404).json({ success: false, error: 'Walang trabahong ganito.' });
      }
      if (u.role === 'staff' && job.staff !== u.username) {
        return res.status(403).json({ success: false, error: 'Hindi sa iyo nakatalaga ang trabahong ito.' });
      }
      job.mapCoord = parsed.value;
      staffPaySave(owner, book);
      return res.json({
        success: true,
        error: '',
        data: { jobId: job.id, mapCoord: job.mapCoord },
      });
    });

    app.post('/api/isp-app/diagnose', requireIspAppUser, async (req, res) => {
      const b = req.body || {};
      const wantRouterId = String(b.routerId || '').trim();
      if (!wantRouterId) {
        return res.status(400).json({ success: false, error: 'Kailangan ng routerId.' });
      }
      if (typeof routerAllowed === 'function' && !routerAllowed(req, wantRouterId)) {
        return res.status(403).json({ success: false, error: 'Walang pahintulot sa router na ito.' });
      }
      const entry = typeof ownedRouterEntry === 'function' ? ownedRouterEntry(req, wantRouterId) : null;
      if (!entry) {
        return res.status(404).json({ success: false, error: 'Walang router na ganito sa listahan mo.' });
      }
      const cfg = typeof ownedRouterConfig === 'function' ? ownedRouterConfig(req, wantRouterId) : null;
      if (!cfg) {
        return res.status(404).json({ success: false, error: 'Hindi ma-load ang config ng router.' });
      }

      const routerKey = typeof routerIdForEntry === 'function'
        ? routerIdForEntry(entry)
        : `${entry.host}|${entry.port}|${entry.user}`;
      const routerLabel = entry.label || `${entry.host}:${entry.port}`;
      const vendoDeviceId = String(b.vendoDeviceId || '').trim();
      let vendoIp = String(b.vendoIp || '').trim();
      let vendoName = String(b.vendoName || '').trim();
      const rawBlock = String(b.ipBlock || '').trim();

      if (vendoDeviceId && typeof loadJuanfiStore === 'function') {
        const jStore = loadJuanfiStore() || {};
        const list = jStore[routerKey] || jStore[wantRouterId] || [];
        const dev = list.find((d) => String(d.id || '') === vendoDeviceId);
        if (dev) {
          if (!vendoIp) vendoIp = String(dev.ip || '').trim();
          if (!vendoName) vendoName = String(dev.name || '').trim();
        }
      }
      const hasVendo = !!(vendoDeviceId || vendoIp);
      const subnetBlock = rawBlock || deriveSubnet24(vendoIp);

      const runner = typeof runInRouter === 'function'
        ? (fn) => runInRouter(req, cfg, fn)
        : (fn) => fn();

      const router = {
        online: false,
        latencyMs: null,
        cpuLoad: null,
        freeMemPct: null,
        uptime: '',
        boardName: '',
        error: '',
      };
      const wan = { checked: false, ok: false, sent: 0, received: 0, lossPct: 100, avgMs: null, error: '' };
      const vendoPing = { checked: false, ok: false, sent: 0, received: 0, lossPct: 100, avgMs: null, error: '' };
      const nodemcu = { checked: false, alive: false, status: 0, latencyMs: null, error: '' };
      const hosts = { checked: false, subnetBlock, hostCount: 0, activeCount: 0, error: '' };

      const ts = now();
      if (typeof apiCall !== 'function') {
        router.error = 'Router diagnostics not configured.';
      } else {
        try {
          await runner(async () => {
            const t0 = now();
            const resRes = await withTimeout(apiCall('/system/resource/print'), 7000);
            router.latencyMs = Math.max(0, now() - t0);
            if (!resRes || !resRes.success) {
              router.error = String((resRes && resRes.error) || 'Hindi maabot ang router.');
              return;
            }
            router.online = true;
            const info = (Array.isArray(resRes.data) && resRes.data[0]) || {};
            const cpu = Number(info['cpu-load']);
            router.cpuLoad = Number.isFinite(cpu) ? cpu : null;
            const freeMem = Number(info['free-memory']);
            const totalMem = Number(info['total-memory']);
            router.freeMemPct = (Number.isFinite(freeMem) && Number.isFinite(totalMem) && totalMem > 0)
              ? Math.round((freeMem / totalMem) * 100)
              : null;
            router.uptime = String(info.uptime || '');
            router.boardName = String(info['board-name'] || '');

            const tasks = [];

            // 2. WAN Internet check
            tasks.push((async () => {
              wan.checked = true;
              try {
                const pr = await withTimeout(apiCall('/ping', ['=address=8.8.8.8', '=count=3']), 6500);
                Object.assign(wan, parseMikrotikPing(pr));
              } catch (_e) {
                wan.ok = false;
                wan.lossPct = 100;
                wan.error = 'WAN ping timeout';
              }
            })());

            // 3. Vendo ICMP ping
            if (vendoIp) {
              tasks.push((async () => {
                vendoPing.checked = true;
                try {
                  const pr = await withTimeout(apiCall('/ping', [`=address=${vendoIp}`, '=count=3']), 6500);
                  Object.assign(vendoPing, parseMikrotikPing(pr));
                } catch (_e) {
                  vendoPing.ok = false;
                  vendoPing.lossPct = 100;
                  vendoPing.error = 'Vendo ping timeout';
                }
              })());
            }

            // 4. NodeMCU HTTP probe
            if (vendoIp && typeof juanfiRouterFetch === 'function') {
              tasks.push((async () => {
                nodemcu.checked = true;
                const nt0 = now();
                try {
                  const nr = await withTimeout(
                    juanfiRouterFetch({ ip: vendoIp }, `/admin/api/dashboard?q=${now()}`, { headers: ['X-TOKEN:pingprobe'] }),
                    6500
                  );
                  nodemcu.latencyMs = Math.max(0, now() - nt0);
                  nodemcu.status = (nr && nr.status) || 0;
                  nodemcu.alive = !!(nr && (nr.ok || nr.status === 401));
                  if (!nodemcu.alive) nodemcu.error = String((nr && nr.error) || 'No response');
                } catch (_e) {
                  nodemcu.latencyMs = Math.max(0, now() - nt0);
                  nodemcu.alive = false;
                  nodemcu.error = 'Timeout';
                }
              })());
            }

            // 5. Subnet hosts & active users / antenna check
            if (subnetBlock && typeof ipInBlock === 'function') {
              tasks.push((async () => {
                hosts.checked = true;
                try {
                  const [hr, ar] = await Promise.all([
                    withTimeout(apiCall('/ip/hotspot/host/print', ['=.proplist=address,mac-address']), 6000),
                    withTimeout(apiCall('/ip/hotspot/active/print', ['=.proplist=address,mac-address,user']), 6000),
                  ]);
                  if (hr && hr.success) {
                    hosts.hostCount = (hr.data || []).filter((h) => h && ipInBlock(h.address, subnetBlock)).length;
                  }
                  if (ar && ar.success) {
                    hosts.activeCount = (ar.data || []).filter((a) => a && ipInBlock(a.address, subnetBlock)).length;
                  }
                } catch (_e) {
                  hosts.error = 'Host scan timeout';
                }
              })());
            }

            await Promise.all(tasks);
          });
        } catch (_e) {
          router.online = false;
          router.error = 'Router check timeout.';
        }
      }

      const analysis = buildDiagnoseVerdict({
        router,
        wan,
        vendoPing,
        nodemcu,
        hosts,
        hasVendo,
      });

      let newStatus = analysis.derivedStatus;
      let statusChanged = false;
      let offlineMinutes = 0;

      if (vendoDeviceId && typeof loadJuanfiOffline === 'function' && typeof saveJuanfiOffline === 'function') {
        const allOff = loadJuanfiOffline() || {};
        const mine = (allOff[routerKey] && typeof allOff[routerKey] === 'object') ? allOff[routerKey] : {};
        const hadEntry = !!mine[vendoDeviceId];

        if (nodemcu.checked && nodemcu.alive) {
          if (hadEntry) {
            delete mine[vendoDeviceId];
            allOff[routerKey] = mine;
            saveJuanfiOffline(allOff);
            statusChanged = true;
          }
        } else {
          const prev = mine[vendoDeviceId];
          const since = (prev && prev.since) ? prev.since : ts;
          mine[vendoDeviceId] = {
            since,
            name: vendoName || (prev && prev.name) || vendoDeviceId,
            ip: vendoIp || (prev && prev.ip) || '',
            lastSeenDown: ts,
          };
          allOff[routerKey] = mine;
          saveJuanfiOffline(allOff);
          offlineMinutes = Math.floor((ts - since) / 60000);
          statusChanged = true;
          if (newStatus === 'offline' && offlineMinutes < vendoOfflineMinutes) {
            newStatus = 'pending';
          }
        }
      }

      return res.json({
        success: true,
        error: '',
        data: {
          checkedAt: new Date(ts).toISOString(),
          routerId: wantRouterId,
          routerLabel,
          vendoDeviceId,
          vendoName,
          vendoIp,
          subnetBlock,
          severity: analysis.severity,
          newStatus,
          statusChanged,
          offlineMinutes,
          verdict: analysis.verdict,
          router,
          wan,
          vendoPing,
          nodemcu,
          hosts,
        },
      });
    });

    app.get('/api/isp-app/push/config', requireIspAppUser, (req, res) => {
      const u = currentUser(req);
      if (!pushService) {
        return res.json({
          success: true,
          error: '',
          data: {
            vapidPublicKey: '',
            fcmEnabled: false,
            webPushEnabled: false,
            prefs: { enabled: false, dailySchedule: true, jobs: true, payments: true, tickets: true },
            deviceCount: 0,
          },
        });
      }
      return res.json({
        success: true,
        error: '',
        data: pushService.getConfigForUser(u.username),
      });
    });

    app.post('/api/isp-app/push/register', requireIspAppUser, (req, res) => {
      const u = currentUser(req);
      if (!pushService) return res.status(503).json({ success: false, error: 'Push service unavailable.' });
      const r = pushService.registerDevice(u.username, req.body || {});
      if (!r.ok) return res.status(400).json({ success: false, error: r.error || 'Failed to register device.' });
      return res.json({ success: true, error: '', data: r });
    });

    app.post('/api/isp-app/push/unregister', requireIspAppUser, (req, res) => {
      const u = currentUser(req);
      if (pushService) pushService.unregisterDevice(u.username, req.body || {});
      return res.json({ success: true, error: '' });
    });

    app.post('/api/isp-app/push/prefs', requireIspAppUser, (req, res) => {
      const u = currentUser(req);
      if (!pushService) return res.status(503).json({ success: false, error: 'Push service unavailable.' });
      const prefs = pushService.updatePrefs(u.username, req.body || {});
      return res.json({ success: true, error: '', data: { prefs } });
    });

    app.post('/api/isp-app/push/test', requireIspAppUser, async (req, res) => {
      const u = currentUser(req);
      if (!pushService) return res.status(503).json({ success: false, error: 'Push service unavailable.' });
      const cfg = pushService.getConfigForUser(u.username);
      const r = await pushService.sendToUsers([u.username], {
        title: 'AranesTech ISP Test',
        body: 'Gumagana ang Push Notifications sa device na ito!',
        url: '/isp-app/',
        tag: 'isp-test',
        data: { type: 'test' },
      });
      return res.json({
        success: true,
        error: '',
        data: Object.assign({}, r, {
          fcmEnabled: cfg.fcmEnabled,
          webPushEnabled: cfg.webPushEnabled,
          deviceCount: cfg.deviceCount,
        }),
      });
    });

    function requireSoaViewer(req, res, next) {
      const u = currentUser(req);
      if (!u || !ALLOWED_ROLES.has(u.role)) {
        return res.status(401).json({ success: false, error: 'Kailangan mag-login.' });
      }
      if (!hasAnyPrivilege(u, ['payments'])) {
        return res.status(403).json({
          success: false,
          error: 'Walang pahintulot sa SOA / Payments.',
        });
      }
      return next();
    }

    function requireSoaAdmin(req, res, next) {
      const u = currentUser(req);
      if (!u || !ALLOWED_ROLES.has(u.role)) {
        return res.status(401).json({ success: false, error: 'Kailangan mag-login.' });
      }
      if (u.role !== 'admin' && u.role !== 'super-admin') {
        return res.status(403).json({
          success: false,
          error: 'Admin lang ang pwedeng mag-edit ng SOA Format Settings.',
        });
      }
      return next();
    }

    app.get('/api/isp-app/soa/settings', requireSoaViewer, (req, res) => {
      if (!soaService) return res.status(503).json({ success: false, error: 'SOA service unavailable.' });
      const u = currentUser(req);
      const owner = routerListOwner(req);
      const settings = soaService.getSettings(owner);
      return res.json({
        success: true,
        error: '',
        data: {
          settings,
          canEdit: u.role === 'admin' || u.role === 'super-admin',
          isSuperAdmin: u.role === 'super-admin',
        },
      });
    });

    app.post('/api/isp-app/soa/settings', requireSoaAdmin, (req, res) => {
      if (!soaService) return res.status(503).json({ success: false, error: 'SOA service unavailable.' });
      const owner = routerListOwner(req);
      try {
        const saved = soaService.saveSettings(owner, req.body || {});
        return res.json({ success: true, error: '', data: { settings: saved } });
      } catch (e) {
        return res.status(e.status || 400).json({ success: false, error: e.message || 'Hindi ma-save ang settings.' });
      }
    });

    app.post('/api/isp-app/soa/test-email', requireSoaAdmin, async (req, res) => {
      if (!soaService) return res.status(503).json({ success: false, error: 'SOA service unavailable.' });
      const owner = routerListOwner(req);
      try {
        const rec = await soaService.sendTestEmail(owner, {
          email: req.body && req.body.email,
          serviceType: (req.body && req.body.serviceType) || 'pppoe',
        });
        return res.json({ success: true, error: '', data: { record: rec } });
      } catch (e) {
        return res.status(e.status || 500).json({ success: false, error: e.message || 'Hindi maipadala ang test email.' });
      }
    });

    app.get('/api/isp-app/soa/preview/pdf', requireSoaViewer, async (req, res) => {
      if (!soaService) return res.status(503).send('SOA service unavailable.');
      const owner = routerListOwner(req);
      const svc = String(req.query.serviceType || 'pppoe').toLowerCase();
      try {
        const sample = soaService.buildSampleRecord(owner, svc);
        const buf = await soaService.generateA4PdfBuffer(sample, soaService.getSettings(owner));
        res.setHeader('Content-Type', 'application/pdf');
        res.setHeader('Content-Disposition', `inline; filename="${sample.soaNo}-preview.pdf"`);
        res.setHeader('Cache-Control', 'no-store');
        return res.send(buf);
      } catch (e) {
        return res.status(500).send(e.message || 'PDF preview error');
      }
    });

    app.get('/api/isp-app/soa/preview/thermal.png', requireSoaViewer, async (req, res) => {
      if (!soaService) return res.status(503).send('SOA service unavailable.');
      const owner = routerListOwner(req);
      const svc = String(req.query.serviceType || 'pppoe').toLowerCase();
      try {
        const sample = soaService.buildSampleRecord(owner, svc);
        const buf = await soaService.generateThermalPngBuffer(sample, soaService.getSettings(owner));
        res.setHeader('Content-Type', 'image/png');
        res.setHeader('Cache-Control', 'no-store');
        return res.send(buf);
      } catch (e) {
        return res.status(500).send(e.message || 'Thermal preview error');
      }
    });

    app.get('/api/isp-app/soa/preview/thermal-lines', requireSoaViewer, (req, res) => {
      if (!soaService) return res.status(503).json({ success: false, error: 'SOA service unavailable.' });
      const owner = routerListOwner(req);
      const svc = String(req.query.serviceType || 'pppoe').toLowerCase();
      const sample = soaService.buildSampleRecord(owner, svc);
      const lines = soaService.buildThermalTextLines(sample, soaService.getSettings(owner));
      return res.json({ success: true, error: '', data: { record: sample, lines } });
    });

    app.get('/api/isp-app/soa/records', requireSoaViewer, (req, res) => {
      if (!soaService) return res.status(503).json({ success: false, error: 'SOA service unavailable.' });
      const owner = routerListOwner(req);
      const items = soaService.listRecords(owner, {
        serviceType: req.query.serviceType || '',
        q: req.query.q || '',
        limit: Number(req.query.limit) || 150,
      });
      return res.json({ success: true, error: '', data: { items } });
    });

    app.get('/api/isp-app/soa/records/:id/pdf', requireSoaViewer, async (req, res) => {
      if (!soaService) return res.status(503).send('SOA service unavailable.');
      const owner = routerListOwner(req);
      const rec = soaService.getRecord(owner, req.params.id);
      if (!rec) return res.status(404).send('SOA record not found');
      try {
        const buf = await soaService.generateA4PdfBuffer(rec, soaService.getSettings(owner));
        res.setHeader('Content-Type', 'application/pdf');
        res.setHeader('Content-Disposition', `inline; filename="${rec.soaNo}.pdf"`);
        res.setHeader('Cache-Control', 'no-store');
        return res.send(buf);
      } catch (e) {
        return res.status(500).send(e.message || 'PDF generation failed');
      }
    });

    app.get('/api/isp-app/soa/records/:id/thermal.png', requireSoaViewer, async (req, res) => {
      if (!soaService) return res.status(503).send('SOA service unavailable.');
      const owner = routerListOwner(req);
      const rec = soaService.getRecord(owner, req.params.id);
      if (!rec) return res.status(404).send('SOA record not found');
      try {
        const buf = await soaService.generateThermalPngBuffer(rec, soaService.getSettings(owner));
        res.setHeader('Content-Type', 'image/png');
        res.setHeader('Cache-Control', 'no-store');
        return res.send(buf);
      } catch (e) {
        return res.status(500).send(e.message || 'Thermal image failed');
      }
    });

    app.get('/api/isp-app/soa/records/:id/thermal-lines', requireSoaViewer, (req, res) => {
      if (!soaService) return res.status(503).json({ success: false, error: 'SOA service unavailable.' });
      const owner = routerListOwner(req);
      const rec = soaService.getRecord(owner, req.params.id);
      if (!rec) return res.status(404).json({ success: false, error: 'Hindi nahanap ang SOA record.' });
      const lines = soaService.buildThermalTextLines(rec, soaService.getSettings(owner));
      return res.json({ success: true, error: '', data: { record: rec, lines } });
    });

    app.post('/api/isp-app/soa/records/:id/resend', requireSoaViewer, async (req, res) => {
      if (!soaService) return res.status(503).json({ success: false, error: 'SOA service unavailable.' });
      const owner = routerListOwner(req);
      try {
        const rec = await soaService.resendSoaEmail(owner, req.params.id, {
          overrideEmail: (req.body && req.body.email) || '',
        });
        return res.json({ success: true, error: '', data: { record: rec } });
      } catch (e) {
        return res.status(e.status || 500).json({ success: false, error: e.message || 'Hindi maipadala ang SOA email.' });
      }
    });

    app.post('/api/isp-app/soa/from-payment/:paymentId', requireSoaViewer, async (req, res) => {
      if (!soaService) return res.status(503).json({ success: false, error: 'SOA service unavailable.' });
      const owner = routerListOwner(req);
      const paymentId = String(req.params.paymentId || '').trim();
      const existing = soaService.findRecordByPaymentId(owner, paymentId);
      if (existing) {
        return res.json({ success: true, error: '', data: { record: existing } });
      }
      const payAll = dbStore.loadJSON('customer-payments', {}) || {};
      const entry = (payAll[owner] || []).find((p) => p && p.id === paymentId);
      if (!entry) {
        return res.status(404).json({ success: false, error: 'Hindi nahanap ang payment record.' });
      }
      if (entry.status !== 'approved') {
        return res.status(400).json({ success: false, error: 'Approved na bayad lang ang pwedeng gawan ng SOA.' });
      }
      const c = loadUsers().find((x) => x && x.username === entry.customerUsername && x.owner === owner);
      const b = soaService.getBillingSnapshot(c);
      const svc = c && c.customerType === 'ipoe' ? 'ipoe' : 'pppoe';
      const rec = await soaService.recordAndSendSoa({
        owner,
        paymentId: entry.id,
        serviceType: svc,
        channel: entry.method === 'paymongo' ? 'paymongo' : (entry.method === 'cash' ? 'cash' : 'gcash'),
        customerUsername: entry.customerUsername,
        customerName: entry.customerName || (c && c.fullName) || entry.customerUsername,
        customerEmail: (c && c.email) || '',
        planLabel: (c && (c.plan || c.pppoeProfile)) || (svc === 'ipoe' ? 'IPoE Internet' : 'PPPoE Internet'),
        method: entry.method || 'gcash',
        refNo: entry.last4 ? `****${entry.last4}` : '',
        amount: Number(entry.amount) || 0,
        balance: Number(b.carryOver || 0),
        nextDue: b.nextDue || '',
        processedBy: entry.decidedBy || currentUser(req).username,
        paidAt: entry.decidedAt || entry.at,
        forceSend: false,
      });
      return res.json({ success: true, error: '', data: { record: rec } });
    });
  }

  function buildCoordResolver(owner) {
    const netmapAll = dbStore.loadJSON(KV_NETMAP_KEY, {});
    const nodes = getOwnerNetmapNodes(netmapAll, owner);
    return (customer) => {
      const matched = findNetmapNodeForCustomer(nodes, customer, { allowPiso: true });
      if (matched) return `${Number(matched.lat)},${Number(matched.lng)}`;
      return String((customer && customer.mapCoord) || '').trim();
    };
  }

  function resolveHeaderRouter(req) {
    if (!req || !req.ispAppUser) return { forbidden: false, router: null };
    const raw = req.headers && req.headers['x-router-id'];
    const rid = String(raw || '').trim();
    if (!rid) return { forbidden: false, router: null };
    if (typeof ownedRouterEntry !== 'function') return { forbidden: true, router: null };
    const entry = ownedRouterEntry(req, rid);
    if (!entry) return { forbidden: true, router: null };
    return { forbidden: false, router: entry };
  }

  return {
    authMiddleware,
    resolveHeaderRouter,
    buildCoordResolver,
    registerRoutes,
    completeGoogleCallback,
    failGoogleHandoff,
    push: pushService,
    // exposed for unit tests
    _internals: { verifyToken, issueTokenForUser, parseStrictCoord, sanitizeRoutePoints },
  };
}

module.exports = {
  createIspAppSupport,
  parseStrictCoord,
  sanitizeRoutePoints,
  hasAnyPrivilege,
  findNetmapNodeForCustomer,
  parseMikrotikPing,
  deriveSubnet24,
  buildDiagnoseVerdict,
};

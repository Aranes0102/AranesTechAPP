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
    isValidCoord,
    getStaffTabs,
    now = () => Date.now(),
  } = opts;

  if (!tokenSecret) throw new Error('createIspAppSupport requires tokenSecret');

  const secretKey = String(tokenSecret);
  let gpsStore = null;
  let lastPersistAt = 0;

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
    if (!Number.isFinite(Number(data.exp)) || Number(data.exp) <= now()) return null;
    if (!Number.isFinite(Number(data.iat))) return null;
    return data;
  }

  function issueTokenForUser(u) {
    const iat = now();
    return signToken({
      typ: 'isp-app',
      u: u.username,
      pf: passwordFingerprint(u.passwordHash),
      iat,
      exp: iat + TOKEN_TTL_MS,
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
        const validUser =
          u &&
          ALLOWED_ROLES.has(u.role) &&
          u.status !== 'pending' &&
          u.status !== 'disabled' &&
          passwordFingerprint(u.passwordHash) === claims.pf &&
          Number(claims.iat) > revokedBefore;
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
        }
      } else if (String(req.path || '').startsWith('/api/isp-app/') && req.path !== '/api/isp-app/login') {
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

    app.post('/api/isp-app/logout', requireIspAppUser, (req, res) => {
      const u = currentUser(req);
      const revocations = loadRevocations();
      // +1 guarantees any token issued within the same millisecond is also invalidated.
      revocations[u.username] = now() + 1;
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
      return res.json({
        success: true,
        error: '',
        data: {
          user: sanitizeUser(full),
          staffTabs: typeof getStaffTabs === 'function' ? getStaffTabs() : [],
        },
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
};

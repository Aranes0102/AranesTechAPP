'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { createIspAppSupport } = require('./isp-app-routes');
const { createIspPushService } = require('./isp-push-service');

function createHarness() {
  let clock = 1_767_000_000_000;
  const kv = new Map();
  const users = [
    {
      id: 'u-admin',
      username: 'admin',
      fullName: 'Main Admin',
      passwordHash: 'hash-admin',
      role: 'admin',
      owner: null,
      status: 'active',
    },
    {
      id: 'u-s1',
      username: 'staff1',
      fullName: 'Crew One',
      passwordHash: 'hash-staff1',
      role: 'staff',
      owner: 'admin',
      staffRole: 'service-crew',
      privileges: ['taskmap', 'schedule'],
      routerPrivileges: ['r1'],
      status: 'active',
    },
    {
      id: 'u-s2',
      username: 'staff2',
      fullName: 'Crew Two',
      passwordHash: 'hash-staff2',
      role: 'staff',
      owner: 'admin',
      staffRole: 'service-crew',
      privileges: ['taskmap', 'harvest'],
      routerPrivileges: ['r1'],
      status: 'active',
    },
    {
      id: 'u-other-admin',
      username: 'natividadwill31',
      fullName: 'Other Owner',
      passwordHash: 'hash-other',
      role: 'admin',
      owner: null,
      status: 'active',
    },
    {
      id: 'u-other-staff',
      username: 'otherstaff',
      fullName: 'Other Crew',
      passwordHash: 'hash-other-s',
      role: 'staff',
      owner: 'natividadwill31',
      privileges: ['taskmap'],
      routerPrivileges: ['r2'],
      status: 'active',
    },
    {
      id: 'u-cust',
      username: 'vendo1',
      fullName: 'Vendo One',
      passwordHash: 'hash-vendo1',
      role: 'customer',
      owner: 'admin',
      customerType: 'vendo',
      routerId: 'r1',
      mapCoord: '',
      status: 'active',
    },
    {
      id: 'u-cust-r2',
      username: 'vendo2',
      fullName: 'Vendo Two',
      passwordHash: 'hash-vendo2',
      role: 'customer',
      owner: 'admin',
      customerType: 'vendo',
      routerId: 'r2',
      mapCoord: '',
      status: 'active',
    },
  ];
  const staffPay = {
    admin: {
      rates: {},
      staffRates: {},
      weeks: {},
      jobs: [
        { id: 'job-1', staff: 'staff1', kind: 'repair', unit: 'Vendo Marmol', at: '2026-12-27', mapCoord: '' },
        { id: 'job-2', staff: 'staff2', kind: 'install', unit: 'Juan Home', at: '2026-12-27', mapCoord: '' },
      ],
    },
  };

  const routes = new Map();
  const app = {
    get: (p, ...handlers) => routes.set(`GET ${p}`, handlers),
    post: (p, ...handlers) => routes.set(`POST ${p}`, handlers),
  };

  const fakeBcrypt = {
    compareSync: (pw, hash) => `hash-${pw}` === hash,
  };

  const dbStore = {
    loadJSON: (k, def) => (kv.has(k) ? structuredClone(kv.get(k)) : def),
    saveJSON: (k, v) => kv.set(k, structuredClone(v)),
  };

  const currentUser = (req) => req.ispAppUser || (req.session && req.session.user) || null;
  const routerListOwner = (req) => {
    const u = currentUser(req);
    return u ? (u.owner || u.username) : null;
  };
  const routerAllowed = (req, rid) => {
    const u = currentUser(req);
    if (!u) return false;
    if (u.role === 'admin' || u.role === 'super-admin') return true;
    return Array.isArray(u.routerPrivileges) && u.routerPrivileges.includes(rid);
  };

  const savedRouters = {
    admin: [
      { id: 'r1', label: 'Main Router', host: '10.0.0.1', port: 8728, user: 'api' },
      { id: 'r2', label: 'Branch Router', host: '10.0.0.2', port: 8728, user: 'api' },
    ],
    natividadwill31: [
      { id: 'r9', label: 'Other Owner Router', host: '10.0.9.1', port: 8728, user: 'api' },
    ],
  };

  const juanfiOffline = {};
  const juanfiStore = {
    '10.0.0.1|8728|api': [{ id: 'jf_d1', name: 'Vendo One', ip: '10.0.6.5' }],
  };
  let mockApiCall = async () => ({ success: false, error: 'Router down' });
  let mockNodemcuFetch = async () => ({ ok: false, status: 0, error: 'timeout' });

  const support = createIspAppSupport({
    tokenSecret: 'test-secret-key-123',
    bcrypt: fakeBcrypt,
    dbStore,
    loadUsers: () => users,
    saveUsers: () => {},
    staffPayBook: (owner) => staffPay[owner] || { rates: {}, staffRates: {}, weeks: {}, jobs: [] },
    staffPaySave: (owner, book) => { staffPay[owner] = book; },
    currentUser,
    routerListOwner,
    routerAllowed,
    ownedRouterEntry: (req, rid) => {
      if (!routerAllowed(req, rid)) return null;
      const owner = routerListOwner(req);
      return (savedRouters[owner] || []).find((r) => r.id === rid) || null;
    },
    ownedRouterConfig: (req, rid) => {
      if (!routerAllowed(req, rid)) return null;
      const owner = routerListOwner(req);
      return (savedRouters[owner] || []).find((r) => r.id === rid) || null;
    },
    runInRouter: (_req, _cfg, fn) => fn(),
    apiCall: (cmd, args) => mockApiCall(cmd, args),
    juanfiRouterFetch: (dev, path, opts) => mockNodemcuFetch(dev, path, opts),
    loadJuanfiStore: () => juanfiStore,
    loadJuanfiOffline: () => juanfiOffline,
    saveJuanfiOffline: (v) => {
      if (v === juanfiOffline) return;
      for (const k of Object.keys(juanfiOffline)) delete juanfiOffline[k];
      Object.assign(juanfiOffline, v);
    },
    ipInBlock: (addr, block) => {
      if (String(block).endsWith('.0/24')) {
        return String(addr || '').startsWith(String(block).slice(0, -4));
      }
      return false;
    },
    isValidCoord: () => true,
    getStaffTabs: () => [{ key: 'harvest', label: 'Harvest' }],
    googleAuth: { googleReady: () => true },
    now: () => clock,
  });
  support.registerRoutes(app);

  // Simulate existing harvest route to test 2A guard in authMiddleware.
  routes.set('POST /api/customers/:username/harvest', [
    (req, res) => res.json({ success: true, reached: true }),
  ]);
  routes.set('GET /api/status', [
    (req, res) => {
      const hdr = support.resolveHeaderRouter(req);
      if (hdr.forbidden) return res.status(403).json({ success: false, error: 'Walang pahintulot sa router na ito.' });
      return res.json({ success: true, routerId: hdr.router ? hdr.router.id : null });
    },
  ]);

  function matchRoute(method, path) {
    for (const [key, handlers] of routes.entries()) {
      const [m, pattern] = key.split(' ');
      if (m !== method) continue;
      const paramNames = [];
      const regexStr = '^' + pattern.replace(/:([^/]+)/g, (_, n) => {
        paramNames.push(n);
        return '([^/]+)';
      }) + '$';
      const match = path.match(new RegExp(regexStr));
      if (!match) continue;
      const params = {};
      paramNames.forEach((n, i) => { params[n] = match[i + 1]; });
      return { handlers, params };
    }
    return null;
  }

  async function call(method, path, { body = {}, token = '', headers = {} } = {}) {
    const matched = matchRoute(method, path);
    assert.ok(matched, `Route not found: ${method} ${path}`);
    const req = {
      method,
      path,
      params: matched.params,
      body,
      headers: Object.assign({}, headers, token ? { authorization: `Bearer ${token}` } : {}),
      session: {},
    };
    let statusCode = 200;
    let jsonBody = null;
    const res = {
      status(code) { statusCode = code; return res; },
      json(data) { jsonBody = data; return res; },
    };
    const chain = [support.authMiddleware, ...matched.handlers];
    let idx = 0;
    async function next() {
      const fn = chain[idx++];
      if (!fn) return;
      await fn(req, res, next);
    }
    await next();
    return { status: statusCode, body: jsonBody };
  }

  return {
    users,
    staffPay,
    kv,
    support,
    juanfiOffline,
    setMockApiCall: (fn) => { mockApiCall = fn; },
    setMockNodemcuFetch: (fn) => { mockNodemcuFetch = fn; },
    advanceMs: (ms) => { clock += ms; },
    call,
  };
}

test('login rejects customers and allows admin/staff', async () => {
  const h = createHarness();
  const badCust = await h.call('POST', '/api/isp-app/login', {
    body: { username: 'vendo1', password: 'vendo1' },
  });
  assert.equal(badCust.status, 403);

  const ok = await h.call('POST', '/api/isp-app/login', {
    body: { username: 'staff1', password: 'staff1' },
  });
  assert.equal(ok.status, 200);
  assert.ok(ok.body.data.token);
  assert.equal(ok.body.data.user.role, 'staff');
  assert.deepEqual(ok.body.data.user.privileges, ['taskmap', 'schedule']);
});

test('logout and passwordHash change immediately revoke Bearer tokens', async () => {
  const h = createHarness();
  const l1 = await h.call('POST', '/api/isp-app/login', {
    body: { username: 'staff1', password: 'staff1' },
  });
  const token1 = l1.body.data.token;
  assert.equal((await h.call('GET', '/api/isp-app/me', { token: token1 })).status, 200);

  const lo = await h.call('POST', '/api/isp-app/logout', { token: token1 });
  assert.equal(lo.status, 200);
  assert.equal((await h.call('GET', '/api/isp-app/me', { token: token1 })).status, 401);

  h.advanceMs(10);
  const l2 = await h.call('POST', '/api/isp-app/login', {
    body: { username: 'staff1', password: 'staff1' },
  });
  const token2 = l2.body.data.token;
  assert.equal((await h.call('GET', '/api/isp-app/me', { token: token2 })).status, 200);

  // Changing passwordHash revokes token2 immediately.
  h.users.find((u) => u.username === 'staff1').passwordHash = 'hash-newpw';
  assert.equal((await h.call('GET', '/api/isp-app/me', { token: token2 })).status, 401);
});

test('cross-tenant isolation and 1B staff-to-staff GPS privacy', async () => {
  const h = createHarness();
  const adminTok = (await h.call('POST', '/api/isp-app/login', { body: { username: 'admin', password: 'admin' } })).body.data.token;
  const s1Tok = (await h.call('POST', '/api/isp-app/login', { body: { username: 'staff1', password: 'staff1' } })).body.data.token;
  const s2Tok = (await h.call('POST', '/api/isp-app/login', { body: { username: 'staff2', password: 'staff2' } })).body.data.token;
  const otherTok = (await h.call('POST', '/api/isp-app/login', { body: { username: 'otherstaff', password: 'other-s' } })).body.data.token;

  await h.call('POST', '/api/isp-app/gps/ping', {
    token: s1Tok,
    body: { lat: 13.4, lng: 123.4, targetLabel: 'Vendo One', routePoints: [[13.4, 123.4], [13.5, 123.5]] },
  });
  await h.call('POST', '/api/isp-app/gps/ping', {
    token: s2Tok,
    body: { lat: 13.6, lng: 123.5, targetLabel: 'Juan Home' },
  });
  await h.call('POST', '/api/isp-app/gps/ping', {
    token: otherTok,
    body: { lat: 14.0, lng: 122.9, targetLabel: 'Other Tenant Site' },
  });

  // Admin sees staff1 & staff2, NEVER otherstaff from natividadwill31.
  const adminLive = await h.call('GET', '/api/isp-app/gps/live', { token: adminTok });
  assert.equal(adminLive.status, 200);
  const adminNames = adminLive.body.data.map((x) => x.username).sort();
  assert.deepEqual(adminNames, ['staff1', 'staff2']);
  assert.equal(adminLive.body.data.every((x) => x.stale === false), true);

  // 1B: staff1 sees ONLY staff1.
  const s1Live = await h.call('GET', '/api/isp-app/gps/live', { token: s1Tok });
  assert.equal(s1Live.status, 200);
  assert.deepEqual(s1Live.body.data.map((x) => x.username), ['staff1']);

  // After 6 minutes, entry is flagged stale; after 31 minutes, omitted.
  h.advanceMs(6 * 60 * 1000);
  const staleLive = await h.call('GET', '/api/isp-app/gps/live', { token: adminTok });
  assert.equal(staleLive.body.data.every((x) => x.stale === true), true);

  h.advanceMs(26 * 60 * 1000);
  const expiredLive = await h.call('GET', '/api/isp-app/gps/live', { token: adminTok });
  assert.equal(expiredLive.body.data.length, 0);
});

test('2A split permissions: coord pinning vs harvest 403 guard & job ownership', async () => {
  const h = createHarness();
  const s1Tok = (await h.call('POST', '/api/isp-app/login', { body: { username: 'staff1', password: 'staff1' } })).body.data.token;
  const s2Tok = (await h.call('POST', '/api/isp-app/login', { body: { username: 'staff2', password: 'staff2' } })).body.data.token;

  // staff1 (taskmap + schedule, NO harvest) CAN pin GPS for r1 customer.
  const pinOk = await h.call('POST', '/api/isp-app/customers/vendo1/coord', {
    token: s1Tok,
    body: { mapCoord: '13.659455,123.49889' },
  });
  assert.equal(pinOk.status, 200);
  assert.equal(h.users.find((u) => u.username === 'vendo1').mapCoord, '13.659455,123.49889');

  // staff1 CANNOT pin customer on unauthorized router r2.
  const pinR2 = await h.call('POST', '/api/isp-app/customers/vendo2/coord', {
    token: s1Tok,
    body: { mapCoord: '13.659455,123.49889' },
  });
  assert.equal(pinR2.status, 403);

  // staff1 CAN pin own job-1, CANNOT pin staff2's job-2.
  assert.equal((await h.call('POST', '/api/isp-app/jobs/job-1/coord', {
    token: s1Tok,
    body: { mapCoord: '13.401,123.462' },
  })).status, 200);
  assert.equal(h.staffPay.admin.jobs[0].mapCoord, '13.401,123.462');

  assert.equal((await h.call('POST', '/api/isp-app/jobs/job-2/coord', {
    token: s1Tok,
    body: { mapCoord: '13.401,123.462' },
  })).status, 403);

  // staff1 gets 403 on harvest POST; staff2 (has 'harvest') passes through.
  assert.equal((await h.call('POST', '/api/customers/vendo1/harvest', {
    token: s1Tok,
    body: { coins: 100 },
  })).status, 403);

  const s2Harvest = await h.call('POST', '/api/customers/vendo1/harvest', {
    token: s2Tok,
    body: { coins: 100 },
  });
  assert.equal(s2Harvest.status, 200);
  assert.equal(s2Harvest.body.reached, true);
});

test('X-Router-Id resolves authorized router and returns 403 for unauthorized/cross-tenant', async () => {
  const h = createHarness();
  const adminTok = (await h.call('POST', '/api/isp-app/login', { body: { username: 'admin', password: 'admin' } })).body.data.token;
  const s1Tok = (await h.call('POST', '/api/isp-app/login', { body: { username: 'staff1', password: 'staff1' } })).body.data.token;

  const okAdmin = await h.call('GET', '/api/status', { token: adminTok, headers: { 'x-router-id': 'r2' } });
  assert.equal(okAdmin.status, 200);
  assert.equal(okAdmin.body.routerId, 'r2');

  const crossTenant = await h.call('GET', '/api/status', { token: adminTok, headers: { 'x-router-id': 'r9' } });
  assert.equal(crossTenant.status, 403);

  const okStaff = await h.call('GET', '/api/status', { token: s1Tok, headers: { 'x-router-id': 'r1' } });
  assert.equal(okStaff.status, 200);
  assert.equal(okStaff.body.routerId, 'r1');

  const forbiddenStaff = await h.call('GET', '/api/status', { token: s1Tok, headers: { 'x-router-id': 'r2' } });
  assert.equal(forbiddenStaff.status, 403);
});

test('buildCoordResolver resolves vendo & PPPoE coords from Netmap with fallback', () => {
  const h = createHarness();
  h.kv.set('netmap-nodes', {
    admin: {
      nodes: [
        { id: 'n-vendo', type: 'vendo', routerId: 'r1', vendoDeviceId: 'jf_1', lat: 13.63, lng: 123.51 },
        { id: 'n-main', type: 'main', hasVendo: true, routerId: 'r1', vendoDeviceId: 'jf_main', lat: 13.64, lng: 123.52 },
        { id: 'n-piso', type: 'piso', routerId: 'r1', vendoDeviceId: 'jf_1', lat: 13.99, lng: 123.99 },
        { id: 'n-pppoe', type: 'pppoe', routerId: 'r1', pppoeName: 'juan_pppoe', lat: 13.65, lng: 123.53 },
      ],
    },
  });

  const resolve = h.support.buildCoordResolver('admin');

  // Blank customer.mapCoord matching non-piso vendo node (prefers non-piso over piso)
  assert.equal(
    resolve({ customerType: 'vendo', routerId: 'r1', linkRef: 'jf_1', mapCoord: '' }),
    '13.63,123.51'
  );
  // Stale customer.mapCoord overridden by Netmap node (Railey scenario)
  assert.equal(
    resolve({ customerType: 'vendo', routerId: 'r1', linkRef: 'jf_main', mapCoord: '13.41,123.45' }),
    '13.64,123.52'
  );
  // Unmatched vendo falls back to customer.mapCoord (calupit scenario)
  assert.equal(
    resolve({ customerType: 'vendo', routerId: 'r2', linkRef: 'jf_none', mapCoord: '13.659455,123.49889' }),
    '13.659455,123.49889'
  );
  // PPPoE matches pppoeName
  assert.equal(
    resolve({ customerType: 'pppoe', routerId: 'r1', linkRef: 'juan_pppoe', mapCoord: '' }),
    '13.65,123.53'
  );
});

test('POST coord syncs to matching Netmap node without duplicating blank customer.mapCoord', async () => {
  const h = createHarness();
  const s1Tok = (await h.call('POST', '/api/isp-app/login', { body: { username: 'staff1', password: 'staff1' } })).body.data.token;

  h.users.find((u) => u.username === 'vendo1').linkRef = 'jf_sync';
  h.users.find((u) => u.username === 'vendo1').mapCoord = '';
  h.kv.set('netmap-nodes', {
    admin: {
      nodes: [
        { id: 'n-sync', type: 'vendo', routerId: 'r1', vendoDeviceId: 'jf_sync', lat: 13.60, lng: 123.50 },
      ],
    },
  });

  const res = await h.call('POST', '/api/isp-app/customers/vendo1/coord', {
    token: s1Tok,
    body: { mapCoord: '13.612345,123.512345' },
  });
  assert.equal(res.status, 200);
  assert.equal(res.body.data.syncedNetmap, true);
  assert.equal(res.body.data.mapCoord, '13.612345,123.512345');

  const node = h.kv.get('netmap-nodes').admin.nodes[0];
  assert.equal(node.lat, 13.612345);
  assert.equal(node.lng, 123.512345);
  // Keeps customer.mapCoord blank so Web Dashboard Netmap does not duplicate pins.
  assert.equal(h.users.find((u) => u.username === 'vendo1').mapCoord, '');
});

test('POST /api/isp-app/diagnose checks router, WAN, vendo, hosts and updates juanfi-offline', async () => {
  const h = createHarness();
  const adminTok = (await h.call('POST', '/api/isp-app/login', { body: { username: 'admin', password: 'admin' } })).body.data.token;
  const s1Tok = (await h.call('POST', '/api/isp-app/login', { body: { username: 'staff1', password: 'staff1' } })).body.data.token;

  // Unauthorized router for staff1 -> 403
  assert.equal((await h.call('POST', '/api/isp-app/diagnose', {
    token: s1Tok,
    body: { routerId: 'r2', vendoDeviceId: 'jf_d1' },
  })).status, 403);

  // 1. Router down -> router_down & records juanfi-offline
  h.setMockApiCall(async () => ({ success: false, error: 'Connection refused' }));
  const downRes = await h.call('POST', '/api/isp-app/diagnose', {
    token: adminTok,
    body: { routerId: 'r1', vendoDeviceId: 'jf_d1' },
  });
  assert.equal(downRes.status, 200);
  assert.equal(downRes.body.data.newStatus, 'router_down');
  assert.equal(downRes.body.data.statusChanged, true);
  assert.ok(h.juanfiOffline['10.0.0.1|8728|api'].jf_d1);

  // 2. Router online, WAN 100% loss -> no_internet
  h.setMockApiCall(async (cmd, args = []) => {
    if (cmd === '/system/resource/print') {
      return { success: true, data: [{ 'cpu-load': '15', 'free-memory': '500', 'total-memory': '1000', uptime: '2d' }] };
    }
    if (cmd === '/ping' && args.includes('=address=8.8.8.8')) {
      return { success: true, data: [{ sent: '3', received: '0', 'packet-loss': '100' }] };
    }
    return { success: true, data: [] };
  });
  const wanDown = await h.call('POST', '/api/isp-app/diagnose', {
    token: adminTok,
    body: { routerId: 'r1', vendoDeviceId: 'jf_d1' },
  });
  assert.equal(wanDown.body.data.newStatus, 'no_internet');
  assert.match(wanDown.body.data.verdict, /WALANG INTERNET/);

  // 3. WAN OK, vendo NodeMCU down, BUT subnet has active hosts -> warning
  h.setMockApiCall(async (cmd, args = []) => {
    if (cmd === '/system/resource/print') {
      return { success: true, data: [{ 'cpu-load': '18', 'free-memory': '640', 'total-memory': '1000', uptime: '3d' }] };
    }
    if (cmd === '/ping' && args.includes('=address=8.8.8.8')) {
      return { success: true, data: [{ sent: '3', received: '3', 'packet-loss': '0', 'avg-rtt': '24ms' }] };
    }
    if (cmd === '/ping' && args.includes('=address=10.0.6.5')) {
      return { success: true, data: [{ sent: '3', received: '0', 'packet-loss': '100' }] };
    }
    if (cmd === '/ip/hotspot/host/print') {
      return { success: true, data: [{ address: '10.0.6.10' }, { address: '10.0.6.11' }, { address: '10.0.9.5' }] };
    }
    if (cmd === '/ip/hotspot/active/print') {
      return { success: true, data: [{ address: '10.0.6.10' }] };
    }
    return { success: true, data: [] };
  });
  h.setMockNodemcuFetch(async () => ({ ok: false, status: 0, error: 'timeout' }));
  const warnRes = await h.call('POST', '/api/isp-app/diagnose', {
    token: adminTok,
    body: { routerId: 'r1', vendoDeviceId: 'jf_d1' },
  });
  assert.equal(warnRes.body.data.newStatus, 'warning');
  assert.equal(warnRes.body.data.hosts.hostCount, 2);
  assert.equal(warnRes.body.data.hosts.activeCount, 1);
  assert.match(warnRes.body.data.verdict, /Gumagana ang linya\/antenna/);

  // 4. NodeMCU now responds alive (401 counts as alive) -> clears juanfi-offline & online!
  h.setMockNodemcuFetch(async () => ({ ok: false, status: 401, error: '' }));
  const okRes = await h.call('POST', '/api/isp-app/diagnose', {
    token: adminTok,
    body: { routerId: 'r1', vendoDeviceId: 'jf_d1' },
  });
  assert.equal(okRes.body.data.newStatus, 'online');
  assert.equal(okRes.body.data.statusChanged, true);
  assert.equal(h.juanfiOffline['10.0.0.1|8728|api'].jf_d1, undefined);
});

test('isp-push-service registers devices, enforces prefs, prunes dead tokens, and sends 7 AM daily once', async () => {
  const kv = new Map();
  const dbStore = {
    loadJSON: (k, def) => (kv.has(k) ? structuredClone(kv.get(k)) : def),
    saveJSON: (k, v) => kv.set(k, structuredClone(v)),
  };
  const users = [
    { username: 'admin', role: 'admin', owner: null, status: 'active' },
    { username: 'crew1', role: 'staff', owner: 'admin', privileges: ['payments'], routerPrivileges: ['r1'], status: 'active' },
    { username: 'sup1', role: 'staff', owner: 'admin', privileges: ['support'], routerPrivileges: ['r1'], status: 'active' },
    { username: 'vendo1', role: 'customer', owner: 'admin', customerType: 'vendo', routerId: 'r1', status: 'active', nextHarvest: '2026-12-29' },
  ];
  const fcmSent = [];
  const webSent = [];
  const fakeAdmin = {
    apps: [],
    credential: { cert: (o) => o },
    initializeApp: () => ({
      messaging: () => ({
        send: async (msg) => {
          if (msg.token === 'dead-fcm') {
            const err = new Error('unregistered');
            err.code = 'messaging/registration-token-not-registered';
            throw err;
          }
          fcmSent.push(msg);
          return 'ok';
        },
      }),
    }),
  };
  const fakeWebPush = {
    setVapidDetails: () => {},
    sendNotification: async (sub, payload) => {
      if (sub.endpoint === 'https://push.local/dead') {
        const err = new Error('gone');
        err.statusCode = 410;
        throw err;
      }
      webSent.push({ endpoint: sub.endpoint, payload: JSON.parse(payload) });
    },
  };

  const push = createIspPushService({
    dbStore,
    loadUsers: () => users,
    staffPayBook: () => ({ jobs: [{ id: 'j1', staff: 'crew1', kind: 'repair', at: '2026-12-29', done: false }] }),
    billingInfo: () => ({}),
    harvestInfo: (u) => (u.nextHarvest ? { nextHarvest: u.nextHarvest, harvestOverdue: false } : {}),
    loadAllBindingLists: () => ({}),
    rosDateToIso: () => '',
    isOverdueYmd: (d) => d < '2026-12-29',
    jobDone: (j) => !!j.done,
    firebaseAdmin: fakeAdmin,
    webPush: fakeWebPush,
    env: {
      FIREBASE_SERVICE_ACCOUNT: JSON.stringify({ project_id: 'test' }),
      VAPID_PUBLIC_KEY: 'pub-key',
      VAPID_PRIVATE_KEY: 'priv-key',
      VAPID_SUBJECT: 'mailto:test@aranestech.com',
    },
  });

  // Register valid & dead tokens
  assert.equal(push.registerDevice('crew1', { platform: 'android', token: 'good-fcm' }).ok, true);
  assert.equal(push.registerDevice('crew1', { platform: 'android', token: 'dead-fcm' }).ok, true);
  assert.equal(push.registerDevice('admin', {
    subscription: { endpoint: 'https://push.local/admin', keys: { p256dh: 'p', auth: 'a' } },
  }).ok, true);
  assert.equal(push.registerDevice('sup1', {
    subscription: { endpoint: 'https://push.local/dead', keys: { p256dh: 'p', auth: 'a' } },
  }).ok, true);

  // Payment notifies admin + crew1 (payments priv), NOT sup1
  const payRes = await push.notifyNewPayment('admin', { id: 'p1', customerName: 'Juan', amount: '999', method: 'gcash', last4: '1234' });
  assert.equal(payRes.sent, 2); // good-fcm + admin web
  assert.equal(payRes.pruned, 1); // dead-fcm pruned
  assert.equal(push.getConfigForUser('crew1').deviceCount, 1);

  // Ticket notifies admin + sup1 (dead web endpoint pruned)
  const tkRes = await push.notifyNewTicket('admin', { id: 't1', customerName: 'Maria', subject: 'No net' }, 'No net');
  assert.equal(tkRes.pruned, 1);
  assert.equal(push.getConfigForUser('sup1').deviceCount, 0);

  // Disable jobs pref for crew1 -> notifyNewJob skips crew1
  push.updatePrefs('crew1', { jobs: false });
  const beforeFcm = fcmSent.length;
  await push.notifyNewJob('admin', { id: 'j2', staff: 'crew1', kind: 'install', at: '2026-12-29' }, 'admin');
  assert.equal(fcmSent.length, beforeFcm);

  // 7:00 AM PH daily schedule (2026-12-29T07:05:00+08:00 == 2026-12-28T23:05:00Z)
  const sevenAmPhMs = Date.parse('2026-12-28T23:05:00Z');
  const d1 = await push.runDailyScheduleCheck(sevenAmPhMs);
  assert.equal(d1.skipped, false);
  assert.equal(d1.usersNotified, 2); // admin & crew1 both have due items

  // Second check same day MUST skip (no duplicate 7 AM push)
  const d2 = await push.runDailyScheduleCheck(sevenAmPhMs + 60_000);
  assert.equal(d2.skipped, true);
  assert.equal(d2.reason, 'already_sent');
});

test('isp-push-service supports firebase-admin v14 modular API', async () => {
  const kv = new Map();
  const dbStore = {
    loadJSON: (k, d) => (kv.has(k) ? JSON.parse(kv.get(k)) : d),
    saveJSON: (k, v) => kv.set(k, JSON.stringify(v)),
  };

  const sent = [];
  const logs = [];
  const apps = [];
  const fakeAdminV14 = {
    getApps: () => apps,
    cert: (o) => ({ certObj: o }),
    initializeApp: (opts, name) => {
      const app = { name, opts };
      apps.push(app);
      return app;
    },
  };
  const fakeMessagingMod = {
    getMessaging: (app) => {
      assert.equal(app.name, 'isp-push');
      return {
        send: async (msg) => {
          sent.push(msg);
          return 'projects/test/messages/1';
        },
      };
    },
  };

  const push = createIspPushService({
    dbStore,
    loadUsers: () => [{ username: 'admin', role: 'admin', owner: 'admin', status: 'active' }],
    firebaseAdmin: fakeAdminV14,
    firebaseMessaging: fakeMessagingMod,
    env: { FIREBASE_SERVICE_ACCOUNT: JSON.stringify({ project_id: 'test-v14' }) },
    logger: (m) => logs.push(m),
  });

  assert.equal(push.registerDevice('admin', { platform: 'android', token: 'tok-v14' }).ok, true);
  assert.equal(push.getConfigForUser('admin').fcmEnabled, true);
  const res = await push.sendToUsers(['admin'], { title: 'Test', body: 'Hello' });
  assert.equal(res.sent, 1);
  assert.equal(res.failed, 0);
  assert.equal(sent.length, 1);
  assert.equal(sent[0].token, 'tok-v14');
  assert.equal(logs.length, 0);
});

test('permanent token never expires and supports per-device logout & password change revocation', async () => {
  const h = createHarness();
  const loginA = await h.call('POST', '/api/isp-app/login', { body: { username: 'admin', password: 'admin' } });
  const loginB = await h.call('POST', '/api/isp-app/login', { body: { username: 'admin', password: 'admin' } });
  assert.equal(loginA.status, 200);
  assert.equal(loginB.status, 200);
  const tokenA = loginA.body.data.token;
  const tokenB = loginB.body.data.token;
  assert.notEqual(tokenA, tokenB);

  // Advance clock by 10 years — both tokens stay valid!
  h.advanceMs(10 * 365 * 24 * 60 * 60 * 1000);
  const meA = await h.call('GET', '/api/isp-app/me', { token: tokenA });
  assert.equal(meA.status, 200);
  assert.equal(meA.body.data.permanent, true);
  assert.equal(meA.body.data.refreshedToken, undefined);

  // Logout device A revokes ONLY token A; device B stays signed in
  const logoutA = await h.call('POST', '/api/isp-app/logout', { token: tokenA });
  assert.equal(logoutA.status, 200);
  assert.equal((await h.call('GET', '/api/isp-app/me', { token: tokenA })).status, 401);
  assert.equal((await h.call('GET', '/api/isp-app/me', { token: tokenB })).status, 200);

  // Changing passwordHash revokes device B too
  const adminUser = h.users.find((u) => u.username === 'admin');
  adminUser.passwordHash = 'hash-admin-new';
  assert.equal((await h.call('GET', '/api/isp-app/me', { token: tokenB })).status, 401);
});

test('legacy non-permanent token auto-upgrades to permanent token on /api/isp-app/me', async () => {
  const h = createHarness();
  const crypto = require('crypto');
  const legacyPayload = Buffer.from(JSON.stringify({
    typ: 'isp-app',
    u: 'admin',
    pf: crypto.createHash('sha256').update('hash-admin').digest('hex').slice(0, 16),
    iat: 1_767_000_000_000,
    exp: 1_767_000_000_000 + 86_400_000,
  })).toString('base64').replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/g, '');
  const sig = crypto.createHmac('sha256', 'test-secret-key-123').update(legacyPayload).digest('base64')
    .replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/g, '');
  const legacyToken = `${legacyPayload}.${sig}`;

  const meRes = await h.call('GET', '/api/isp-app/me', { token: legacyToken });
  assert.equal(meRes.status, 200);
  const refreshed = meRes.body.data.refreshedToken;
  assert.ok(refreshed && refreshed !== legacyToken);

  // Advance 10 years: legacy fails, refreshed permanent token stays valid
  h.advanceMs(10 * 365 * 24 * 60 * 60 * 1000);
  assert.equal((await h.call('GET', '/api/isp-app/me', { token: legacyToken })).status, 401);
  assert.equal((await h.call('GET', '/api/isp-app/me', { token: refreshed })).status, 200);
});

test('Google Sign-In web exchange, native handoff polling, and role/status enforcement', async () => {
  const h = createHarness();
  h.users.find((u) => u.username === 'admin').email = 'owner@aranestech.com';
  h.users.find((u) => u.username === 'staff1').email = 'crew1@aranestech.com';
  h.users.find((u) => u.username === 'vendo1').email = 'cust@aranestech.com';

  // Config enabled
  const cfg = await h.call('GET', '/api/isp-app/google/config');
  assert.equal(cfg.status, 200);
  assert.equal(cfg.body.data.enabled, true);

  // Web exchange binds googleSub & is single-use
  const webCb = h.support.completeGoogleCallback({
    googleProfile: { sub: 'g-admin-1', email: 'owner@aranestech.com', name: 'Owner' },
  });
  assert.equal(webCb.ok, true);
  assert.equal(h.users.find((u) => u.username === 'admin').googleSub, 'g-admin-1');

  const ex1 = await h.call('POST', '/api/isp-app/google/exchange', { body: { code: webCb.code } });
  assert.equal(ex1.status, 200);
  assert.equal(ex1.body.data.user.username, 'admin');
  assert.ok(ex1.body.data.token);
  const ex2 = await h.call('POST', '/api/isp-app/google/exchange', { body: { code: webCb.code } });
  assert.equal(ex2.status, 401);

  // Native handoff polling
  const init = await h.call('POST', '/api/isp-app/google/init');
  assert.equal(init.status, 200);
  const { handoffId, pollSecret } = init.body.data;

  const pPending = await h.call('POST', '/api/isp-app/google/poll', { body: { handoffId, pollSecret } });
  assert.equal(pPending.status, 200);
  assert.equal(pPending.body.data.status, 'pending');

  const pBadSecret = await h.call('POST', '/api/isp-app/google/poll', { body: { handoffId, pollSecret: 'wrong-secret' } });
  assert.equal(pBadSecret.status, 401);

  const natCb = h.support.completeGoogleCallback({
    handoffId,
    googleProfile: { sub: 'g-staff-1', email: 'crew1@aranestech.com', name: 'Crew' },
  });
  assert.equal(natCb.ok, true);

  const pDone = await h.call('POST', '/api/isp-app/google/poll', { body: { handoffId, pollSecret } });
  assert.equal(pDone.status, 200);
  assert.equal(pDone.body.data.status, 'authenticated');
  assert.equal(pDone.body.data.user.username, 'staff1');
  assert.ok(pDone.body.data.token);

  // Reject customer / unlinked / disabled
  const custCb = h.support.completeGoogleCallback({
    googleProfile: { sub: 'g-cust', email: 'cust@aranestech.com', name: 'Cust' },
  });
  assert.equal(custCb.ok, false);
  const unknownCb = h.support.completeGoogleCallback({
    googleProfile: { sub: 'g-none', email: 'nobody@aranestech.com', name: 'Nobody' },
  });
  assert.equal(unknownCb.ok, false);
  h.users.find((u) => u.username === 'staff1').status = 'disabled';
  const initDis = await h.call('POST', '/api/isp-app/google/init');
  h.support.completeGoogleCallback({
    handoffId: initDis.body.data.handoffId,
    googleProfile: { sub: 'g-staff-1', email: 'crew1@aranestech.com', name: 'Crew' },
  });
  const pDis = await h.call('POST', '/api/isp-app/google/poll', {
    body: { handoffId: initDis.body.data.handoffId, pollSecret: initDis.body.data.pollSecret },
  });
  assert.equal(pDis.status, 200);
  assert.equal(pDis.body.data.status, 'error');
});

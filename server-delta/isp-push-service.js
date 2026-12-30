'use strict';

const fs = require('fs');

const KV_PUSH_SUBS = 'isp-push-subs';
const KV_PUSH_META = 'isp-push-meta';
const MAX_DEVICES_PER_TYPE = 10;
const PH_OFFSET_MS = 8 * 60 * 60 * 1000;

const DEFAULT_PREFS = {
  enabled: true,
  dailySchedule: true,
  jobs: true,
  payments: true,
  tickets: true,
};

function normalizePrefs(raw) {
  const src = raw && typeof raw === 'object' ? raw : {};
  return {
    enabled: src.enabled !== false,
    dailySchedule: src.dailySchedule !== false,
    jobs: src.jobs !== false,
    payments: src.payments !== false,
    tickets: src.tickets !== false,
  };
}

function getPhParts(ms) {
  const d = new Date(ms + PH_OFFSET_MS);
  const yyyy = d.getUTCFullYear();
  const mm = String(d.getUTCMonth() + 1).padStart(2, '0');
  const dd = String(d.getUTCDate()).padStart(2, '0');
  return {
    ymd: `${yyyy}-${mm}-${dd}`,
    hour: d.getUTCHours(),
    minute: d.getUTCMinutes(),
  };
}

function userHasAnyPrivilege(user, keys) {
  if (!user) return false;
  if (user.role === 'admin' || user.role === 'super-admin') return true;
  if (user.role !== 'staff') return false;
  const privs = Array.isArray(user.privileges) ? user.privileges : [];
  return keys.some((k) => privs.includes(k));
}

function userAllowedRouter(user, routerId) {
  if (!user) return false;
  if (user.role === 'admin' || user.role === 'super-admin') return true;
  if (!routerId) return false;
  return Array.isArray(user.routerPrivileges) && user.routerPrivileges.includes(routerId);
}

function createIspPushService(opts) {
  const {
    dbStore,
    loadUsers,
    staffPayBook,
    billingInfo,
    harvestInfo,
    loadAllBindingLists,
    rosDateToIso,
    isOverdueYmd,
    jobDone,
    now = () => Date.now(),
    firebaseAdmin = null,
    firebaseMessaging = null,
    webPush = null,
    env = process.env,
    logger = () => {},
  } = opts;

  let fcmMessaging = null;
  let fcmInitAttempted = false;
  let webPushReady = false;
  let webPushInitAttempted = false;
  let schedulerTimer = null;

  function ensureFcm() {
    if (fcmInitAttempted) return fcmMessaging;
    fcmInitAttempted = true;
    if (!firebaseAdmin) return null;
    const raw = String(env.FIREBASE_SERVICE_ACCOUNT || '').trim();
    if (!raw) return null;
    try {
      let certObj;
      if (raw.startsWith('{')) {
        certObj = JSON.parse(raw);
      } else if (fs.existsSync(raw)) {
        certObj = JSON.parse(fs.readFileSync(raw, 'utf8'));
      } else {
        return null;
      }
      const apps = typeof firebaseAdmin.getApps === 'function'
        ? firebaseAdmin.getApps()
        : (Array.isArray(firebaseAdmin.apps) ? firebaseAdmin.apps : []);
      const existing = apps.find((a) => a && a.name === 'isp-push');
      let app = existing;
      if (!app) {
        const certFn = typeof firebaseAdmin.cert === 'function'
          ? firebaseAdmin.cert
          : (firebaseAdmin.credential && typeof firebaseAdmin.credential.cert === 'function'
              ? firebaseAdmin.credential.cert.bind(firebaseAdmin.credential)
              : null);
        if (!certFn) {
          throw new Error('firebase-admin cert() API unavailable');
        }
        app = firebaseAdmin.initializeApp(
          { credential: certFn(certObj) },
          'isp-push'
        );
      }
      if (typeof app.messaging === 'function') {
        fcmMessaging = app.messaging();
      } else {
        const messagingMod = firebaseMessaging || require('firebase-admin/messaging');
        fcmMessaging = messagingMod.getMessaging(app);
      }
    } catch (err) {
      fcmMessaging = null;
      const reason = (err && err.message) ? String(err.message) : 'unknown error';
      logger(`isp-push: failed to initialize FCM: ${reason}`);
    }
    return fcmMessaging;
  }

  function ensureWebPush() {
    if (webPushInitAttempted) return webPushReady;
    webPushInitAttempted = true;
    if (!webPush) return false;
    const pub = String(env.VAPID_PUBLIC_KEY || '').trim();
    const priv = String(env.VAPID_PRIVATE_KEY || '').trim();
    const subject = String(env.VAPID_SUBJECT || 'mailto:admin@aranestech.com').trim();
    if (!pub || !priv) return false;
    try {
      webPush.setVapidDetails(subject, pub, priv);
      webPushReady = true;
    } catch (_e) {
      webPushReady = false;
      logger('isp-push: failed to initialize Web Push VAPID');
    }
    return webPushReady;
  }

  function loadSubs() {
    const raw = dbStore.loadJSON(KV_PUSH_SUBS, {});
    return raw && typeof raw === 'object' ? raw : {};
  }

  function saveSubs(all) {
    dbStore.saveJSON(KV_PUSH_SUBS, all);
  }

  function ensureEntry(all, username) {
    if (!all[username] || typeof all[username] !== 'object') {
      all[username] = {
        prefs: Object.assign({}, DEFAULT_PREFS),
        fcmTokens: [],
        webSubs: [],
      };
    } else {
      all[username].prefs = normalizePrefs(all[username].prefs);
      if (!Array.isArray(all[username].fcmTokens)) all[username].fcmTokens = [];
      if (!Array.isArray(all[username].webSubs)) all[username].webSubs = [];
    }
    return all[username];
  }

  function getConfigForUser(username) {
    const all = loadSubs();
    const entry = all[username];
    const prefs = entry ? normalizePrefs(entry.prefs) : Object.assign({}, DEFAULT_PREFS);
    const fcmCount = entry && Array.isArray(entry.fcmTokens) ? entry.fcmTokens.length : 0;
    const webCount = entry && Array.isArray(entry.webSubs) ? entry.webSubs.length : 0;
    return {
      vapidPublicKey: String(env.VAPID_PUBLIC_KEY || '').trim(),
      fcmEnabled: !!ensureFcm(),
      webPushEnabled: ensureWebPush(),
      prefs,
      deviceCount: fcmCount + webCount,
    };
  }

  function registerDevice(username, { platform, token, subscription } = {}) {
    if (!username) return { ok: false, error: 'Missing user.' };
    const all = loadSubs();
    const entry = ensureEntry(all, username);
    const cleanPlatform = String(platform || '').toLowerCase();

    if (cleanPlatform === 'android' || token) {
      const cleanToken = String(token || '').trim();
      if (!cleanToken) return { ok: false, error: 'Missing FCM token.' };
      entry.fcmTokens = entry.fcmTokens.filter((t) => t !== cleanToken);
      entry.fcmTokens.push(cleanToken);
      if (entry.fcmTokens.length > MAX_DEVICES_PER_TYPE) {
        entry.fcmTokens = entry.fcmTokens.slice(-MAX_DEVICES_PER_TYPE);
      }
      entry.prefs.enabled = true;
      saveSubs(all);
      return { ok: true, kind: 'fcm', count: entry.fcmTokens.length + entry.webSubs.length };
    }

    if (subscription && typeof subscription === 'object') {
      const endpoint = String(subscription.endpoint || '').trim();
      const keys = subscription.keys || {};
      const p256dh = String(keys.p256dh || subscription.p256dh || '').trim();
      const auth = String(keys.auth || subscription.auth || '').trim();
      if (!endpoint || !p256dh || !auth) {
        return { ok: false, error: 'Invalid Web Push subscription.' };
      }
      entry.webSubs = entry.webSubs.filter((s) => s && s.endpoint !== endpoint);
      entry.webSubs.push({
        endpoint,
        keys: { p256dh, auth },
        updatedAt: new Date(now()).toISOString(),
      });
      if (entry.webSubs.length > MAX_DEVICES_PER_TYPE) {
        entry.webSubs = entry.webSubs.slice(-MAX_DEVICES_PER_TYPE);
      }
      entry.prefs.enabled = true;
      saveSubs(all);
      return { ok: true, kind: 'web', count: entry.fcmTokens.length + entry.webSubs.length };
    }

    return { ok: false, error: 'Provide FCM token or Web Push subscription.' };
  }

  function unregisterDevice(username, { token, endpoint } = {}) {
    if (!username) return { ok: true };
    const all = loadSubs();
    const entry = all[username];
    if (!entry) return { ok: true };
    let changed = false;
    if (token && Array.isArray(entry.fcmTokens)) {
      const clean = String(token).trim();
      const next = entry.fcmTokens.filter((t) => t !== clean);
      if (next.length !== entry.fcmTokens.length) {
        entry.fcmTokens = next;
        changed = true;
      }
    }
    if (endpoint && Array.isArray(entry.webSubs)) {
      const clean = String(endpoint).trim();
      const next = entry.webSubs.filter((s) => s && s.endpoint !== clean);
      if (next.length !== entry.webSubs.length) {
        entry.webSubs = next;
        changed = true;
      }
    }
    if (changed) saveSubs(all);
    return { ok: true };
  }

  function updatePrefs(username, partial) {
    const all = loadSubs();
    const entry = ensureEntry(all, username);
    const p = partial && typeof partial === 'object' ? partial : {};
    for (const k of ['enabled', 'dailySchedule', 'jobs', 'payments', 'tickets']) {
      if (typeof p[k] === 'boolean') entry.prefs[k] = p[k];
    }
    saveSubs(all);
    return normalizePrefs(entry.prefs);
  }

  async function sendToUsers(usernames, { prefKey = '', title, body, url = '/isp-app/', tag = 'isp-general', data = {} }) {
    const uniqueUsers = [...new Set((usernames || []).map((u) => String(u || '').trim()).filter(Boolean))];
    if (!uniqueUsers.length) return { sent: 0, failed: 0, pruned: 0 };

    const all = loadSubs();
    const messaging = ensureFcm();
    const wpOk = ensureWebPush();
    let sent = 0;
    let failed = 0;
    let pruned = 0;
    let dirty = false;

    const strData = { url: String(url || '/isp-app/'), tag: String(tag || 'isp-general') };
    for (const [k, v] of Object.entries(data || {})) {
      strData[k] = String(v == null ? '' : v);
    }

    const jobs = [];
    for (const uname of uniqueUsers) {
      const entry = all[uname];
      if (!entry) continue;
      const prefs = normalizePrefs(entry.prefs);
      if (!prefs.enabled) continue;
      if (prefKey && prefs[prefKey] === false) continue;

      const fcmList = Array.isArray(entry.fcmTokens) ? entry.fcmTokens.slice() : [];
      if (messaging && fcmList.length) {
        for (const tok of fcmList) {
          jobs.push(
            messaging.send({
              token: tok,
              notification: { title: String(title || 'AranesTech ISP'), body: String(body || '') },
              android: {
                priority: 'high',
                notification: { channelId: 'aranestech_alerts', sound: 'default' },
              },
              data: strData,
            }).then(
              () => { sent += 1; },
              (err) => {
                failed += 1;
                const code = String((err && err.code) || '');
                logger(`isp-push: FCM send failed (${code || 'unknown'})`);
                if (
                  code.includes('registration-token-not-registered') ||
                  code.includes('invalid-registration-token') ||
                  code.includes('invalid-argument')
                ) {
                  entry.fcmTokens = (entry.fcmTokens || []).filter((t) => t !== tok);
                  pruned += 1;
                  dirty = true;
                }
              }
            )
          );
        }
      }

      const webList = Array.isArray(entry.webSubs) ? entry.webSubs.slice() : [];
      if (wpOk && webList.length) {
        const payload = JSON.stringify({
          title: String(title || 'AranesTech ISP'),
          body: String(body || ''),
          url: strData.url,
          tag: strData.tag,
          data: strData,
        });
        for (const sub of webList) {
          jobs.push(
            webPush.sendNotification(sub, payload).then(
              () => { sent += 1; },
              (err) => {
                failed += 1;
                const sc = Number(err && err.statusCode);
                logger(`isp-push: Web Push send failed (status=${Number.isFinite(sc) ? sc : 'unknown'})`);
                if (sc === 404 || sc === 410) {
                  entry.webSubs = (entry.webSubs || []).filter((s) => s && s.endpoint !== sub.endpoint);
                  pruned += 1;
                  dirty = true;
                }
              }
            )
          );
        }
      }
    }

    await Promise.all(jobs);
    if (dirty) saveSubs(all);
    return { sent, failed, pruned };
  }

  function recipientsForOwner(owner, staffPrivKeys) {
    const users = loadUsers() || [];
    const targets = [];
    for (const u of users) {
      if (!u || u.status === 'disabled' || u.status === 'pending') continue;
      if ((u.role === 'admin' || u.role === 'super-admin') && (u.username === owner || u.role === 'super-admin')) {
        targets.push(u.username);
      } else if (u.role === 'staff' && u.owner === owner && userHasAnyPrivilege(u, staffPrivKeys)) {
        targets.push(u.username);
      }
    }
    return [...new Set(targets)];
  }

  async function notifyNewJob(owner, job, actorUsername) {
    if (!job || !owner) return { sent: 0, failed: 0, pruned: 0 };
    const targets = [];
    if (job.staff && job.staff !== actorUsername) targets.push(job.staff);
    if (actorUsername !== owner) targets.push(owner);
    if (!targets.length && job.staff) targets.push(job.staff);
    const kindLabel = job.kind ? (job.kind[0].toUpperCase() + job.kind.slice(1)) : 'Trabaho';
    const unit = job.unit ? ` · ${job.unit}` : '';
    return sendToUsers(targets, {
      prefKey: 'jobs',
      title: `Bagong Trabaho: ${kindLabel}`,
      body: `${job.at || ''}${unit}${job.note ? ` — ${String(job.note).slice(0, 80)}` : ''}`.trim(),
      url: '/isp-app/',
      tag: `job-${job.id || 'new'}`,
      data: { type: 'new_job', jobId: job.id || '' },
    });
  }

  async function notifyNewPayment(owner, payment) {
    if (!owner || !payment) return { sent: 0, failed: 0, pruned: 0 };
    const targets = recipientsForOwner(owner, ['payments', 'customers', 'schedule']);
    const method = String(payment.method || '').toUpperCase();
    return sendToUsers(targets, {
      prefKey: 'payments',
      title: `Bagong Bayad: ${payment.customerName || payment.customerUsername}`,
      body: `₱${payment.amount} (${method}${payment.last4 ? ` *${payment.last4}` : ''}) — i-review sa Payments.`,
      url: '/isp-app/',
      tag: `pay-${payment.id || 'new'}`,
      data: { type: 'new_payment', paymentId: payment.id || '' },
    });
  }

  async function notifyNewTicket(owner, ticket, messageText, { isReply = false } = {}) {
    if (!owner || !ticket) return { sent: 0, failed: 0, pruned: 0 };
    const targets = recipientsForOwner(owner, ['support', 'issues']);
    const snippet = String(messageText || ticket.subject || '').slice(0, 100);
    return sendToUsers(targets, {
      prefKey: 'tickets',
      title: isReply ? 'Reply sa Support Ticket' : 'Bagong Support Ticket',
      body: `${ticket.customerName || ticket.customerUsername}: ${snippet}`,
      url: '/isp-app/',
      tag: `ticket-${ticket.id || 'new'}`,
      data: { type: 'ticket', ticketId: ticket.id || '' },
    });
  }

  function countDueForUser(user, todayYmd) {
    const owner = user.owner || user.username;
    const users = loadUsers() || [];
    const customers = users.filter(
      (u) =>
        u &&
        u.role === 'customer' &&
        u.owner === owner &&
        (u.status || 'active') === 'active' &&
        userAllowedRouter(user, u.routerId)
    );
    const bindingsAll = typeof loadAllBindingLists === 'function' ? (loadAllBindingLists() || {}) : {};
    let harvestDue = 0;
    let billingDue = 0;
    let unbindDue = 0;

    for (const c of customers) {
      const bi = typeof billingInfo === 'function' ? (billingInfo(c) || {}) : {};
      if (bi.nextDue && (bi.overdue || bi.nextDue <= todayYmd)) billingDue += 1;
      const hi = typeof harvestInfo === 'function' ? (harvestInfo(c) || {}) : {};
      if (hi.nextHarvest && (hi.harvestOverdue || hi.nextHarvest <= todayYmd)) harvestDue += 1;
      if (c.customerType === 'ipoe' && typeof rosDateToIso === 'function') {
        const bind = (bindingsAll[c.routerId] || []).find((x) => x && x.mac === c.linkRef);
        if (bind && !bind.permanent && bind.unbindAt) {
          const ymd = String(rosDateToIso(bind.unbindAt) || '').slice(0, 10);
          const overdue = typeof isOverdueYmd === 'function' ? isOverdueYmd(ymd) : ymd < todayYmd;
          if (ymd && (overdue || ymd <= todayYmd)) unbindDue += 1;
        }
      }
    }

    const book = typeof staffPayBook === 'function' ? (staffPayBook(owner) || {}) : {};
    const jobs = Array.isArray(book.jobs) ? book.jobs : [];
    let jobsDue = 0;
    for (const j of jobs) {
      if (typeof jobDone === 'function' ? jobDone(j) : !!j.done) continue;
      if (user.role === 'staff' && j.staff !== user.username) continue;
      const overdue = typeof isOverdueYmd === 'function' ? isOverdueYmd(j.at) : (j.at && j.at < todayYmd);
      if (overdue || j.at === todayYmd) jobsDue += 1;
    }

    return {
      harvestDue,
      jobsDue,
      billingDue,
      unbindDue,
      total: harvestDue + jobsDue + billingDue + unbindDue,
    };
  }

  async function runDailyScheduleCheck(overrideNowMs) {
    const ms = overrideNowMs !== undefined ? overrideNowMs : now();
    const ph = getPhParts(ms);
    if (ph.hour < 7 || ph.hour >= 12) return { skipped: true, reason: 'outside_window' };

    const meta = dbStore.loadJSON(KV_PUSH_META, {}) || {};
    if (meta.lastDailyPushYmd === ph.ymd) return { skipped: true, reason: 'already_sent' };

    meta.lastDailyPushYmd = ph.ymd;
    dbStore.saveJSON(KV_PUSH_META, meta);

    const subs = loadSubs();
    const users = loadUsers() || [];
    let sentTotal = 0;
    let usersNotified = 0;

    for (const uname of Object.keys(subs)) {
      const user = users.find((u) => u && u.username === uname && u.status !== 'disabled' && u.status !== 'pending');
      if (!user) continue;
      if (!['admin', 'super-admin', 'staff'].includes(user.role)) continue;
      const counts = countDueForUser(user, ph.ymd);
      if (counts.total === 0) continue;

      const parts = [];
      if (counts.harvestDue > 0) parts.push(`${counts.harvestDue} Harvest`);
      if (counts.jobsDue > 0) parts.push(`${counts.jobsDue} Trabaho`);
      if (counts.billingDue > 0) parts.push(`${counts.billingDue} Billing`);
      if (counts.unbindDue > 0) parts.push(`${counts.unbindDue} Unbind`);

      const r = await sendToUsers([uname], {
        prefKey: 'dailySchedule',
        title: `Schedule ngayon (${ph.ymd})`,
        body: `May ${counts.total} due/overdue: ${parts.join(', ')}.`,
        url: '/isp-app/',
        tag: `daily-${ph.ymd}`,
        data: { type: 'daily_schedule', ymd: ph.ymd },
      });
      if (r.sent > 0) {
        sentTotal += r.sent;
        usersNotified += 1;
      }
    }

    return { skipped: false, ymd: ph.ymd, usersNotified, sentTotal };
  }

  function startScheduler() {
    if (schedulerTimer) return;
    schedulerTimer = setInterval(() => {
      runDailyScheduleCheck().catch(() => {});
    }, 60 * 1000);
    if (typeof schedulerTimer.unref === 'function') schedulerTimer.unref();
  }

  return {
    getConfigForUser,
    registerDevice,
    unregisterDevice,
    updatePrefs,
    sendToUsers,
    notifyNewJob,
    notifyNewPayment,
    notifyNewTicket,
    runDailyScheduleCheck,
    startScheduler,
  };
}

module.exports = {
  createIspPushService,
  normalizePrefs,
  getPhParts,
  DEFAULT_PREFS,
};

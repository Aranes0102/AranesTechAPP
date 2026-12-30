'use strict';

const crypto = require('crypto');

const KV_SOA_SETTINGS_KEY = 'isp-soa-settings';
const KV_SOA_RECORDS_KEY = 'isp-soa-records';
const KV_SOA_SEQ_KEY = 'isp-soa-seq';
const MAX_RECORDS_PER_OWNER = 300;
const MAX_LOGO_DATA_URL_LEN = 260 * 1024;
const VALID_SERVICES = new Set(['ipoe', 'pppoe', 'vpn']);
const FORBIDDEN_PREFIXES = new Set(['OR', 'O.R', 'O.R.', 'OFFICIAL']);

const DEFAULT_DISCLAIMER =
  'This is a computer-generated Statement of Account / Payment Acknowledgement and is not an Official BIR Receipt.';

const DEFAULT_TEMPLATES = {
  ipoe: {
    subject: 'Payment Acknowledgement ({{soaNo}}) - {{ispName}}',
    thankYou:
      'Maraming salamat {{customerName}} sa iyong bayad na {{amount}} para sa iyong IPoE Internet! Natanggap at na-approve na ito.',
    extraNote: '',
  },
  pppoe: {
    subject: 'Payment Acknowledgement ({{soaNo}}) - {{ispName}}',
    thankYou:
      'Maraming salamat {{customerName}} sa iyong bayad na {{amount}} para sa iyong PPPoE Internet! Natanggap at na-approve na ito.',
    extraNote: '',
  },
  vpn: {
    subject: 'VPN Top-Up Acknowledgement ({{soaNo}}) - {{ispName}}',
    thankYou:
      'Maraming salamat {{customerName}} sa pag-topup ng {{amount}} (+{{creditsAdded}} credits) sa AranesTech VPN! Ang bagong balanse mo ay {{creditsBalance}} credits.',
    extraNote: '',
  },
};

function clampStr(v, maxLen, fallback = '') {
  const s = v === undefined || v === null ? String(fallback) : String(v);
  return s.trim().slice(0, maxLen);
}

function escapeXml(str) {
  return String(str || '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&apos;');
}

function escapeHtml(str) {
  return String(str || '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

function sanitizePrefix(raw) {
  const cleaned = String(raw || 'SOA')
    .toUpperCase()
    .replace(/[^A-Z0-9-]/g, '')
    .slice(0, 10);
  if (cleaned.length < 2) return 'SOA';
  if (FORBIDDEN_PREFIXES.has(cleaned) || /^OR\b/.test(cleaned)) {
    return 'SOA';
  }
  return cleaned;
}

function sanitizeDocTitle(raw) {
  const t = clampStr(raw, 80, 'PAYMENT ACKNOWLEDGEMENT / SOA');
  if (!t) return 'PAYMENT ACKNOWLEDGEMENT / SOA';
  // Prevent accidental BIR "Official Receipt" wording
  if (/official\s+receipt/i.test(t)) {
    return t.replace(/official\s+receipt/gi, 'Payment Acknowledgement');
  }
  return t;
}

function formatMoney(val) {
  const n = Number(val);
  if (!Number.isFinite(n)) return 'PHP 0.00';
  return `PHP ${n.toLocaleString('en-PH', {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  })}`;
}

function formatManilaDate(isoOrMs) {
  const d = isoOrMs ? new Date(isoOrMs) : new Date();
  if (Number.isNaN(d.getTime())) return '';
  try {
    return d.toLocaleString('en-PH', {
      timeZone: 'Asia/Manila',
      year: 'numeric',
      month: 'short',
      day: '2-digit',
      hour: '2-digit',
      minute: '2-digit',
      hour12: true,
    });
  } catch (_e) {
    return d.toISOString().replace('T', ' ').slice(0, 16);
  }
}

function manilaYmd(ms) {
  const d = new Date(ms);
  const ph = new Date(d.getTime() + 8 * 60 * 60 * 1000);
  const y = ph.getUTCFullYear();
  const m = String(ph.getUTCMonth() + 1).padStart(2, '0');
  const day = String(ph.getUTCDate()).padStart(2, '0');
  return `${y}${m}${day}`;
}

function wrapText(text, maxChars) {
  const out = [];
  const paragraphs = String(text || '').replace(/\r/g, '').split('\n');
  for (const para of paragraphs) {
    const trimmed = para.trim();
    if (!trimmed) {
      out.push('');
      continue;
    }
    const words = trimmed.split(/\s+/);
    let line = '';
    for (const w of words) {
      if (!line) {
        line = w.length > maxChars ? w.slice(0, maxChars) : w;
      } else if ((line + ' ' + w).length <= maxChars) {
        line += ' ' + w;
      } else {
        out.push(line);
        line = w.length > maxChars ? w.slice(0, maxChars) : w;
      }
    }
    if (line) out.push(line);
  }
  return out;
}

function kvLine(label, value, width = 32) {
  const l = String(label || '');
  const v = String(value || '');
  const minGap = 1;
  if (l.length + v.length + minGap <= width) {
    return l + ' '.repeat(width - l.length - v.length) + v;
  }
  const avail = Math.max(4, width - l.length - 1);
  return `${l} ${v.slice(0, avail)}`;
}

function renderTemplate(templateStr, ctx) {
  return String(templateStr || '').replace(/\{\{\s*([a-zA-Z0-9_]+)\s*\}\}/g, (_m, key) => {
    const v = ctx[key];
    return v === undefined || v === null ? '' : String(v);
  });
}

function serviceLabel(serviceType) {
  if (serviceType === 'ipoe') return 'IPoE Internet';
  if (serviceType === 'pppoe') return 'PPPoE Internet';
  if (serviceType === 'vpn') return 'VPN Credit Top-Up';
  return 'ISP Service';
}

function buildTemplateContext(record, settings) {
  const creditsAdded = Number(record.creditsAdded || 0);
  const creditsBalance = record.creditsBalance !== undefined && record.creditsBalance !== null
    ? Number(record.creditsBalance)
    : null;
  const daysLeft = record.daysLeft !== undefined && record.daysLeft !== null && record.daysLeft !== ''
    ? `${record.daysLeft} days`
    : '—';
  return {
    ispName: settings.ispName || 'AranesTech ISP',
    customerName: record.customerName || record.customerUsername || 'Customer',
    accountName: record.customerUsername || record.customerEmail || '',
    soaNo: record.soaNo || '',
    amount: formatMoney(record.amount),
    serviceType: serviceLabel(record.serviceType),
    planLabel: record.planLabel || serviceLabel(record.serviceType),
    method: String(record.method || 'gcash').toUpperCase(),
    refNo: record.refNo || '—',
    balance: formatMoney(record.balance || 0),
    nextDue: record.nextDue || '—',
    creditsAdded: creditsAdded > 0 ? creditsAdded.toLocaleString('en-PH') : '0',
    creditsBalance: creditsBalance !== null ? creditsBalance.toLocaleString('en-PH') : '0',
    daysLeft,
    datePaid: formatManilaDate(record.paidAt),
  };
}

function sanitizeLogoDataUrl(raw) {
  const s = String(raw || '').trim();
  if (!s) return '';
  if (s.length > MAX_LOGO_DATA_URL_LEN) return '';
  if (!/^data:image\/(png|jpeg|jpg|webp);base64,[A-Za-z0-9+/=]+$/.test(s)) return '';
  return s;
}

function buildMinimalFallbackPdf(lines) {
  // Minimal valid single-page PDF fallback used only when pdfkit is unavailable in local unit tests.
  const escPdf = (s) =>
    String(s || '')
      .replace(/[^\x20-\x7E]/g, '')
      .replace(/\\/g, '\\\\')
      .replace(/\(/g, '\\(')
      .replace(/\)/g, '\\)');
  const cmds = ['BT', '/F1 11 Tf', '50 780 Td', '15 TL'];
  for (const line of lines.slice(0, 45)) {
    cmds.push(`(${escPdf(line)}) Tj T*`);
  }
  cmds.push('ET');
  const stream = cmds.join('\n');
  const objects = [
    '1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj',
    '2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj',
    '3 0 obj << /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >> endobj',
    `4 0 obj << /Length ${Buffer.byteLength(stream)} >> stream\n${stream}\nendstream endobj`,
    '5 0 obj << /Type /Font /Subtype /Type1 /BaseFont /Helvetica >> endobj',
  ];
  let out = '%PDF-1.4\n';
  const offsets = [0];
  for (const obj of objects) {
    offsets.push(Buffer.byteLength(out));
    out += obj + '\n';
  }
  const xrefOffset = Buffer.byteLength(out);
  out += `xref\n0 ${objects.length + 1}\n0000000000 65535 f \n`;
  for (let i = 1; i < offsets.length; i += 1) {
    out += `${String(offsets[i]).padStart(10, '0')} 00000 n \n`;
  }
  out += `trailer << /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n${xrefOffset}\n%%EOF\n`;
  return Buffer.from(out, 'utf8');
}

function createIspSoaService(opts) {
  const {
    dbStore,
    loadUsers = () => [],
    loadAdminPayConfigAll = () => ({}),
    billingInfo = null,
    vpnBuod = null,
    sendEmailWithAttachment = null,
    pdfkit = undefined,
    sharp = undefined,
    now = () => Date.now(),
  } = opts || {};

  function resolvePdfKit() {
    if (pdfkit !== undefined) return pdfkit;
    try {
      return require('pdfkit');
    } catch (_e) {
      return null;
    }
  }

  function resolveSharp() {
    if (sharp !== undefined) return sharp;
    try {
      return require('sharp');
    } catch (_e) {
      return null;
    }
  }

  function loadSettingsAll() {
    const raw = dbStore.loadJSON(KV_SOA_SETTINGS_KEY, {});
    return raw && typeof raw === 'object' ? raw : {};
  }

  function saveSettingsAll(all) {
    dbStore.saveJSON(KV_SOA_SETTINGS_KEY, all);
  }

  function loadRecordsAll() {
    const raw = dbStore.loadJSON(KV_SOA_RECORDS_KEY, {});
    return raw && typeof raw === 'object' ? raw : {};
  }

  function saveRecordsAll(all) {
    dbStore.saveJSON(KV_SOA_RECORDS_KEY, all);
  }

  function nextSoaNumber(prefix) {
    const seqAll = dbStore.loadJSON(KV_SOA_SEQ_KEY, {});
    const map = seqAll && typeof seqAll === 'object' ? seqAll : {};
    const ymd = manilaYmd(now());
    const n = (Number(map[ymd]) || 0) + 1;
    map[ymd] = n;
    // Retain only recent 60 days of counters
    const keys = Object.keys(map).sort();
    if (keys.length > 60) {
      for (const k of keys.slice(0, keys.length - 60)) delete map[k];
    }
    dbStore.saveJSON(KV_SOA_SEQ_KEY, map);
    return `${sanitizePrefix(prefix)}-${ymd}-${String(n).padStart(4, '0')}`;
  }

  function defaultSettingsForOwner(owner) {
    const payCfg = (loadAdminPayConfigAll() || {})[owner] || {};
    return {
      ispName: clampStr(payCfg.displayName, 80, 'AranesTech ISP') || 'AranesTech ISP',
      address: '',
      contact: clampStr(payCfg.customerGcash || payCfg.gcash || '', 80, ''),
      logoDataUrl: sanitizeLogoDataUrl(payCfg.logoDataUrl || ''),
      documentTitle: 'PAYMENT ACKNOWLEDGEMENT / SOA',
      soaPrefix: 'SOA',
      disclaimer: DEFAULT_DISCLAIMER,
      autoSend: {
        gcash: true,
        vpnTopup: true,
        paymongo: false,
        cash: false,
      },
      fields: {
        showPlan: true,
        showMethodRef: true,
        showAmount: true,
        showBalance: true,
        showNextDue: true,
        showCredits: true,
        showProcessedBy: true,
        showDisclaimer: true,
      },
      templates: {
        ipoe: Object.assign({}, DEFAULT_TEMPLATES.ipoe),
        pppoe: Object.assign({}, DEFAULT_TEMPLATES.pppoe),
        vpn: Object.assign({}, DEFAULT_TEMPLATES.vpn),
      },
      updatedAt: '',
    };
  }

  function normalizeSettings(raw, fallback) {
    const base = fallback || defaultSettingsForOwner('');
    const s = raw && typeof raw === 'object' ? raw : {};
    const auto = s.autoSend && typeof s.autoSend === 'object' ? s.autoSend : {};
    const fld = s.fields && typeof s.fields === 'object' ? s.fields : {};
    const tpl = s.templates && typeof s.templates === 'object' ? s.templates : {};
    const pickTpl = (key) => {
      const t = tpl[key] && typeof tpl[key] === 'object' ? tpl[key] : {};
      const def = base.templates[key] || DEFAULT_TEMPLATES[key];
      return {
        subject: clampStr(t.subject, 140, def.subject) || def.subject,
        thankYou: clampStr(t.thankYou, 800, def.thankYou) || def.thankYou,
        extraNote: clampStr(t.extraNote, 400, def.extraNote || ''),
      };
    };
    return {
      ispName: clampStr(s.ispName, 80, base.ispName) || base.ispName,
      address: clampStr(s.address, 160, base.address),
      contact: clampStr(s.contact, 80, base.contact),
      logoDataUrl:
        s.logoDataUrl === ''
          ? ''
          : sanitizeLogoDataUrl(s.logoDataUrl !== undefined ? s.logoDataUrl : base.logoDataUrl),
      documentTitle: sanitizeDocTitle(s.documentTitle !== undefined ? s.documentTitle : base.documentTitle),
      soaPrefix: sanitizePrefix(s.soaPrefix !== undefined ? s.soaPrefix : base.soaPrefix),
      disclaimer: clampStr(
        s.disclaimer !== undefined ? s.disclaimer : base.disclaimer,
        300,
        DEFAULT_DISCLAIMER
      ),
      autoSend: {
        gcash: auto.gcash !== undefined ? Boolean(auto.gcash) : base.autoSend.gcash,
        vpnTopup: auto.vpnTopup !== undefined ? Boolean(auto.vpnTopup) : base.autoSend.vpnTopup,
        paymongo: auto.paymongo !== undefined ? Boolean(auto.paymongo) : base.autoSend.paymongo,
        cash: auto.cash !== undefined ? Boolean(auto.cash) : base.autoSend.cash,
      },
      fields: {
        showPlan: fld.showPlan !== undefined ? Boolean(fld.showPlan) : base.fields.showPlan,
        showMethodRef: fld.showMethodRef !== undefined ? Boolean(fld.showMethodRef) : base.fields.showMethodRef,
        showAmount: fld.showAmount !== undefined ? Boolean(fld.showAmount) : base.fields.showAmount,
        showBalance: fld.showBalance !== undefined ? Boolean(fld.showBalance) : base.fields.showBalance,
        showNextDue: fld.showNextDue !== undefined ? Boolean(fld.showNextDue) : base.fields.showNextDue,
        showCredits: fld.showCredits !== undefined ? Boolean(fld.showCredits) : base.fields.showCredits,
        showProcessedBy:
          fld.showProcessedBy !== undefined ? Boolean(fld.showProcessedBy) : base.fields.showProcessedBy,
        showDisclaimer:
          fld.showDisclaimer !== undefined ? Boolean(fld.showDisclaimer) : base.fields.showDisclaimer,
      },
      templates: {
        ipoe: pickTpl('ipoe'),
        pppoe: pickTpl('pppoe'),
        vpn: pickTpl('vpn'),
      },
      updatedAt: clampStr(s.updatedAt, 40, base.updatedAt || ''),
    };
  }

  function getSettings(owner) {
    const def = defaultSettingsForOwner(owner);
    const saved = loadSettingsAll()[owner];
    if (!saved) return def;
    return normalizeSettings(saved, def);
  }

  function saveSettings(owner, input) {
    if (!owner) throw new Error('Walang owner account.');
    const rawPrefix = String((input && input.soaPrefix) || 'SOA').trim().toUpperCase();
    if (FORBIDDEN_PREFIXES.has(rawPrefix) || /^OR\b/.test(rawPrefix)) {
      const err = new Error('Hindi pinapayagan ang "OR" prefix para iwas BIR issue. Gamitin ang SOA o ACK.');
      err.status = 400;
      throw err;
    }
    const all = loadSettingsAll();
    const current = getSettings(owner);
    const next = normalizeSettings(input, current);
    next.updatedAt = new Date(now()).toISOString();
    all[owner] = next;
    saveSettingsAll(all);
    return next;
  }

  function listRecords(owner, { serviceType = '', q = '', limit = 150 } = {}) {
    const all = loadRecordsAll();
    let list = Array.isArray(all[owner]) ? all[owner].slice() : [];
    const svc = String(serviceType || '').trim().toLowerCase();
    if (svc && svc !== 'all' && VALID_SERVICES.has(svc)) {
      list = list.filter((r) => r && r.serviceType === svc);
    }
    const query = String(q || '').trim().toLowerCase();
    if (query) {
      list = list.filter((r) => {
        if (!r) return false;
        return (
          String(r.soaNo || '').toLowerCase().includes(query) ||
          String(r.customerName || '').toLowerCase().includes(query) ||
          String(r.customerUsername || '').toLowerCase().includes(query) ||
          String(r.customerEmail || '').toLowerCase().includes(query) ||
          String(r.refNo || '').toLowerCase().includes(query)
        );
      });
    }
    return list.slice(0, Math.max(1, Math.min(300, Number(limit) || 150)));
  }

  function getRecord(owner, recordId) {
    const all = loadRecordsAll();
    const list = Array.isArray(all[owner]) ? all[owner] : [];
    return list.find((r) => r && r.id === recordId) || null;
  }

  function findRecordByPaymentId(owner, paymentId) {
    if (!paymentId) return null;
    const all = loadRecordsAll();
    const list = Array.isArray(all[owner]) ? all[owner] : [];
    return list.find((r) => r && r.paymentId === String(paymentId)) || null;
  }

  function upsertRecord(owner, record) {
    const all = loadRecordsAll();
    const list = Array.isArray(all[owner]) ? all[owner].slice() : [];
    const idx = list.findIndex((r) => r && r.id === record.id);
    if (idx >= 0) {
      list[idx] = record;
    } else {
      list.unshift(record);
    }
    all[owner] = list.slice(0, MAX_RECORDS_PER_OWNER);
    saveRecordsAll(all);
    return record;
  }

  function buildSampleRecord(owner, serviceType = 'pppoe') {
    const svc = VALID_SERVICES.has(serviceType) ? serviceType : 'pppoe';
    const settings = getSettings(owner);
    const paidAt = new Date(now()).toISOString();
    if (svc === 'vpn') {
      return {
        id: 'sample-vpn',
        paymentId: 'sample-vpn',
        owner,
        soaNo: `${settings.soaPrefix}-${manilaYmd(now())}-0001`,
        serviceType: 'vpn',
        channel: 'vpn_gcash',
        customerUsername: 'demo.vpn',
        customerName: 'Juan Dela Cruz',
        customerEmail: 'juan@example.com',
        planLabel: 'VPN Credit Top-Up',
        method: 'gcash',
        refNo: '123456789012',
        amount: 100,
        balance: 0,
        nextDue: '',
        creditsAdded: 1500,
        creditsBalance: 1620,
        daysLeft: 270,
        processedBy: 'Admin',
        paidAt,
        emailStatus: 'preview',
        emailSentAt: '',
        emailError: '',
      };
    }
    return {
      id: `sample-${svc}`,
      paymentId: `sample-${svc}`,
      owner,
      soaNo: `${settings.soaPrefix}-${manilaYmd(now())}-0001`,
      serviceType: svc,
      channel: 'gcash',
      customerUsername: svc === 'ipoe' ? 'ipoe_juan' : 'pppoe_juan',
      customerName: 'Juan Dela Cruz',
      customerEmail: 'juan@example.com',
      planLabel: svc === 'ipoe' ? 'IPoE Plan 999' : 'PPPoE Plan 1299',
      method: 'gcash',
      refNo: '****5678',
      amount: svc === 'ipoe' ? 999 : 1299,
      balance: 0,
      nextDue: '2027-01-30',
      creditsAdded: 0,
      creditsBalance: null,
      daysLeft: '',
      processedBy: 'Admin',
      paidAt,
      emailStatus: 'preview',
      emailSentAt: '',
      emailError: '',
    };
  }

  function buildDetailRows(record, settings) {
    const f = settings.fields || {};
    const rows = [
      ['SOA / Ref #', record.soaNo || ''],
      ['Date Paid', formatManilaDate(record.paidAt)],
      ['Customer', record.customerName || record.customerUsername || ''],
    ];
    if (record.customerUsername && record.customerUsername !== record.customerName) {
      rows.push(['Account', record.customerUsername]);
    }
    if (f.showPlan) {
      rows.push(['Service', record.planLabel || serviceLabel(record.serviceType)]);
    }
    if (f.showMethodRef) {
      const m = String(record.method || 'gcash').toUpperCase();
      const ref = record.refNo ? ` (${record.refNo})` : '';
      rows.push(['Method', `${m}${ref}`]);
    }
    if (f.showAmount) {
      rows.push(['Amount Paid', formatMoney(record.amount)]);
    }
    if (record.serviceType === 'vpn' && f.showCredits) {
      if (Number(record.creditsAdded || 0) > 0) {
        rows.push(['Credits +', `+${Number(record.creditsAdded).toLocaleString('en-PH')} credits`]);
      }
      if (record.creditsBalance !== undefined && record.creditsBalance !== null) {
        const dTxt =
          record.daysLeft !== undefined && record.daysLeft !== null && record.daysLeft !== ''
            ? ` (~${record.daysLeft}d)`
            : '';
        rows.push(['Balance', `${Number(record.creditsBalance).toLocaleString('en-PH')} cr${dTxt}`]);
      }
    } else {
      if (f.showBalance) {
        rows.push(['Balance', formatMoney(record.balance || 0)]);
      }
      if (f.showNextDue && record.nextDue) {
        rows.push(['Next Due', String(record.nextDue)]);
      }
    }
    if (f.showProcessedBy && record.processedBy) {
      rows.push(['Processed By', String(record.processedBy)]);
    }
    return rows;
  }

  function buildThermalTextLines(record, settingsInput) {
    const settings = settingsInput || getSettings(record.owner);
    const tpl = (settings.templates && settings.templates[record.serviceType]) || DEFAULT_TEMPLATES.pppoe;
    const ctx = buildTemplateContext(record, settings);
    const lines = [];
    const push = (text, optsObj = {}) =>
      lines.push({
        text: String(text || ''),
        align: optsObj.align || 'left',
        bold: Boolean(optsObj.bold),
        doubleHeight: Boolean(optsObj.doubleHeight),
      });

    push(settings.ispName || 'AranesTech ISP', { align: 'center', bold: true, doubleHeight: true });
    if (settings.address) {
      for (const l of wrapText(settings.address, 32)) push(l, { align: 'center' });
    }
    if (settings.contact) push(settings.contact, { align: 'center' });
    push('================================', { align: 'center' });
    for (const l of wrapText(settings.documentTitle || 'PAYMENT ACKNOWLEDGEMENT / SOA', 32)) {
      push(l, { align: 'center', bold: true });
    }
    push('--------------------------------', { align: 'center' });

    const rows = buildDetailRows(record, settings);
    for (const [k, v] of rows) {
      const isAmount = k === 'Amount Paid';
      push(kvLine(k, v, 32), { bold: isAmount });
    }

    push('--------------------------------', { align: 'center' });
    const ty = renderTemplate(tpl.thankYou, ctx);
    for (const l of wrapText(ty, 32)) {
      push(l, { align: 'center' });
    }
    if (tpl.extraNote) {
      push('');
      for (const l of wrapText(renderTemplate(tpl.extraNote, ctx), 32)) {
        push(l, { align: 'center' });
      }
    }
    if (settings.fields && settings.fields.showDisclaimer && settings.disclaimer) {
      push('--------------------------------', { align: 'center' });
      for (const l of wrapText(settings.disclaimer, 32)) {
        push(l, { align: 'center' });
      }
    }
    push('================================', { align: 'center' });
    return lines;
  }

  async function generateA4PdfBuffer(record, settingsInput) {
    const settings = settingsInput || getSettings(record.owner);
    const tpl = (settings.templates && settings.templates[record.serviceType]) || DEFAULT_TEMPLATES.pppoe;
    const ctx = buildTemplateContext(record, settings);
    const rows = buildDetailRows(record, settings);
    const thankYou = renderTemplate(tpl.thankYou, ctx);
    const extraNote = tpl.extraNote ? renderTemplate(tpl.extraNote, ctx) : '';

    const PDFDocument = resolvePdfKit();
    if (!PDFDocument) {
      const fallbackLines = [
        settings.ispName,
        settings.address,
        settings.contact,
        '----------------------------------------',
        settings.documentTitle,
        ...rows.map(([k, v]) => `${k}: ${v}`),
        '----------------------------------------',
        ...wrapText(thankYou, 72),
        ...(extraNote ? ['', ...wrapText(extraNote, 72)] : []),
        '',
        ...(settings.fields.showDisclaimer ? wrapText(settings.disclaimer, 72) : []),
      ].filter((x) => x !== undefined);
      return buildMinimalFallbackPdf(fallbackLines);
    }

    return new Promise((resolve, reject) => {
      const doc = new PDFDocument({ size: 'A4', margin: 48 });
      const chunks = [];
      doc.on('data', (c) => chunks.push(c));
      doc.on('end', () => resolve(Buffer.concat(chunks)));
      doc.on('error', reject);

      // Header bar
      let topY = 48;
      if (settings.logoDataUrl) {
        try {
          const b64 = settings.logoDataUrl.split(',')[1];
          if (b64) {
            doc.image(Buffer.from(b64, 'base64'), 48, topY, { fit: [64, 64] });
          }
        } catch (_e) {
          // Ignore malformed logo image safely
        }
      }

      const headerX = settings.logoDataUrl ? 124 : 48;
      doc.fillColor('#0f172a').font('Helvetica-Bold').fontSize(18).text(settings.ispName, headerX, topY);
      doc.font('Helvetica').fontSize(10).fillColor('#475569');
      if (settings.address) doc.text(settings.address, headerX);
      if (settings.contact) doc.text(settings.contact, headerX);

      // Right-aligned SOA badge
      doc.fillColor('#0f766e').font('Helvetica-Bold').fontSize(11)
        .text(settings.documentTitle, 320, topY, { width: 227, align: 'right' });
      doc.fillColor('#334155').font('Helvetica').fontSize(10)
        .text(record.soaNo || '', 320, topY + 20, { width: 227, align: 'right' });

      topY = Math.max(doc.y, topY + 72) + 12;
      doc.moveTo(48, topY).lineTo(547, topY).strokeColor('#cbd5e1').lineWidth(1).stroke();
      topY += 18;

      // Amount Paid highlight box
      if (settings.fields.showAmount) {
        doc.roundedRect(48, topY, 499, 62, 8).fillColor('#f0fdfa').fill();
        doc.roundedRect(48, topY, 499, 62, 8).strokeColor('#99f6e4').lineWidth(1).stroke();
        doc.fillColor('#0f766e').font('Helvetica-Bold').fontSize(9)
          .text('AMOUNT PAID (ACKNOWLEDGED)', 64, topY + 13);
        doc.fillColor('#0f172a').font('Helvetica-Bold').fontSize(22)
          .text(formatMoney(record.amount), 64, topY + 27);
        doc.fillColor('#0f766e').font('Helvetica-Bold').fontSize(10)
          .text('PAID / APPROVED', 360, topY + 24, { width: 170, align: 'right' });
        topY += 80;
      }

      // Details Table
      doc.fillColor('#0f172a').font('Helvetica-Bold').fontSize(11).text('Payment Details', 48, topY);
      topY = doc.y + 8;
      for (let i = 0; i < rows.length; i += 1) {
        const [label, value] = rows[i];
        if (i % 2 === 0) {
          doc.rect(48, topY, 499, 24).fillColor('#f8fafc').fill();
        }
        doc.fillColor('#475569').font('Helvetica').fontSize(10).text(label, 60, topY + 7, { width: 170 });
        doc.fillColor('#0f172a').font('Helvetica-Bold').fontSize(10)
          .text(String(value || ''), 240, topY + 7, { width: 295, align: 'right' });
        topY += 24;
      }

      topY += 20;
      // Thank-You message box
      doc.roundedRect(48, topY, 499, 86, 8).fillColor('#f8fafc').fill();
      doc.roundedRect(48, topY, 499, 86, 8).strokeColor('#e2e8f0').lineWidth(1).stroke();
      doc.fillColor('#0f172a').font('Helvetica-Bold').fontSize(10).text('Mensahe / Pasasalamat', 64, topY + 14);
      doc.fillColor('#334155').font('Helvetica').fontSize(10.5)
        .text(thankYou, 64, topY + 32, { width: 467, lineGap: 3 });

      let noteY = topY + 100;
      if (extraNote) {
        doc.fillColor('#475569').font('Helvetica-Oblique').fontSize(9.5)
          .text(extraNote, 48, noteY, { width: 499 });
        noteY = doc.y + 18;
      }

      if (settings.fields.showDisclaimer && settings.disclaimer) {
        const footY = Math.max(noteY + 20, 740);
        doc.moveTo(48, footY).lineTo(547, footY).strokeColor('#e2e8f0').lineWidth(1).stroke();
        doc.fillColor('#64748b').font('Helvetica').fontSize(8.5)
          .text(settings.disclaimer, 48, footY + 10, { width: 499, align: 'center' });
      }

      doc.end();
    });
  }

  async function generateThermalPngBuffer(record, settingsInput) {
    const settings = settingsInput || getSettings(record.owner);
    const lines = buildThermalTextLines(record, settings);
    const width = 384;
    const padX = 14;
    let y = 20;

    const svgNodes = [];
    // Include optional logo centered at top
    if (settings.logoDataUrl) {
      svgNodes.push(
        `<image href="${escapeXml(settings.logoDataUrl)}" x="${Math.round((width - 88) / 2)}" y="${y}" width="88" height="88" preserveAspectRatio="xMidYMid meet"/>`
      );
      y += 96;
    }

    for (const l of lines) {
      const fontSize = l.doubleHeight ? 22 : 16;
      const lineStep = l.doubleHeight ? 28 : 22;
      if (!l.text) {
        y += 10;
        continue;
      }
      const weight = l.bold ? '700' : '500';
      let x = padX;
      let anchor = 'start';
      if (l.align === 'center') {
        x = Math.round(width / 2);
        anchor = 'middle';
      } else if (l.align === 'right') {
        x = width - padX;
        anchor = 'end';
      }
      svgNodes.push(
        `<text x="${x}" y="${y + fontSize}" font-family="DejaVu Sans Mono, Courier New, monospace" font-size="${fontSize}" font-weight="${weight}" text-anchor="${anchor}" fill="#000000">${escapeXml(l.text)}</text>`
      );
      y += lineStep;
    }

    const height = y + 28;
    const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}" viewBox="0 0 ${width} ${height}"><rect width="100%" height="100%" fill="#ffffff"/>${svgNodes.join('')}</svg>`;
    const sharpLib = resolveSharp();
    if (!sharpLib) {
      return Buffer.from(svg, 'utf8');
    }
    return sharpLib(Buffer.from(svg))
      .flatten({ background: '#ffffff' })
      .grayscale()
      .png()
      .toBuffer();
  }

  function buildEmailHtml(record, settings, thankYou, extraNote) {
    const rows = buildDetailRows(record, settings);
    const trs = rows
      .map(
        ([k, v]) =>
          `<tr><td style="padding:8px 10px;border-bottom:1px solid #e2e8f0;color:#475569;font-size:13px;">${escapeHtml(k)}</td>` +
          `<td style="padding:8px 10px;border-bottom:1px solid #e2e8f0;color:#0f172a;font-weight:600;font-size:13px;text-align:right;">${escapeHtml(v)}</td></tr>`
      )
      .join('');
    return (
      `<div style="font-family:-apple-system,BlinkMacSystemFont,Segoe UI,Roboto,sans-serif;max-width:560px;margin:0 auto;padding:24px;color:#0f172a;">` +
      `<h2 style="margin:0 0 4px;font-size:20px;">${escapeHtml(settings.ispName)}</h2>` +
      `<p style="margin:0 0 16px;font-size:12px;color:#0f766e;font-weight:700;letter-spacing:.4px;">${escapeHtml(settings.documentTitle)} · ${escapeHtml(record.soaNo)}</p>` +
      `<div style="background:#f0fdfa;border:1px solid #99f6e4;border-radius:10px;padding:14px 16px;margin-bottom:16px;font-size:14px;line-height:1.55;">${escapeHtml(thankYou).replace(/\n/g, '<br>')}</div>` +
      `<table style="width:100%;border-collapse:collapse;border:1px solid #e2e8f0;border-radius:10px;overflow:hidden;">${trs}</table>` +
      (extraNote
        ? `<p style="margin:14px 0 0;font-size:13px;color:#475569;font-style:italic;">${escapeHtml(extraNote)}</p>`
        : '') +
      `<p style="margin:16px 0 0;font-size:13px;color:#334155;">Naka-attach sa email na ito ang PDF copy ng iyong <strong>${escapeHtml(record.soaNo)}</strong>.</p>` +
      (settings.fields.showDisclaimer && settings.disclaimer
        ? `<p style="margin:18px 0 0;padding-top:12px;border-top:1px solid #e2e8f0;font-size:11px;color:#64748b;text-align:center;">${escapeHtml(settings.disclaimer)}</p>`
        : '') +
      `</div>`
    );
  }

  function shouldAutoSend(record, settings) {
    const a = settings.autoSend || {};
    if (record.channel === 'paymongo') return Boolean(a.paymongo);
    if (record.channel === 'cash') return Boolean(a.cash);
    if (record.serviceType === 'vpn' || record.channel === 'vpn_gcash') return Boolean(a.vpnTopup);
    return Boolean(a.gcash);
  }

  async function deliverEmail(record, settings, overrideEmail = '') {
    const toEmail = String(overrideEmail || record.customerEmail || '').trim().toLowerCase();
    if (!toEmail || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(toEmail)) {
      record.emailStatus = 'skipped_no_email';
      record.emailError = '';
      return record;
    }
    if (typeof sendEmailWithAttachment !== 'function') {
      record.emailStatus = 'failed';
      record.emailError = 'Email sender unavailable.';
      return record;
    }
    const tpl = (settings.templates && settings.templates[record.serviceType]) || DEFAULT_TEMPLATES.pppoe;
    const ctx = buildTemplateContext(record, settings);
    const subject = renderTemplate(tpl.subject, ctx);
    const thankYou = renderTemplate(tpl.thankYou, ctx);
    const extraNote = tpl.extraNote ? renderTemplate(tpl.extraNote, ctx) : '';
    const pdfBuf = await generateA4PdfBuffer(record, settings);
    const html = buildEmailHtml(record, settings, thankYou, extraNote);
    const text = `${settings.ispName}\n${settings.documentTitle} (${record.soaNo})\n\n${thankYou}\n\nAmount Paid: ${formatMoney(record.amount)}\n${extraNote}\n\n${settings.fields.showDisclaimer ? settings.disclaimer : ''}`;

    try {
      await sendEmailWithAttachment({
        email: toEmail,
        pangalan: record.customerName || toEmail,
        paksa: subject,
        html,
        text,
        attachments: [
          {
            name: `${record.soaNo}.pdf`,
            content: pdfBuf.toString('base64'),
          },
        ],
      });
      record.customerEmail = toEmail;
      record.emailStatus = 'sent';
      record.emailSentAt = new Date(now()).toISOString();
      record.emailError = '';
    } catch (e) {
      record.emailStatus = 'failed';
      record.emailError = clampStr((e && e.message) || 'Email send failed.', 200);
    }
    return record;
  }

  async function recordAndSendSoa(params) {
    const owner = String((params && params.owner) || '').trim();
    if (!owner) return null;
    const svcRaw = String((params && params.serviceType) || 'pppoe').toLowerCase();
    const serviceType = VALID_SERVICES.has(svcRaw) ? svcRaw : 'pppoe';
    const settings = getSettings(owner);
    const existing = params.paymentId ? findRecordByPaymentId(owner, params.paymentId) : null;
    const record = existing
      ? Object.assign({}, existing)
      : {
          id: crypto.randomUUID(),
          paymentId: String(params.paymentId || ''),
          owner,
          soaNo: nextSoaNumber(settings.soaPrefix),
          serviceType,
          channel: String(params.channel || (serviceType === 'vpn' ? 'vpn_gcash' : 'gcash')),
          customerUsername: clampStr(params.customerUsername, 100),
          customerName: clampStr(params.customerName || params.customerUsername, 120),
          customerEmail: clampStr(params.customerEmail, 160).toLowerCase(),
          planLabel: clampStr(params.planLabel || serviceLabel(serviceType), 120),
          method: clampStr(params.method || 'gcash', 32),
          refNo: clampStr(params.refNo || '', 80),
          amount: Number(params.amount) || 0,
          balance: Number(params.balance) || 0,
          nextDue: clampStr(params.nextDue || '', 40),
          creditsAdded: Number(params.creditsAdded) || 0,
          creditsBalance:
            params.creditsBalance !== undefined && params.creditsBalance !== null
              ? Number(params.creditsBalance)
              : null,
          daysLeft: params.daysLeft !== undefined && params.daysLeft !== null ? params.daysLeft : '',
          processedBy: clampStr(params.processedBy || '', 80),
          paidAt: params.paidAt || new Date(now()).toISOString(),
          emailStatus: 'pending',
          emailSentAt: '',
          emailError: '',
        };

    if (!existing) upsertRecord(owner, record);

    const forceSend = Boolean(params.forceSend);
    if (!forceSend && !shouldAutoSend(record, settings)) {
      record.emailStatus = record.customerEmail ? 'skipped_disabled' : 'skipped_no_email';
      upsertRecord(owner, record);
      return record;
    }

    await deliverEmail(record, settings);
    upsertRecord(owner, record);
    return record;
  }

  async function resendSoaEmail(owner, recordId, { overrideEmail = '' } = {}) {
    const record = getRecord(owner, recordId);
    if (!record) {
      const err = new Error('Hindi nahanap ang SOA record.');
      err.status = 404;
      throw err;
    }
    const settings = getSettings(owner);
    const email = String(overrideEmail || record.customerEmail || '').trim().toLowerCase();
    if (!email || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
      const err = new Error('Walang valid na email address. Maglagay ng email bago magpadala.');
      err.status = 400;
      throw err;
    }
    await deliverEmail(record, settings, email);
    upsertRecord(owner, record);
    return record;
  }

  async function sendTestEmail(owner, { email, serviceType = 'pppoe' } = {}) {
    const cleanEmail = String(email || '').trim().toLowerCase();
    if (!cleanEmail || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(cleanEmail)) {
      const err = new Error('Maglagay ng valid na test email address.');
      err.status = 400;
      throw err;
    }
    const settings = getSettings(owner);
    const sample = buildSampleRecord(owner, serviceType);
    sample.customerEmail = cleanEmail;
    await deliverEmail(sample, settings, cleanEmail);
    if (sample.emailStatus !== 'sent') {
      const err = new Error(sample.emailError || 'Hindi naipadala ang test email.');
      err.status = 502;
      throw err;
    }
    return sample;
  }

  function findSuperAdminOwner() {
    const users = loadUsers();
    const sa = users.find((u) => u && u.role === 'super-admin');
    return sa ? sa.username : 'admin';
  }

  function getBillingSnapshot(customer) {
    if (typeof billingInfo === 'function' && customer) {
      try {
        return billingInfo(customer) || {};
      } catch (_e) {
        return {};
      }
    }
    return {};
  }

  function getVpnSnapshot(username) {
    if (typeof vpnBuod === 'function' && username) {
      try {
        return vpnBuod(username) || {};
      } catch (_e) {
        return {};
      }
    }
    return {};
  }

  return {
    getSettings,
    saveSettings,
    listRecords,
    getRecord,
    findRecordByPaymentId,
    buildSampleRecord,
    buildThermalTextLines,
    generateA4PdfBuffer,
    generateThermalPngBuffer,
    recordAndSendSoa,
    resendSoaEmail,
    sendTestEmail,
    findSuperAdminOwner,
    getBillingSnapshot,
    getVpnSnapshot,
    _internals: { renderTemplate, sanitizePrefix, sanitizeDocTitle, kvLine, wrapText },
  };
}

module.exports = {
  createIspSoaService,
  DEFAULT_DISCLAIMER,
  DEFAULT_TEMPLATES,
  renderTemplate,
  sanitizePrefix,
};

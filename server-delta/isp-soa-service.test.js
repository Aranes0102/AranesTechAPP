'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { createIspSoaService, DEFAULT_DISCLAIMER } = require('./isp-soa-service');

function makeHarness() {
  const kv = new Map();
  const emailsSent = [];
  let clock = Date.parse('2026-12-30T00:00:00Z');
  const users = [
    { username: 'super', role: 'super-admin', email: 'super@aranestech.com' },
    { username: 'owner1', role: 'admin', email: 'owner1@aranestech.com' },
  ];
  const dbStore = {
    loadJSON: (k, def) => (kv.has(k) ? structuredClone(kv.get(k)) : def),
    saveJSON: (k, v) => kv.set(k, structuredClone(v)),
  };
  const soa = createIspSoaService({
    dbStore,
    loadUsers: () => users,
    loadAdminPayConfigAll: () => ({ owner1: { displayName: 'FiberOne ISP', customerGcash: '09171234567' } }),
    sendEmailWithAttachment: async (payload) => {
      emailsSent.push(payload);
    },
    pdfkit: null, // deterministic fallback PDF in local unit tests
    sharp: null,  // deterministic SVG in local unit tests
    now: () => clock,
  });
  return { soa, emailsSent, kv, advance: (ms) => { clock += ms; } };
}

test('default SOA settings are BIR-safe and reject OR prefix', () => {
  const { soa } = makeHarness();
  const cfg = soa.getSettings('owner1');
  assert.equal(cfg.ispName, 'FiberOne ISP');
  assert.equal(cfg.soaPrefix, 'SOA');
  assert.ok(!/official receipt/i.test(cfg.documentTitle));
  assert.equal(cfg.disclaimer, DEFAULT_DISCLAIMER);

  assert.throws(
    () => soa.saveSettings('owner1', { soaPrefix: 'OR' }),
    /BIR/i
  );

  const saved = soa.saveSettings('owner1', {
    soaPrefix: 'ACK',
    documentTitle: 'Official Receipt #1',
    templates: {
      vpn: {
        subject: 'Salamat {{customerName}} - {{soaNo}}',
        thankYou: 'Top-up {{amount}} (+{{creditsAdded}} cr), balance {{creditsBalance}} cr ({{daysLeft}}).',
      },
    },
  });
  assert.equal(saved.soaPrefix, 'ACK');
  assert.ok(!/official receipt/i.test(saved.documentTitle));
});

test('auto-send matrix sends PDF email for GCash & VPN, skips Cash/PayMongo when OFF, and handles missing email', async () => {
  const { soa, emailsSent } = makeHarness();

  // IPoE GCash -> SENT with PDF attachment
  const r1 = await soa.recordAndSendSoa({
    owner: 'owner1',
    paymentId: 'pay-1',
    serviceType: 'ipoe',
    channel: 'gcash',
    customerUsername: 'ipoe1',
    customerName: 'Maria Cruz',
    customerEmail: 'maria@example.com',
    planLabel: 'IPoE Plan 999',
    method: 'gcash',
    refNo: '****1234',
    amount: 999,
    balance: 0,
    nextDue: '2027-01-30',
    processedBy: 'owner1',
  });
  assert.equal(r1.emailStatus, 'sent');
  assert.equal(r1.soaNo, 'SOA-20261230-0001');
  assert.equal(emailsSent.length, 1);
  assert.equal(emailsSent[0].attachments[0].name, 'SOA-20261230-0001.pdf');
  const pdfDecoded = Buffer.from(emailsSent[0].attachments[0].content, 'base64').toString('utf8');
  assert.ok(pdfDecoded.startsWith('%PDF-1.4'));

  // PPPoE Cash (default OFF) -> skipped_disabled
  const r2 = await soa.recordAndSendSoa({
    owner: 'owner1',
    paymentId: 'pay-2',
    serviceType: 'pppoe',
    channel: 'cash',
    customerUsername: 'ppp1',
    customerName: 'Pedro Santos',
    customerEmail: 'pedro@example.com',
    amount: 1299,
  });
  assert.equal(r2.emailStatus, 'skipped_disabled');
  assert.equal(emailsSent.length, 1);

  // VPN Top-Up GCash -> SENT with credits placeholders rendered
  const r3 = await soa.recordAndSendSoa({
    owner: 'super',
    paymentId: 'vpn-1',
    serviceType: 'vpn',
    channel: 'vpn_gcash',
    customerUsername: 'vpnuser',
    customerName: 'Alex Reyes',
    customerEmail: 'alex@example.com',
    amount: 100,
    creditsAdded: 1500,
    creditsBalance: 1620,
    daysLeft: 270,
    refNo: '987654321',
  });
  assert.equal(r3.emailStatus, 'sent');
  assert.ok(emailsSent[1].text.includes('+1,500 credits'));
  assert.ok(emailsSent[1].text.includes('1,620 credits'));

  // Missing email -> skipped_no_email, then manual resend with overrideEmail -> sent
  const r4 = await soa.recordAndSendSoa({
    owner: 'owner1',
    paymentId: 'pay-4',
    serviceType: 'pppoe',
    channel: 'gcash',
    customerUsername: 'noemail',
    customerName: 'No Email User',
    customerEmail: '',
    amount: 1000,
  });
  assert.equal(r4.emailStatus, 'skipped_no_email');
  const resent = await soa.resendSoaEmail('owner1', r4.id, { overrideEmail: 'fixed@example.com' });
  assert.equal(resent.emailStatus, 'sent');
  assert.equal(resent.customerEmail, 'fixed@example.com');

  // Owner isolation
  assert.equal(soa.listRecords('owner1').length, 3);
  assert.equal(soa.listRecords('super').length, 1);
});

test('thermal 32-column lines format cleanly for VPN and PPPoE', () => {
  const { soa } = makeHarness();
  const sampleVpn = soa.buildSampleRecord('super', 'vpn');
  const lines = soa.buildThermalTextLines(sampleVpn, soa.getSettings('super'));
  assert.ok(lines.some((l) => l.text.includes('Credits +') && l.text.includes('+1,500')));
  assert.ok(lines.some((l) => l.text.includes('PAYMENT ACKNOWLEDGEMENT')));
  assert.ok(lines.every((l) => l.text.length <= 32));
});

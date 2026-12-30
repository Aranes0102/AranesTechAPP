'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const {
  DEFAULT_SETTINGS_JSON,
  parseSettingsJson,
  validateVendoRow,
  mergeSettingsJson,
  normalizeHexForPicker,
} = require('./public/pisowifi-config-editor.js');

test('parseSettingsJson parses valid JSON objects and rejects invalid input', () => {
  const ok = parseSettingsJson(JSON.stringify(DEFAULT_SETTINGS_JSON));
  assert.equal(ok.ok, true);
  assert.equal(ok.data.Settings.currency, '₱');

  assert.equal(parseSettingsJson('').ok, false);
  assert.equal(parseSettingsJson('[1,2,3]').ok, false);
  assert.equal(parseSettingsJson('{bad json').ok, false);
});

test('mergeSettingsJson preserves unknown root, section, and vendo keys while applying edits', () => {
  const base = {
    AranesTechConfig: {
      routerKey: 'OLD_KEY',
      enableGcashPay: true,
      enableSpinWheel: true,
      customFlag: 'keep-me',
    },
    Settings: {
      vendoOption: 2,
      loginOption: 0,
      currency: '₱',
      footer_text: 'Old Footer',
      soundEnabled: true,
    },
    VendoAddresses: [
      {
        ssid: 'OldSSID',
        vendoName: 'OldVendo',
        vendoIp: '10.10.20.5',
        interfaceName: 'Bridgehotspot',
        extraNote: 'preserve-vendo-extra',
      },
    ],
    custom_theme: {
      background: '#133467',
      container: 'white',
      color: '#56AEFF',
      textcolor: 'darkblue',
      borderRadius: '12px',
    },
    portalOnlySection: { foo: 'bar' },
  };

  const merged = mergeSettingsJson(base, {
    AranesTechConfig: {
      routerKey: 'NEW_KEY',
      enableGcashPay: false,
      enableSpinWheel: true,
      gcashWebhookUrl: 'https://aranestech.com/suki.html',
    },
    Settings: {
      footer_text: 'AranesTech Live',
      vendoOption: '3',
      convert_voucher: false,
    },
    VendoAddresses: [
      {
        ssid: 'NewSSID',
        vendoName: 'Vendo 1',
        vendoIp: '10.10.20.99',
        interfaceName: 'vlan13',
      },
    ],
    custom_theme: {
      background: '#0f766e',
      container: '#ffffff',
      color: '#14b8a6',
      textcolor: '#0f172a',
    },
  });

  // Unknown keys preserved
  assert.deepEqual(merged.portalOnlySection, { foo: 'bar' });
  assert.equal(merged.AranesTechConfig.customFlag, 'keep-me');
  assert.equal(merged.Settings.soundEnabled, true);
  assert.equal(merged.VendoAddresses[0].extraNote, 'preserve-vendo-extra');
  assert.equal(merged.custom_theme.borderRadius, '12px');

  // Edited keys updated
  assert.equal(merged.AranesTechConfig.routerKey, 'NEW_KEY');
  assert.equal(merged.AranesTechConfig.enableGcashPay, false);
  assert.equal(merged.Settings.footer_text, 'AranesTech Live');
  assert.equal(merged.Settings.vendoOption, 3);
  assert.equal(merged.Settings.convert_voucher, false);
  assert.equal(merged.VendoAddresses[0].vendoIp, '10.10.20.99');
  assert.equal(merged.custom_theme.background, '#0f766e');

  // Base object not mutated
  assert.equal(base.AranesTechConfig.routerKey, 'OLD_KEY');
});

test('validateVendoRow validates required fields, IPv4, and interfaceName', () => {
  assert.equal(
    validateVendoRow({
      ssid: 'WiFi1',
      vendoName: 'Vendo A',
      vendoIp: '10.10.20.5',
      interfaceName: 'vlan13',
    }).ok,
    true
  );

  assert.equal(
    validateVendoRow({ ssid: 'WiFi1', vendoName: 'V1', vendoIp: '999.1.1.1', interfaceName: 'vlan13' }).ok,
    false
  );
  assert.equal(
    validateVendoRow({ ssid: 'WiFi1', vendoName: 'V1', vendoIp: 'abc', interfaceName: 'vlan13' }).ok,
    false
  );
  assert.equal(
    validateVendoRow({ ssid: 'WiFi1', vendoName: 'V1', vendoIp: '10.0.0.5', interfaceName: 'vlan 13' }).ok,
    false
  );
  assert.equal(
    validateVendoRow({ ssid: '', vendoName: 'V1', vendoIp: '10.0.0.5', interfaceName: 'vlan13' }).ok,
    false
  );
});

test('normalizeHexForPicker handles short hex, full hex, named colors, and fallback', () => {
  assert.equal(normalizeHexForPicker('#abc', '#000000'), '#aabbcc');
  assert.equal(normalizeHexForPicker('#133467', '#000000'), '#133467');
  assert.equal(normalizeHexForPicker('white', '#000000'), '#ffffff');
  assert.equal(normalizeHexForPicker('darkblue', '#000000'), '#00008b');
  assert.equal(normalizeHexForPicker('invalid-color', '#123456'), '#123456');
});

'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const {
  DEFAULT_SETTINGS_JSON,
  parseSettingsJson,
  validateVendoRow,
  mergeSettingsJson,
  normalizeHexForPicker,
  extractRouterInterfaces,
  buildInterfaceOptions,
  injectSettingsIntoPreviewHtml,
  parseShopSlug,
  normalizeShopConfig,
} = require('./public/pisowifi-config-editor.js');
const {
  SHOP_WIDGET_MARKER,
  buildPortalShopWidgetSnippet,
  patchPortalHtmlWithShopWidget,
} = require('./portal-shop-widget.js');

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

  // Optional :port (e.g. :8989 for Kiosk)
  assert.equal(
    validateVendoRow({
      ssid: 'WiFi1',
      vendoName: 'Vendo Kiosk',
      vendoIp: '10.10.20.5:8989',
      interfaceName: 'vlan13',
    }).ok,
    true
  );
  assert.equal(
    validateVendoRow({ ssid: 'WiFi1', vendoName: 'V1', vendoIp: '10.10.20.5:0', interfaceName: 'vlan13' }).ok,
    false
  );
  assert.equal(
    validateVendoRow({ ssid: 'WiFi1', vendoName: 'V1', vendoIp: '10.10.20.5:70000', interfaceName: 'vlan13' }).ok,
    false
  );
  assert.equal(
    validateVendoRow({ ssid: 'WiFi1', vendoName: 'V1', vendoIp: '10.10.20.5:abc', interfaceName: 'vlan13' }).ok,
    false
  );
  assert.equal(
    validateVendoRow({ ssid: 'WiFi1', vendoName: 'V1', vendoIp: '999.1.1.1:8989', interfaceName: 'vlan13' }).ok,
    false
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

test('extractRouterInterfaces prioritizes hotspot server interfaces and deduplicates', () => {
  const res = extractRouterInterfaces(
    {
      success: true,
      data: [
        { name: 'hs1', interface: 'Bridgehotspot' },
        { name: 'hs2', interface: ' vlan13 ' },
        { name: 'hs3', interface: 'Bridgehotspot' },
        { name: 'hs4', interface: '' },
      ],
    },
    {
      success: true,
      data: {
        interfaces: ['ether1-wan', 'Bridgehotspot', 'vlan14', ''],
      },
    }
  );
  assert.deepEqual(res, ['Bridgehotspot', 'vlan13', 'ether1-wan', 'vlan14']);
  assert.deepEqual(extractRouterInterfaces(null, { success: false }), []);
});

test('buildInterfaceOptions preserves unknown saved interface without duplicates', () => {
  const withSaved = buildInterfaceOptions(['Bridgehotspot', 'vlan13'], 'old-vlan');
  assert.deepEqual(withSaved, [
    { value: 'old-vlan', label: 'old-vlan (saved)' },
    { value: 'Bridgehotspot', label: 'Bridgehotspot' },
    { value: 'vlan13', label: 'vlan13' },
  ]);

  const noDup = buildInterfaceOptions(['Bridgehotspot', 'vlan13'], 'vlan13');
  assert.deepEqual(noDup, [
    { value: 'Bridgehotspot', label: 'Bridgehotspot' },
    { value: 'vlan13', label: 'vlan13' },
  ]);
});

test('injectSettingsIntoPreviewHtml replaces __PORTAL_SETTINGS__ safely and round-trips JSON', () => {
  const baseHtml = '<html><head><script>window.__PORTAL_SETTINGS__="{\\"old\\":true}";</script><script>/*mock*/</script></head><body>Portal</body></html>';
  const nextJson = JSON.stringify({
    Settings: { footer_text: 'Test </script> Footer' },
    custom_theme: { background: '#0f766e', container: '#ffffff', color: '#14b8a6', textcolor: '#0f172a' },
  });
  const out = injectSettingsIntoPreviewHtml(baseHtml, nextJson);
  assert.equal(out.includes('Test </script> Footer'), false);
  const m = out.match(/window\.__PORTAL_SETTINGS__=("(?:\\.|[^"\\])*");/);
  assert.ok(m);
  const decodedLiteral = JSON.parse(m[1]);
  const parsed = JSON.parse(decodedLiteral);
  assert.equal(parsed.Settings.footer_text, 'Test </script> Footer');
  assert.equal(parsed.custom_theme.background, '#0f766e');

  const noExisting = '<html><head></head><body>Hello</body></html>';
  const injected = injectSettingsIntoPreviewHtml(noExisting, '{"a":1}');
  assert.ok(injected.includes('window.__PORTAL_SETTINGS__="{\\"a\\":1}";'));

  const withIface = injectSettingsIntoPreviewHtml(
    '<html><head></head><body data-interface="bridgehs">Portal</body></html>',
    '{"a":1}',
    'vlan13'
  );
  assert.ok(withIface.includes('data-interface="vlan13"'));
});

test('parseShopSlug, normalizeShopConfig, and mergeSettingsJson handle per-vendo shop config cleanly', () => {
  assert.equal(parseShopSlug('pancitan'), 'pancitan');
  assert.equal(parseShopSlug('https://shop.aranestech.com/pancitan'), 'pancitan');
  assert.equal(parseShopSlug('https://shop.aranestech.com/pancitan/?ref=wifi#top'), 'pancitan');
  assert.equal(parseShopSlug('bad slug!'), '');
  assert.equal(parseShopSlug(''), '');

  assert.equal(normalizeShopConfig({ enabled: false, slug: 'pancitan' }), null);
  assert.deepEqual(
    normalizeShopConfig({ enabled: true, slug: 'https://shop.aranestech.com/pancitan' }),
    {
      enabled: true,
      slug: 'pancitan',
      url: 'https://shop.aranestech.com/pancitan',
      showMenuPreview: true,
    }
  );

  const mergedOn = mergeSettingsJson(
    { VendoAddresses: [{ ssid: 'A', vendoName: 'V1', vendoIp: '10.0.0.2', interfaceName: 'vlan1', keep: 1 }] },
    {
      VendoAddresses: [
        {
          ssid: 'A',
          vendoName: 'V1',
          vendoIp: '10.0.0.2',
          interfaceName: 'vlan1',
          shop: { enabled: true, slug: 'pancitan', url: 'https://shop.aranestech.com/pancitan', showMenuPreview: false },
        },
      ],
    }
  );
  assert.equal(mergedOn.VendoAddresses[0].keep, 1);
  assert.deepEqual(mergedOn.VendoAddresses[0].shop, {
    enabled: true,
    slug: 'pancitan',
    url: 'https://shop.aranestech.com/pancitan',
    showMenuPreview: false,
  });

  const mergedOff = mergeSettingsJson(mergedOn, {
    VendoAddresses: [
      {
        ssid: 'A',
        vendoName: 'V1',
        vendoIp: '10.0.0.2',
        interfaceName: 'vlan1',
        shop: { enabled: false },
      },
    ],
  });
  assert.equal('shop' in mergedOff.VendoAddresses[0], false);
});

test('patchPortalHtmlWithShopWidget inserts right after btn-group and is idempotent', () => {
  const sample = `<!DOCTYPE html>
<html>
<body id="body" data-interface="$(interface-name)">
  <div class="row">
    <div class="btn-group">
      <div class="input-group"><button id="submit">Go</button></div>
    </div>
    <footer>Foot</footer>
  </div>
</body>
</html>`;
  const once = patchPortalHtmlWithShopWidget(sample);
  assert.equal(once.split(SHOP_WIDGET_MARKER).length - 1, 1);
  assert.ok(once.indexOf(SHOP_WIDGET_MARKER) > once.indexOf('id="submit"'));
  assert.ok(once.indexOf(SHOP_WIDGET_MARKER) < once.indexOf('<footer>'));

  const twice = patchPortalHtmlWithShopWidget(once);
  assert.equal(twice.split(SHOP_WIDGET_MARKER).length - 1, 1);

  const snippet = buildPortalShopWidgetSnippet();
  assert.ok(snippet.includes('.vs-grid'));
  assert.ok(snippet.includes('.vs-img'));
  assert.ok(snippet.includes('safeImgSrc'));
  assert.ok(snippet.includes('image_url'));
  assert.ok(snippet.includes('logo_url'));
});

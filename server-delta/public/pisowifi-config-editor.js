(function (root, factory) {
  const api = factory();
  if (typeof module === 'object' && module.exports) {
    module.exports = api;
  }
  if (typeof window !== 'undefined' && typeof document !== 'undefined') {
    window.pisowifiConfigEditor = api;
    api.bootBrowser();
  }
})(typeof globalThis !== 'undefined' ? globalThis : this, function () {
  'use strict';

  const DEFAULT_SETTINGS_JSON = {
    AranesTechConfig: {
      routerKey: '',
      gcashWebhookUrl: 'https://aranestech.com/suki.html',
      spinStatusUrl: 'https://aranestech.com/api/spin/status',
      spinWebhookUrl: 'https://aranestech.com/api/spin/spin',
      enableGcashPay: true,
      enableSpinWheel: true,
    },
    Settings: {
      vendoOption: 2,
      loginOption: 0,
      currency: '₱',
      footer_text: 'AranesTech 2026',
      footer_link: 'https://pisowifi.aranestech.com',
      convert_voucher: true,
      custom_theme: true,
    },
    VendoAddresses: [
      {
        ssid: 'AranesTech Pisowifi',
        vendoName: 'Main Vendo',
        vendoIp: '10.10.20.5',
        interfaceName: 'Bridgehotspot',
      },
    ],
    custom_theme: {
      background: '#133467',
      container: 'white',
      color: '#56AEFF',
      textcolor: 'darkblue',
    },
  };

  const NAMED_COLORS = {
    white: '#ffffff',
    black: '#000000',
    darkblue: '#00008b',
    navy: '#000080',
    blue: '#0000ff',
    red: '#ff0000',
    green: '#008000',
    gray: '#808080',
    grey: '#808080',
    yellow: '#ffff00',
    orange: '#ffa500',
    purple: '#800080',
    cyan: '#00ffff',
    teal: '#008080',
  };

  function deepClone(obj) {
    return JSON.parse(JSON.stringify(obj));
  }

  function parseSettingsJson(rawText) {
    const s = String(rawText == null ? '' : rawText).trim();
    if (!s) {
      return { ok: false, data: null, error: 'Walang laman ang settings.json.' };
    }
    try {
      const parsed = JSON.parse(s);
      if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
        return { ok: false, data: null, error: 'Dapat JSON object ang settings.json.' };
      }
      return { ok: true, data: parsed, error: '' };
    } catch (e) {
      return {
        ok: false,
        data: null,
        error: 'Invalid JSON syntax: ' + ((e && e.message) ? e.message : 'parse error'),
      };
    }
  }

  function isValidIpv4(ip) {
    const s = String(ip || '').trim();
    if (!/^\d{1,3}(\.\d{1,3}){3}$/.test(s)) return false;
    return s.split('.').every((p) => {
      const n = Number(p);
      return Number.isInteger(n) && n >= 0 && n <= 255;
    });
  }

  function validateVendoRow(row) {
    const o = row && typeof row === 'object' ? row : {};
    const ssid = String(o.ssid || '').trim();
    const vendoName = String(o.vendoName || '').trim();
    const vendoIp = String(o.vendoIp || '').trim();
    const interfaceName = String(o.interfaceName || '').trim();

    if (!ssid || ssid.length > 64) {
      return { ok: false, error: 'Kailangan ng SSID (hanggang 64 characters).' };
    }
    if (!vendoName || vendoName.length > 64) {
      return { ok: false, error: 'Kailangan ng Vendo Name (hanggang 64 characters).' };
    }
    if (!isValidIpv4(vendoIp)) {
      return { ok: false, error: 'Invalid Vendo IP ("' + vendoIp + '"). Hal: 10.10.20.5' };
    }
    if (!/^[A-Za-z0-9_.-]{1,32}$/.test(interfaceName)) {
      return { ok: false, error: 'Invalid Interface Name ("' + interfaceName + '"). Walang espasyo.' };
    }
    return {
      ok: true,
      error: '',
      vendo: { ssid, vendoName, vendoIp, interfaceName },
    };
  }

  function mergeSettingsJson(baseObj, edits) {
    const out = (baseObj && typeof baseObj === 'object' && !Array.isArray(baseObj))
      ? deepClone(baseObj)
      : {};
    const ed = edits && typeof edits === 'object' ? edits : {};

    if (!out.AranesTechConfig || typeof out.AranesTechConfig !== 'object' || Array.isArray(out.AranesTechConfig)) {
      out.AranesTechConfig = {};
    }
    if (ed.AranesTechConfig && typeof ed.AranesTechConfig === 'object') {
      const src = ed.AranesTechConfig;
      const dst = out.AranesTechConfig;
      if (src.routerKey !== undefined) dst.routerKey = String(src.routerKey).trim();
      if (src.gcashWebhookUrl !== undefined) dst.gcashWebhookUrl = String(src.gcashWebhookUrl).trim();
      if (src.spinStatusUrl !== undefined) dst.spinStatusUrl = String(src.spinStatusUrl).trim();
      if (src.spinWebhookUrl !== undefined) dst.spinWebhookUrl = String(src.spinWebhookUrl).trim();
      if (typeof src.enableGcashPay === 'boolean') dst.enableGcashPay = src.enableGcashPay;
      if (typeof src.enableSpinWheel === 'boolean') dst.enableSpinWheel = src.enableSpinWheel;
    }

    if (!out.Settings || typeof out.Settings !== 'object' || Array.isArray(out.Settings)) {
      out.Settings = {};
    }
    if (ed.Settings && typeof ed.Settings === 'object') {
      const src = ed.Settings;
      const dst = out.Settings;
      if (src.vendoOption !== undefined && src.vendoOption !== '') {
        const n = parseInt(src.vendoOption, 10);
        if (Number.isFinite(n)) dst.vendoOption = n;
      }
      if (src.loginOption !== undefined && src.loginOption !== '') {
        const n = parseInt(src.loginOption, 10);
        if (Number.isFinite(n)) dst.loginOption = n;
      }
      if (src.currency !== undefined) dst.currency = String(src.currency);
      if (src.footer_text !== undefined) dst.footer_text = String(src.footer_text);
      if (src.footer_link !== undefined) dst.footer_link = String(src.footer_link).trim();
      if (typeof src.convert_voucher === 'boolean') dst.convert_voucher = src.convert_voucher;
      if (typeof src.custom_theme === 'boolean') dst.custom_theme = src.custom_theme;
    }

    if (Array.isArray(ed.VendoAddresses)) {
      const prevList = Array.isArray(out.VendoAddresses) ? out.VendoAddresses : [];
      out.VendoAddresses = ed.VendoAddresses.map((row, idx) => {
        const r = row && typeof row === 'object' ? row : {};
        const prev = (prevList[idx] && typeof prevList[idx] === 'object')
          ? deepClone(prevList[idx])
          : {};
        prev.ssid = String(r.ssid || '').trim();
        prev.vendoName = String(r.vendoName || '').trim();
        prev.vendoIp = String(r.vendoIp || '').trim();
        prev.interfaceName = String(r.interfaceName || '').trim();
        return prev;
      });
    }

    if (!out.custom_theme || typeof out.custom_theme !== 'object' || Array.isArray(out.custom_theme)) {
      out.custom_theme = {};
    }
    if (ed.custom_theme && typeof ed.custom_theme === 'object') {
      const src = ed.custom_theme;
      const dst = out.custom_theme;
      if (src.background !== undefined) dst.background = String(src.background).trim();
      if (src.container !== undefined) dst.container = String(src.container).trim();
      if (src.color !== undefined) dst.color = String(src.color).trim();
      if (src.textcolor !== undefined) dst.textcolor = String(src.textcolor).trim();
    }

    return out;
  }

  function normalizeHexForPicker(colorStr, fallbackHex) {
    const fb = /^#[0-9a-fA-F]{6}$/.test(String(fallbackHex || '')) ? String(fallbackHex).toLowerCase() : '#000000';
    const s = String(colorStr || '').trim().toLowerCase();
    if (!s) return fb;
    if (/^#[0-9a-f]{6}$/.test(s)) return s;
    if (/^#[0-9a-f]{3}$/.test(s)) {
      return '#' + s[1] + s[1] + s[2] + s[2] + s[3] + s[3];
    }
    if (NAMED_COLORS[s]) return NAMED_COLORS[s];
    return fb;
  }

  function extractRouterInterfaces(hotspotServersResp, statusLiveResp) {
    const seen = new Set();
    const out = [];
    const add = (val) => {
      const name = String(val == null ? '' : val).trim();
      if (!name || seen.has(name)) return;
      seen.add(name);
      out.push(name);
    };

    const hsData = hotspotServersResp && hotspotServersResp.success !== false && Array.isArray(hotspotServersResp.data)
      ? hotspotServersResp.data
      : [];
    for (const s of hsData) {
      if (s && s.interface) add(s.interface);
    }

    const liveData = statusLiveResp && statusLiveResp.success !== false && statusLiveResp.data && Array.isArray(statusLiveResp.data.interfaces)
      ? statusLiveResp.data.interfaces
      : [];
    for (const name of liveData) {
      add(name);
    }

    return out;
  }

  function buildInterfaceOptions(interfaces, currentValue) {
    const list = Array.isArray(interfaces) ? interfaces : [];
    const cur = String(currentValue == null ? '' : currentValue).trim();
    const opts = [];
    const seen = new Set();
    if (cur && !list.includes(cur)) {
      seen.add(cur);
      opts.push({ value: cur, label: cur + ' (saved)' });
    }
    for (const item of list) {
      const name = String(item == null ? '' : item).trim();
      if (!name || seen.has(name)) continue;
      seen.add(name);
      opts.push({ value: name, label: name });
    }
    return opts;
  }

  function injectSettingsIntoPreviewHtml(previewHtml, settingsJsonString) {
    const html = String(previewHtml == null ? '' : previewHtml);
    const safeLiteral = JSON.stringify(String(settingsJsonString == null ? '{}' : settingsJsonString))
      .replace(/<\//g, '<\\/');
    const replacement = 'window.__PORTAL_SETTINGS__=' + safeLiteral + ';';
    const existingRe = /window\.__PORTAL_SETTINGS__\s*=\s*"(?:\\.|[^"\\])*"\s*;?/;
    if (existingRe.test(html)) {
      return html.replace(existingRe, () => replacement);
    }
    const scriptTag = '<script>' + replacement + '</' + 'script>\n';
    if (/<head[^>]*>/i.test(html)) {
      return html.replace(/<head([^>]*)>/i, (m, attrs) => '<head' + attrs + '>\n' + scriptTag);
    }
    return scriptTag + html;
  }

  // -------------------------------------------------------------------------
  // BROWSER UI
  // -------------------------------------------------------------------------
  function bootBrowser() {
    let state = {
      mode: 'visual', // 'visual' | 'raw'
      baseObj: deepClone(DEFAULT_SETTINGS_JSON),
      hasLoaded: false,
      vendos: [],
      customIfaceIdx: {},
      interfaces: [],
      portals: [],
      selectedPortalId: '',
      portalPreviewCache: {},
      previewTimer: null,
      sending: false,
    };

    function el(id) { return document.getElementById(id); }

    function esc(s) {
      return String(s == null ? '' : s)
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;')
        .replace(/"/g, '&quot;');
    }

    function setStatus(msg, kind) {
      const node = el('pwVisualStatus');
      if (!node) return;
      node.textContent = msg || '';
      node.style.color = kind === 'err'
        ? '#dc2626'
        : (kind === 'ok' ? '#0f766e' : 'var(--muted, #64748b)');
    }

    function setPreviewStatus(msg, kind) {
      const node = el('pwPreviewStatus');
      if (!node) return;
      node.textContent = msg || '';
      node.style.color = kind === 'err'
        ? '#dc2626'
        : (kind === 'ok' ? '#0f766e' : 'var(--muted, #64748b)');
    }

    function notify(msg, kind) {
      if (typeof window.toast === 'function') {
        window.toast(msg, kind === 'err' ? 'err' : 'ok');
      }
      setStatus(msg, kind);
    }

    function getRawElements() {
      const ta = el('pwContent-settings');
      if (!ta) return { ta: null, rawBtn: null };
      let rawBtn = null;
      let sib = ta.nextElementSibling;
      while (sib) {
        if (sib.tagName === 'BUTTON' && /savePisowifiFile\s*\(\s*['"]settings['"]\s*\)/.test(sib.getAttribute('onclick') || '')) {
          rawBtn = sib;
          break;
        }
        sib = sib.nextElementSibling;
      }
      return { ta, rawBtn };
    }

    function applyModeUi() {
      const { ta, rawBtn } = getRawElements();
      const form = el('pwVisualForm');
      const btnVis = el('pwModeVisual');
      const btnRaw = el('pwModeRaw');
      const isVis = state.mode === 'visual';

      if (form) form.style.display = isVis ? '' : 'none';
      if (ta) ta.style.display = isVis ? 'none' : '';
      if (rawBtn) rawBtn.style.display = isVis ? 'none' : '';

      if (btnVis) {
        btnVis.className = isVis ? 'btn-primary btn-sm' : 'btn-ghost btn-sm';
      }
      if (btnRaw) {
        btnRaw.className = !isVis ? 'btn-primary btn-sm' : 'btn-ghost btn-sm';
      }
    }

    function renderPortalPreviewNow() {
      const iframe = el('pwPreviewIframe');
      if (!iframe) return;
      const pid = state.selectedPortalId;
      if (!pid || !state.portalPreviewCache[pid]) return;
      const merged = mergeSettingsJson(state.baseObj, readFormEdits());
      const jsonStr = JSON.stringify(merged, null, 4);
      const html = injectSettingsIntoPreviewHtml(state.portalPreviewCache[pid], jsonStr);
      iframe.srcdoc = html;
      const p = state.portals.find((x) => x.id === pid);
      setPreviewStatus(
        'Live preview: ' + ((p && p.name) || 'Portal') + ' (375×667)',
        'ok'
      );
    }

    function schedulePortalPreviewUpdate() {
      if (state.previewTimer) clearTimeout(state.previewTimer);
      state.previewTimer = setTimeout(() => {
        state.previewTimer = null;
        renderPortalPreviewNow();
      }, 250);
    }

    function updateThemePreview() {
      schedulePortalPreviewUpdate();
    }

    async function loadPortalPreviewHtml(portalId, forceRefresh) {
      if (!portalId) return;
      if (!forceRefresh && state.portalPreviewCache[portalId]) {
        renderPortalPreviewNow();
        return;
      }
      setPreviewStatus('Naglo-load ng portal preview...', 'info');
      try {
        const resp = await fetch('/api/portals/' + encodeURIComponent(portalId) + '/preview');
        const r = await resp.json();
        if (!r || !r.success || !r.data || !r.data.html) {
          setPreviewStatus((r && r.error) || 'Hindi ma-load ang portal preview.', 'err');
          return;
        }
        state.portalPreviewCache[portalId] = r.data.html;
        if (state.selectedPortalId === portalId) {
          renderPortalPreviewNow();
        }
      } catch (e) {
        setPreviewStatus('Preview error: ' + ((e && e.message) ? e.message : 'network error'), 'err');
      }
    }

    async function loadPortalsForPreview(forceRefresh) {
      const sel = el('pwPreviewPortalSelect');
      if (!sel) return;
      if (!forceRefresh && state.portals.length) {
        if (state.selectedPortalId) {
          await loadPortalPreviewHtml(state.selectedPortalId, false);
        }
        return;
      }
      setPreviewStatus('Kumukuha ng listahan ng portal themes...', 'info');
      try {
        const resp = await fetch('/api/portals');
        const r = await resp.json();
        const list = (r && r.success && Array.isArray(r.data)) ? r.data : [];
        state.portals = list;
        if (!list.length) {
          sel.innerHTML = '<option value="">Walang portal na available</option>';
          setPreviewStatus('Walang portal template na nahanap sa server.', 'info');
          return;
        }
        const preferred = list.find((p) => p.id === state.selectedPortalId)
          || list.find((p) => p.owned)
          || list[0];
        state.selectedPortalId = preferred.id;
        sel.innerHTML = list.map((p) => (
          '<option value="' + esc(p.id) + '"' + (p.id === preferred.id ? ' selected' : '') + '>' +
          esc(p.name) + (p.version ? ' (' + esc(p.version) + ')' : '') +
          '</option>'
        )).join('');
        await loadPortalPreviewHtml(preferred.id, !!forceRefresh);
      } catch (e) {
        setPreviewStatus('Hindi makuha ang portal list: ' + ((e && e.message) ? e.message : 'error'), 'err');
      }
    }

    async function loadRouterInterfaces() {
      const btn = el('pwRefreshIfacesBtn');
      if (btn) {
        btn.disabled = true;
        btn.textContent = 'Loading...';
      }
      try {
        const [hsRes, liveRes] = await Promise.allSettled([
          fetch('/api/hotspot/servers').then((r) => r.json()),
          fetch('/api/status/live').then((r) => r.json()),
        ]);
        const hs = hsRes.status === 'fulfilled' ? hsRes.value : null;
        const live = liveRes.status === 'fulfilled' ? liveRes.value : null;
        const ifaces = extractRouterInterfaces(hs, live);
        if (ifaces.length) {
          state.interfaces = ifaces;
        }
        renderVendos();
        const hint = el('pwIfacesHint');
        if (hint) {
          hint.textContent = state.interfaces.length
            ? ('Na-load: ' + state.interfaces.length + ' interface mula sa MikroTik')
            : 'Walang nakuha na interface (offline o hindi pa naka-connect — pwede mag-custom input).';
        }
      } catch (_) {
        // Keep previous interfaces list safely
      } finally {
        if (btn) {
          btn.disabled = false;
          btn.textContent = 'Refresh Interfaces';
        }
      }
    }

    function renderVendos() {
      const host = el('pwVendoList');
      if (!host) return;
      if (!state.vendos.length) {
        host.innerHTML = '<div class="hint" style="margin:6px 0">Walang vendo entry. I-click ang <b>+ Add Vendo</b> para magdagdag.</div>';
        return;
      }
      host.innerHTML = state.vendos.map((v, i) => {
        const opts = buildInterfaceOptions(state.interfaces, v.interfaceName);
        const isCustom = !!state.customIfaceIdx[i] || (!opts.length && !state.interfaces.length);
        const selectHtml = opts.map((o) => (
          '<option value="' + esc(o.value) + '"' + (!isCustom && o.value === v.interfaceName ? ' selected' : '') + '>' +
          esc(o.label) + '</option>'
        )).join('') + '<option value="__custom__"' + (isCustom ? ' selected' : '') + '>+ Custom / Manual...</option>';

        return `
        <div class="card" style="padding:10px;margin:8px 0;border:1px solid var(--border, #cbd5e1)" data-vendo-idx="${i}">
          <div class="row" style="justify-content:space-between;align-items:center;margin-bottom:6px">
            <strong style="font-size:13px">Vendo #${i + 1}</strong>
            <button type="button" class="btn-ghost btn-sm" data-remove-vendo="${i}" style="color:#dc2626">Remove</button>
          </div>
          <div class="two">
            <div>
              <label style="font-weight:400;font-size:12px">SSID</label>
              <input data-vendo-field="ssid" data-idx="${i}" value="${esc(v.ssid || '')}" placeholder="AranesTech Pisowifi" />
            </div>
            <div>
              <label style="font-weight:400;font-size:12px">Vendo Name</label>
              <input data-vendo-field="vendoName" data-idx="${i}" value="${esc(v.vendoName || '')}" placeholder="Main Vendo" />
            </div>
          </div>
          <div class="two">
            <div>
              <label style="font-weight:400;font-size:12px">Vendo IP</label>
              <input data-vendo-field="vendoIp" data-idx="${i}" value="${esc(v.vendoIp || '')}" placeholder="10.10.20.5" />
            </div>
            <div>
              <label style="font-weight:400;font-size:12px">Interface Name</label>
              <select data-vendo-iface-select data-idx="${i}" style="width:100%">
                ${selectHtml}
              </select>
              <input data-vendo-iface-custom data-idx="${i}" value="${esc(v.interfaceName || '')}" placeholder="hal. Bridgehotspot o vlan13" style="margin-top:6px;display:${isCustom ? '' : 'none'}" />
            </div>
          </div>
        </div>
      `;
      }).join('');

      host.querySelectorAll('[data-vendo-field]').forEach((inp) => {
        inp.addEventListener('input', () => {
          const idx = Number(inp.getAttribute('data-idx'));
          const field = inp.getAttribute('data-vendo-field');
          if (state.vendos[idx] && field) {
            state.vendos[idx][field] = inp.value;
            schedulePortalPreviewUpdate();
          }
        });
      });

      host.querySelectorAll('[data-vendo-iface-select]').forEach((sel) => {
        sel.addEventListener('change', () => {
          const idx = Number(sel.getAttribute('data-idx'));
          const customInp = host.querySelector('[data-vendo-iface-custom][data-idx="' + idx + '"]');
          if (!state.vendos[idx]) return;
          if (sel.value === '__custom__') {
            state.customIfaceIdx[idx] = true;
            if (customInp) {
              customInp.style.display = '';
              customInp.focus();
            }
          } else {
            state.customIfaceIdx[idx] = false;
            state.vendos[idx].interfaceName = sel.value;
            if (customInp) {
              customInp.value = sel.value;
              customInp.style.display = 'none';
            }
            schedulePortalPreviewUpdate();
          }
        });
      });

      host.querySelectorAll('[data-vendo-iface-custom]').forEach((inp) => {
        inp.addEventListener('input', () => {
          const idx = Number(inp.getAttribute('data-idx'));
          if (state.vendos[idx]) {
            state.vendos[idx].interfaceName = inp.value;
            schedulePortalPreviewUpdate();
          }
        });
      });

      host.querySelectorAll('[data-remove-vendo]').forEach((btn) => {
        btn.addEventListener('click', () => {
          const idx = Number(btn.getAttribute('data-remove-vendo'));
          state.vendos.splice(idx, 1);
          state.customIfaceIdx = {};
          renderVendos();
          schedulePortalPreviewUpdate();
        });
      });
    }

    function readFormEdits() {
      return {
        AranesTechConfig: {
          enableGcashPay: !!(el('pwAtGcash') && el('pwAtGcash').checked),
          enableSpinWheel: !!(el('pwAtSpin') && el('pwAtSpin').checked),
          routerKey: el('pwAtKey') ? el('pwAtKey').value : '',
          gcashWebhookUrl: el('pwAtGcashUrl') ? el('pwAtGcashUrl').value : '',
          spinStatusUrl: el('pwAtSpinStatusUrl') ? el('pwAtSpinStatusUrl').value : '',
          spinWebhookUrl: el('pwAtSpinUrl') ? el('pwAtSpinUrl').value : '',
        },
        Settings: {
          footer_text: el('pwSetFooterText') ? el('pwSetFooterText').value : '',
          footer_link: el('pwSetFooterLink') ? el('pwSetFooterLink').value : '',
          currency: el('pwSetCurrency') ? el('pwSetCurrency').value : '₱',
          vendoOption: el('pwSetVendoOpt') ? el('pwSetVendoOpt').value : 2,
          loginOption: el('pwSetLoginOpt') ? el('pwSetLoginOpt').value : 0,
          convert_voucher: !!(el('pwSetConvertVoucher') && el('pwSetConvertVoucher').checked),
          custom_theme: !!(el('pwSetCustomTheme') && el('pwSetCustomTheme').checked),
        },
        VendoAddresses: state.vendos.map((v) => ({
          ssid: v.ssid || '',
          vendoName: v.vendoName || '',
          vendoIp: v.vendoIp || '',
          interfaceName: v.interfaceName || '',
        })),
        custom_theme: {
          background: el('pwThBg') ? el('pwThBg').value : '#133467',
          container: el('pwThContainer') ? el('pwThContainer').value : 'white',
          color: el('pwThColor') ? el('pwThColor').value : '#56AEFF',
          textcolor: el('pwThText') ? el('pwThText').value : 'darkblue',
        },
      };
    }

    function populateForm(obj) {
      state.baseObj = deepClone(obj || {});
      state.hasLoaded = true;
      state.customIfaceIdx = {};
      const at = state.baseObj.AranesTechConfig || {};
      const st = state.baseObj.Settings || {};
      const th = state.baseObj.custom_theme || {};

      if (el('pwAtGcash')) el('pwAtGcash').checked = at.enableGcashPay !== false;
      if (el('pwAtSpin')) el('pwAtSpin').checked = at.enableSpinWheel !== false;
      if (el('pwAtKey')) el('pwAtKey').value = at.routerKey != null ? String(at.routerKey) : '';
      if (el('pwAtGcashUrl')) el('pwAtGcashUrl').value = at.gcashWebhookUrl != null ? String(at.gcashWebhookUrl) : '';
      if (el('pwAtSpinStatusUrl')) el('pwAtSpinStatusUrl').value = at.spinStatusUrl != null ? String(at.spinStatusUrl) : '';
      if (el('pwAtSpinUrl')) el('pwAtSpinUrl').value = at.spinWebhookUrl != null ? String(at.spinWebhookUrl) : '';

      if (el('pwSetFooterText')) el('pwSetFooterText').value = st.footer_text != null ? String(st.footer_text) : '';
      if (el('pwSetFooterLink')) el('pwSetFooterLink').value = st.footer_link != null ? String(st.footer_link) : '';
      if (el('pwSetCurrency')) el('pwSetCurrency').value = st.currency != null ? String(st.currency) : '₱';
      if (el('pwSetVendoOpt')) el('pwSetVendoOpt').value = st.vendoOption != null ? String(st.vendoOption) : '2';
      if (el('pwSetLoginOpt')) el('pwSetLoginOpt').value = st.loginOption != null ? String(st.loginOption) : '0';
      if (el('pwSetConvertVoucher')) el('pwSetConvertVoucher').checked = st.convert_voucher !== false;
      if (el('pwSetCustomTheme')) el('pwSetCustomTheme').checked = st.custom_theme !== false;

      state.vendos = Array.isArray(state.baseObj.VendoAddresses)
        ? state.baseObj.VendoAddresses.map((v) => ({
            ssid: (v && v.ssid) || '',
            vendoName: (v && v.vendoName) || '',
            vendoIp: (v && v.vendoIp) || '',
            interfaceName: (v && v.interfaceName) || '',
          }))
        : [];
      renderVendos();

      const bgVal = th.background != null ? String(th.background) : '#133467';
      const contVal = th.container != null ? String(th.container) : 'white';
      const colVal = th.color != null ? String(th.color) : '#56AEFF';
      const txtVal = th.textcolor != null ? String(th.textcolor) : 'darkblue';

      if (el('pwThBg')) el('pwThBg').value = bgVal;
      if (el('pwThBgPick')) el('pwThBgPick').value = normalizeHexForPicker(bgVal, '#133467');
      if (el('pwThContainer')) el('pwThContainer').value = contVal;
      if (el('pwThContainerPick')) el('pwThContainerPick').value = normalizeHexForPicker(contVal, '#ffffff');
      if (el('pwThColor')) el('pwThColor').value = colVal;
      if (el('pwThColorPick')) el('pwThColorPick').value = normalizeHexForPicker(colVal, '#56aeff');
      if (el('pwThText')) el('pwThText').value = txtVal;
      if (el('pwThTextPick')) el('pwThTextPick').value = normalizeHexForPicker(txtVal, '#00008b');
      schedulePortalPreviewUpdate();
    }

    function syncFromRawTextarea() {
      const { ta } = getRawElements();
      if (!ta) return;
      const raw = String(ta.value || '').trim();
      if (!raw) {
        setStatus('Walang laman pa — i-click ang "Reload from MikroTik" o "Load Default Template".', 'info');
        return;
      }
      const parsed = parseSettingsJson(raw);
      if (!parsed.ok) {
        state.mode = 'raw';
        applyModeUi();
        setStatus(parsed.error + ' Mananatili sa Raw JSON mode.', 'err');
        return;
      }
      populateForm(parsed.data);
      state.mode = 'visual';
      applyModeUi();
      setStatus('Na-load ang settings.json sa Visual Editor.', 'ok');
    }

    function bindColorPair(textId, pickerId, fallbackHex) {
      const textInp = el(textId);
      const pickInp = el(pickerId);
      if (!textInp || !pickInp) return;
      pickInp.addEventListener('input', () => {
        textInp.value = pickInp.value;
        schedulePortalPreviewUpdate();
      });
      textInp.addEventListener('input', () => {
        const norm = normalizeHexForPicker(textInp.value, '');
        if (/^#[0-9a-f]{6}$/i.test(textInp.value.trim()) || NAMED_COLORS[textInp.value.trim().toLowerCase()]) {
          pickInp.value = normalizeHexForPicker(textInp.value, fallbackHex);
        } else if (norm) {
          pickInp.value = norm;
        }
        schedulePortalPreviewUpdate();
      });
    }

    function bindLivePreviewListeners() {
      const ids = [
        'pwAtGcash', 'pwAtSpin', 'pwAtKey', 'pwAtGcashUrl', 'pwAtSpinStatusUrl', 'pwAtSpinUrl',
        'pwSetFooterText', 'pwSetFooterLink', 'pwSetCurrency', 'pwSetVendoOpt', 'pwSetLoginOpt',
        'pwSetConvertVoucher', 'pwSetCustomTheme',
      ];
      for (const id of ids) {
        const node = el(id);
        if (!node) continue;
        node.addEventListener(node.type === 'checkbox' ? 'change' : 'input', schedulePortalPreviewUpdate);
      }
    }

    async function sendToMikrotik() {
      if (state.sending) return;
      const edits = readFormEdits();
      for (let i = 0; i < edits.VendoAddresses.length; i++) {
        const check = validateVendoRow(edits.VendoAddresses[i]);
        if (!check.ok) {
          notify('Vendo #' + (i + 1) + ': ' + check.error, 'err');
          return;
        }
      }
      const merged = mergeSettingsJson(state.baseObj, edits);
      const formatted = JSON.stringify(merged, null, 4);
      const { ta } = getRawElements();
      if (ta) {
        ta.disabled = false;
        ta.value = formatted;
      }

      if (!window.confirm('I-send at i-apply sa MikroTik ang settings.json? Papalitan nito ang file sa portal agad.')) {
        return;
      }

      const sendBtn = el('pwSendToMtBtn');
      state.sending = true;
      if (sendBtn) {
        sendBtn.disabled = true;
        sendBtn.textContent = 'Sending sa MikroTik...';
      }
      try {
        const resp = await fetch('/api/files/pisowifi/save-large', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ file: 'settings', content: formatted }),
        });
        const r = await resp.json();
        if (r && r.success) {
          state.baseObj = merged;
          notify('Na-send at na-save ang settings.json sa MikroTik!', 'ok');
        } else {
          notify((r && r.error) || 'Nabigo ang pag-send sa MikroTik.', 'err');
        }
      } catch (e) {
        notify('Error: ' + ((e && e.message) ? e.message : 'network error'), 'err');
      } finally {
        state.sending = false;
        if (sendBtn) {
          sendBtn.disabled = false;
          sendBtn.textContent = 'Run / Send settings.json to MikroTik';
        }
      }
    }

    function mountUi() {
      const { ta } = getRawElements();
      if (!ta || el('pwVisualWrap')) return;

      const wrap = document.createElement('div');
      wrap.id = 'pwVisualWrap';
      wrap.style.marginTop = '8px';
      wrap.innerHTML = `
        <div class="row" style="gap:6px;flex-wrap:wrap;margin-bottom:8px;align-items:center">
          <button type="button" id="pwModeVisual" class="btn-primary btn-sm">Visual Editor</button>
          <button type="button" id="pwModeRaw" class="btn-ghost btn-sm">Raw JSON</button>
          <button type="button" id="pwReloadMtBtn" class="btn-ghost btn-sm">Reload from MikroTik</button>
          <button type="button" id="pwLoadDefaultBtn" class="btn-ghost btn-sm">Load Default Template</button>
        </div>
        <div id="pwVisualStatus" class="hint" style="margin:4px 0 8px;font-weight:600"></div>
        <div id="pwVisualForm">
          <div class="card" style="padding:12px;margin-bottom:10px;border:1px solid var(--border, #cbd5e1)">
            <h3 style="margin:0 0 8px;font-size:14px">AranesTech Online Pay &amp; Spin (AranesTechConfig)</h3>
            <div class="row" style="gap:16px;flex-wrap:wrap;margin-bottom:8px">
              <label style="display:flex;align-items:center;gap:6px;margin:0;font-weight:500">
                <input type="checkbox" id="pwAtGcash" style="width:auto;margin:0" /> Enable GCash / Online Pay
              </label>
              <label style="display:flex;align-items:center;gap:6px;margin:0;font-weight:500">
                <input type="checkbox" id="pwAtSpin" style="width:auto;margin:0" /> Enable Spin Wheel
              </label>
            </div>
            <label style="font-weight:400;font-size:12px">Router Key (routerKey)</label>
            <input id="pwAtKey" placeholder="Your Router Key" />
            <details style="margin-top:8px">
              <summary style="cursor:pointer;font-size:12px;font-weight:600">Webhook URLs (Advanced)</summary>
              <div style="margin-top:8px">
                <label style="font-weight:400;font-size:12px">GCash Webhook URL</label>
                <input id="pwAtGcashUrl" placeholder="https://aranestech.com/suki.html" />
                <label style="font-weight:400;font-size:12px">Spin Status URL</label>
                <input id="pwAtSpinStatusUrl" placeholder="https://aranestech.com/api/spin/status" />
                <label style="font-weight:400;font-size:12px">Spin Webhook URL</label>
                <input id="pwAtSpinUrl" placeholder="https://aranestech.com/api/spin/spin" />
              </div>
            </details>
          </div>

          <div class="card" style="padding:12px;margin-bottom:10px;border:1px solid var(--border, #cbd5e1)">
            <h3 style="margin:0 0 8px;font-size:14px">Portal Settings (Settings)</h3>
            <div class="two">
              <div>
                <label style="font-weight:400;font-size:12px">Footer Text</label>
                <input id="pwSetFooterText" placeholder="AranesTech 2026" />
              </div>
              <div>
                <label style="font-weight:400;font-size:12px">Footer Link</label>
                <input id="pwSetFooterLink" placeholder="https://pisowifi.aranestech.com" />
              </div>
            </div>
            <div class="two">
              <div>
                <label style="font-weight:400;font-size:12px">Currency</label>
                <input id="pwSetCurrency" placeholder="₱" />
              </div>
              <div class="two" style="gap:8px">
                <div>
                  <label style="font-weight:400;font-size:12px">Vendo Option</label>
                  <input id="pwSetVendoOpt" type="number" />
                </div>
                <div>
                  <label style="font-weight:400;font-size:12px">Login Option</label>
                  <input id="pwSetLoginOpt" type="number" />
                </div>
              </div>
            </div>
            <div class="row" style="gap:16px;flex-wrap:wrap;margin-top:8px">
              <label style="display:flex;align-items:center;gap:6px;margin:0;font-weight:500">
                <input type="checkbox" id="pwSetConvertVoucher" style="width:auto;margin:0" /> Convert Voucher
              </label>
              <label style="display:flex;align-items:center;gap:6px;margin:0;font-weight:500">
                <input type="checkbox" id="pwSetCustomTheme" style="width:auto;margin:0" /> Use Custom Theme
              </label>
            </div>
          </div>

          <div class="card" style="padding:12px;margin-bottom:10px;border:1px solid var(--border, #cbd5e1)">
            <div class="row" style="justify-content:space-between;align-items:center;gap:6px;flex-wrap:wrap;margin-bottom:4px">
              <h3 style="margin:0;font-size:14px">Vendo Addresses (VendoAddresses)</h3>
              <div class="row" style="gap:6px;flex-wrap:wrap">
                <button type="button" id="pwRefreshIfacesBtn" class="btn-ghost btn-sm">Refresh Interfaces</button>
                <button type="button" id="pwAddVendoBtn" class="btn-ghost btn-sm">+ Add Vendo</button>
              </div>
            </div>
            <div id="pwIfacesHint" class="hint" style="margin:0 0 6px;font-size:11.5px"></div>
            <div id="pwVendoList"></div>
          </div>

          <div class="card" style="padding:12px;margin-bottom:10px;border:1px solid var(--border, #cbd5e1)">
            <h3 style="margin:0 0 8px;font-size:14px">Custom Theme Colors (custom_theme)</h3>
            <div class="two">
              <div>
                <label style="font-weight:400;font-size:12px">Background</label>
                <div class="row" style="gap:6px;align-items:center">
                  <input type="color" id="pwThBgPick" style="width:42px;height:36px;padding:2px;flex:none" />
                  <input id="pwThBg" placeholder="#133467" style="flex:1" />
                </div>
              </div>
              <div>
                <label style="font-weight:400;font-size:12px">Container</label>
                <div class="row" style="gap:6px;align-items:center">
                  <input type="color" id="pwThContainerPick" style="width:42px;height:36px;padding:2px;flex:none" />
                  <input id="pwThContainer" placeholder="white" style="flex:1" />
                </div>
              </div>
            </div>
            <div class="two">
              <div>
                <label style="font-weight:400;font-size:12px">Accent Color</label>
                <div class="row" style="gap:6px;align-items:center">
                  <input type="color" id="pwThColorPick" style="width:42px;height:36px;padding:2px;flex:none" />
                  <input id="pwThColor" placeholder="#56AEFF" style="flex:1" />
                </div>
              </div>
              <div>
                <label style="font-weight:400;font-size:12px">Text Color</label>
                <div class="row" style="gap:6px;align-items:center">
                  <input type="color" id="pwThTextPick" style="width:42px;height:36px;padding:2px;flex:none" />
                  <input id="pwThText" placeholder="darkblue" style="flex:1" />
                </div>
              </div>
            </div>

            <div style="margin-top:14px;padding-top:12px;border-top:1px solid var(--border, #cbd5e1)">
              <div class="row" style="justify-content:space-between;align-items:center;gap:8px;flex-wrap:wrap;margin-bottom:8px">
                <strong style="font-size:13px">Live Portal Preview (Cellphone View)</strong>
                <div class="row" style="gap:6px;flex-wrap:wrap;align-items:center">
                  <select id="pwPreviewPortalSelect" style="width:auto;min-width:210px">
                    <option value="">Naglo-load ng themes...</option>
                  </select>
                  <button type="button" id="pwRefreshPreviewBtn" class="btn-ghost btn-sm">Refresh Preview</button>
                </div>
              </div>
              <div id="pwPreviewStatus" class="hint" style="margin:0 0 10px;font-size:12px"></div>
              <div id="pwThemePreview" style="display:flex;justify-content:center;padding:8px 0">
                <div style="width:375px;max-width:100%;border-radius:28px;padding:10px;background:#111827;box-shadow:0 12px 30px rgba(0,0,0,0.35)">
                  <div style="width:92px;height:6px;border-radius:999px;background:#374151;margin:2px auto 10px"></div>
                  <iframe
                    id="pwPreviewIframe"
                    sandbox="allow-scripts allow-forms allow-modals"
                    title="Portal Cellphone Preview"
                    style="width:100%;height:667px;border:0;border-radius:18px;background:#ffffff;display:block"
                  ></iframe>
                </div>
              </div>
            </div>
          </div>

          <button type="button" id="pwSendToMtBtn" class="btn-primary" style="width:100%;margin-top:4px;margin-bottom:8px">
            Run / Send settings.json to MikroTik
          </button>
        </div>
      `;

      ta.parentNode.insertBefore(wrap, ta);

      el('pwModeVisual').addEventListener('click', () => {
        if (state.mode === 'visual') return;
        const parsed = parseSettingsJson(ta.value);
        if (!parsed.ok) {
          notify(parsed.error + ' Ayusin muna sa Raw JSON.', 'err');
          return;
        }
        populateForm(parsed.data);
        state.mode = 'visual';
        applyModeUi();
        setStatus('Switched to Visual Editor.', 'ok');
      });

      el('pwModeRaw').addEventListener('click', () => {
        if (state.mode === 'raw') return;
        if (state.hasLoaded || ta.value.trim() === '') {
          const merged = mergeSettingsJson(state.baseObj, readFormEdits());
          ta.disabled = false;
          ta.value = JSON.stringify(merged, null, 4);
        }
        state.mode = 'raw';
        applyModeUi();
      });

      el('pwReloadMtBtn').addEventListener('click', () => {
        if (typeof window.loadPisowifiConfig === 'function') {
          window.loadPisowifiConfig();
        }
      });

      el('pwLoadDefaultBtn').addEventListener('click', () => {
        populateForm(DEFAULT_SETTINGS_JSON);
        ta.disabled = false;
        ta.value = JSON.stringify(DEFAULT_SETTINGS_JSON, null, 4);
        state.mode = 'visual';
        applyModeUi();
        notify('Default template loaded — i-edit at i-click "Run / Send settings.json to MikroTik".', 'ok');
      });

      el('pwRefreshIfacesBtn').addEventListener('click', loadRouterInterfaces);

      el('pwAddVendoBtn').addEventListener('click', () => {
        state.vendos.push({
          ssid: '',
          vendoName: '',
          vendoIp: '',
          interfaceName: state.interfaces[0] || 'Bridgehotspot',
        });
        renderVendos();
        schedulePortalPreviewUpdate();
      });

      el('pwPreviewPortalSelect').addEventListener('change', (ev) => {
        const pid = ev.target.value;
        state.selectedPortalId = pid;
        if (pid) loadPortalPreviewHtml(pid, false);
      });

      el('pwRefreshPreviewBtn').addEventListener('click', () => {
        loadPortalsForPreview(true);
      });

      el('pwSendToMtBtn').addEventListener('click', sendToMikrotik);

      bindColorPair('pwThBg', 'pwThBgPick', '#133467');
      bindColorPair('pwThContainer', 'pwThContainerPick', '#ffffff');
      bindColorPair('pwThColor', 'pwThColorPick', '#56aeff');
      bindColorPair('pwThText', 'pwThTextPick', '#00008b');
      bindLivePreviewListeners();

      populateForm(DEFAULT_SETTINGS_JSON);
      state.hasLoaded = false;
      applyModeUi();
      if (ta.value && ta.value.trim()) {
        syncFromRawTextarea();
      } else {
        setStatus('I-click ang "Refresh" o "Reload from MikroTik" para basahin ang settings.json.', 'info');
      }
      loadRouterInterfaces();
      loadPortalsForPreview(false);
    }

    function wrapLoaders() {
      if (typeof window.loadPisowifiConfig === 'function' && !window.loadPisowifiConfig.__pwWrapped) {
        const origLoad = window.loadPisowifiConfig;
        const wrapped = async function () {
          const out = await origLoad.apply(this, arguments);
          syncFromRawTextarea();
          loadRouterInterfaces();
          loadPortalsForPreview(false);
          return out;
        };
        wrapped.__pwWrapped = true;
        window.loadPisowifiConfig = wrapped;
      }
      if (typeof window.fetchLargePisowifiFile === 'function' && !window.fetchLargePisowifiFile.__pwWrapped) {
        const origFetch = window.fetchLargePisowifiFile;
        const wrappedFetch = async function (key) {
          const out = await origFetch.apply(this, arguments);
          if (key === 'settings') syncFromRawTextarea();
          return out;
        };
        wrappedFetch.__pwWrapped = true;
        window.fetchLargePisowifiFile = wrappedFetch;
      }
    }

    function init() {
      mountUi();
      wrapLoaders();
    }

    if (document.readyState === 'loading') {
      document.addEventListener('DOMContentLoaded', init);
    } else {
      init();
    }
  }

  return {
    DEFAULT_SETTINGS_JSON,
    parseSettingsJson,
    validateVendoRow,
    mergeSettingsJson,
    normalizeHexForPicker,
    extractRouterInterfaces,
    buildInterfaceOptions,
    injectSettingsIntoPreviewHtml,
    bootBrowser,
  };
});

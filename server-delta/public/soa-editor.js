(function () {
  'use strict';

  const PLACEHOLDERS = [
    '{{ispName}}',
    '{{customerName}}',
    '{{soaNo}}',
    '{{amount}}',
    '{{serviceType}}',
    '{{nextDue}}',
    '{{balance}}',
    '{{refNo}}',
    '{{creditsAdded}}',
    '{{creditsBalance}}',
    '{{daysLeft}}',
  ];

  let soaState = {
    settings: null,
    canEdit: false,
    isSuperAdmin: false,
    activeSvc: 'pppoe',
    histSvc: 'all',
    loaded: false,
  };

  function el(id) { return document.getElementById(id); }

  function esc(s) {
    return String(s == null ? '' : s)
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }

  function showMsg(id, txt, isErr) {
    const n = el(id);
    if (!n) return;
    n.textContent = txt || '';
    n.style.color = isErr ? '#dc2626' : '#0f766e';
  }

  function mountUi() {
    const host = el('soaEditorMount');
    if (!host || host.dataset.mounted === '1') return;
    host.dataset.mounted = '1';
    host.innerHTML = `
      <div class="card full" id="soaEditorCard">
        <h2>SOA / Payment Acknowledgement PDF &amp; Format Editor</h2>
        <p class="hint">Kusang nagpapadala ng <strong>Statement of Account / Payment Acknowledgement PDF</strong> (BIR-safe, walang "Official Receipt") sa email pag na-approve ang GCash / QR payment ng <strong>IPoE</strong>, <strong>PPPoE</strong>, o <strong>VPN Top-Up</strong> users. Pwede ring i-preview o i-print sa <strong>58mm thermal printer</strong>.</p>
        <div class="two">
          <div>
            <label>ISP / Business Name</label>
            <input id="soa-ispName" maxlength="80" placeholder="hal. AranesTech ISP" />
          </div>
          <div>
            <label>Contact Number / Info</label>
            <input id="soa-contact" maxlength="80" placeholder="hal. 0917-123-4567" />
          </div>
        </div>
        <div class="two" style="margin-top:8px">
          <div>
            <label>Address (opsyonal)</label>
            <input id="soa-address" maxlength="160" placeholder="hal. Iriga City, Camarines Sur" />
          </div>
          <div>
            <label>Logo (opsyonal, PNG/JPG/WebP &lt; 200KB)</label>
            <input id="soa-logo" type="file" accept="image/png,image/jpeg,image/webp" />
          </div>
        </div>
        <div id="soa-logoPrev" style="margin:8px 0"></div>
        <div class="two">
          <div>
            <label>Document Label (BIR-safe)</label>
            <input id="soa-docTitle" maxlength="80" list="soa-title-presets" placeholder="PAYMENT ACKNOWLEDGEMENT / SOA" />
            <datalist id="soa-title-presets">
              <option value="PAYMENT ACKNOWLEDGEMENT / SOA"></option>
              <option value="STATEMENT OF ACCOUNT"></option>
              <option value="PAYMENT ACKNOWLEDGEMENT RECEIPT"></option>
            </datalist>
          </div>
          <div>
            <label>Reference Prefix (bawal ang OR)</label>
            <input id="soa-prefix" maxlength="10" placeholder="SOA" />
          </div>
        </div>
        <div style="margin-top:8px">
          <label>Footer Disclaimer</label>
          <textarea id="soa-disclaimer" rows="2" maxlength="300"></textarea>
        </div>

        <h3 style="margin:16px 0 6px;font-size:13px">Auto-Send Email kapag na-approve ang bayad</h3>
        <div class="row" style="gap:14px;flex-wrap:wrap">
          <label style="display:inline-flex;gap:6px;align-items:center;margin:0"><input type="checkbox" id="soa-auto-gcash"> IPoE / PPPoE GCash</label>
          <label style="display:inline-flex;gap:6px;align-items:center;margin:0"><input type="checkbox" id="soa-auto-vpn"> VPN Top-Up (GCash/QR)</label>
          <label style="display:inline-flex;gap:6px;align-items:center;margin:0"><input type="checkbox" id="soa-auto-paymongo"> PayMongo</label>
          <label style="display:inline-flex;gap:6px;align-items:center;margin:0"><input type="checkbox" id="soa-auto-cash"> Cash</label>
        </div>

        <h3 style="margin:16px 0 6px;font-size:13px">Mga Field na Ipapakita</h3>
        <div class="row" style="gap:14px;flex-wrap:wrap">
          <label style="display:inline-flex;gap:6px;align-items:center;margin:0"><input type="checkbox" id="soa-f-plan"> Plan / Service</label>
          <label style="display:inline-flex;gap:6px;align-items:center;margin:0"><input type="checkbox" id="soa-f-method"> Method &amp; Ref</label>
          <label style="display:inline-flex;gap:6px;align-items:center;margin:0"><input type="checkbox" id="soa-f-amount"> Amount Paid</label>
          <label style="display:inline-flex;gap:6px;align-items:center;margin:0"><input type="checkbox" id="soa-f-balance"> Balance</label>
          <label style="display:inline-flex;gap:6px;align-items:center;margin:0"><input type="checkbox" id="soa-f-due"> Next Due</label>
          <label style="display:inline-flex;gap:6px;align-items:center;margin:0"><input type="checkbox" id="soa-f-credits"> VPN Credits</label>
          <label style="display:inline-flex;gap:6px;align-items:center;margin:0"><input type="checkbox" id="soa-f-by"> Processed By</label>
          <label style="display:inline-flex;gap:6px;align-items:center;margin:0"><input type="checkbox" id="soa-f-disc"> Disclaimer</label>
        </div>

        <h3 style="margin:18px 0 8px;font-size:13px">Customization per Service (Pasasalamat &amp; Email Subject)</h3>
        <div class="row" style="gap:6px;margin-bottom:10px;flex-wrap:wrap">
          <button type="button" class="btn-ghost btn-sm soa-svc-btn" data-svc="ipoe">IPoE</button>
          <button type="button" class="btn-ghost btn-sm soa-svc-btn active" data-svc="pppoe">PPPoE</button>
          <button type="button" class="btn-ghost btn-sm soa-svc-btn" data-svc="vpn">VPN Top-Up</button>
        </div>
        <div>
          <label>Email Subject</label>
          <input id="soa-tpl-subject" maxlength="140" />
        </div>
        <div style="margin-top:8px">
          <label>Mensahe / Pasasalamat</label>
          <textarea id="soa-tpl-thankYou" rows="3" maxlength="800"></textarea>
        </div>
        <div class="row" style="gap:6px;flex-wrap:wrap;margin:6px 0">
          ${PLACEHOLDERS.map((p) => `<button type="button" class="btn-ghost btn-sm soa-ph-btn" data-ph="${esc(p)}" style="font-size:11px;padding:3px 8px">${esc(p)}</button>`).join('')}
        </div>
        <div>
          <label>Extra Note (opsyonal)</label>
          <input id="soa-tpl-extraNote" maxlength="400" placeholder="hal. Support: fb.com/aranestech" />
        </div>

        <div class="row" style="gap:8px;flex-wrap:wrap;margin-top:14px;align-items:center">
          <button type="button" class="btn-primary" id="soa-saveBtn">I-save ang SOA Format</button>
          <button type="button" class="btn-ghost btn-sm" id="soa-prevPdfBtn">Preview A4 PDF</button>
          <button type="button" class="btn-ghost btn-sm" id="soa-prevThermalBtn">Preview 58mm Thermal</button>
          <span class="hint" id="soa-msg"></span>
        </div>

        <div class="row" style="gap:8px;flex-wrap:wrap;margin-top:12px;align-items:center">
          <input id="soa-testEmail" type="email" placeholder="Test email address..." style="max-width:260px" />
          <button type="button" class="btn-ghost btn-sm" id="soa-testSendBtn">Send Test Email</button>
          <span class="hint" id="soa-testMsg"></span>
        </div>
        <div id="soa-previewBox" style="margin-top:12px"></div>
      </div>

      <div class="card full" id="soaHistoryCard">
        <h2>SOA / Acknowledgement History <span class="row" style="display:inline-flex"><button type="button" class="btn-ghost btn-sm" id="soa-histRefresh">Refresh</button></span></h2>
        <div class="row" style="gap:6px;margin-bottom:10px;flex-wrap:wrap;align-items:center">
          <button type="button" class="btn-ghost btn-sm soa-hf active" data-hf="all">Lahat</button>
          <button type="button" class="btn-ghost btn-sm soa-hf" data-hf="ipoe">IPoE</button>
          <button type="button" class="btn-ghost btn-sm soa-hf" data-hf="pppoe">PPPoE</button>
          <button type="button" class="btn-ghost btn-sm soa-hf" data-hf="vpn">VPN</button>
          <input id="soa-histSearch" placeholder="Hanapin ang SOA #, pangalan, email..." style="max-width:240px;margin-left:auto" />
        </div>
        <div id="soaHistoryTable"><span class="empty">Naglo-load...</span></div>
      </div>
    `;

    bindEvents();
  }

  function pullCurrentTemplateIntoState() {
    if (!soaState.settings) return;
    const svc = soaState.activeSvc;
    soaState.settings.templates[svc] = {
      subject: (el('soa-tpl-subject').value || '').trim(),
      thankYou: (el('soa-tpl-thankYou').value || '').trim(),
      extraNote: (el('soa-tpl-extraNote').value || '').trim(),
    };
  }

  function renderActiveTemplate() {
    if (!soaState.settings) return;
    const svc = soaState.activeSvc;
    const tpl = (soaState.settings.templates && soaState.settings.templates[svc]) || {};
    el('soa-tpl-subject').value = tpl.subject || '';
    el('soa-tpl-thankYou').value = tpl.thankYou || '';
    el('soa-tpl-extraNote').value = tpl.extraNote || '';
    document.querySelectorAll('.soa-svc-btn').forEach((b) => {
      b.classList.toggle('active', b.dataset.svc === svc);
    });
  }

  function renderLogoPreview() {
    const box = el('soa-logoPrev');
    if (!box || !soaState.settings) return;
    const url = soaState.settings.logoDataUrl || '';
    if (!url) {
      box.innerHTML = '';
      return;
    }
    box.innerHTML = `<img src="${esc(url)}" alt="Logo" style="max-height:56px;border-radius:6px;border:1px solid #cbd5e1;padding:2px;background:#fff;vertical-align:middle" /> <button type="button" class="btn-ghost btn-sm" id="soa-clearLogo">Alisin</button>`;
    const clr = el('soa-clearLogo');
    if (clr) {
      clr.onclick = () => {
        soaState.settings.logoDataUrl = '';
        renderLogoPreview();
      };
    }
  }

  function fillForm(s) {
    soaState.settings = JSON.parse(JSON.stringify(s));
    el('soa-ispName').value = s.ispName || '';
    el('soa-contact').value = s.contact || '';
    el('soa-address').value = s.address || '';
    el('soa-docTitle').value = s.documentTitle || 'PAYMENT ACKNOWLEDGEMENT / SOA';
    el('soa-prefix').value = s.soaPrefix || 'SOA';
    el('soa-disclaimer').value = s.disclaimer || '';
    el('soa-auto-gcash').checked = !!(s.autoSend && s.autoSend.gcash);
    el('soa-auto-vpn').checked = !!(s.autoSend && s.autoSend.vpnTopup);
    el('soa-auto-paymongo').checked = !!(s.autoSend && s.autoSend.paymongo);
    el('soa-auto-cash').checked = !!(s.autoSend && s.autoSend.cash);
    el('soa-f-plan').checked = !!(s.fields && s.fields.showPlan);
    el('soa-f-method').checked = !!(s.fields && s.fields.showMethodRef);
    el('soa-f-amount').checked = !!(s.fields && s.fields.showAmount);
    el('soa-f-balance').checked = !!(s.fields && s.fields.showBalance);
    el('soa-f-due').checked = !!(s.fields && s.fields.showNextDue);
    el('soa-f-credits').checked = !!(s.fields && s.fields.showCredits);
    el('soa-f-by').checked = !!(s.fields && s.fields.showProcessedBy);
    el('soa-f-disc').checked = !!(s.fields && s.fields.showDisclaimer);
    renderLogoPreview();
    renderActiveTemplate();
    el('soa-saveBtn').disabled = !soaState.canEdit;
    el('soa-testSendBtn').disabled = !soaState.canEdit;
  }

  function collectPayload() {
    pullCurrentTemplateIntoState();
    return {
      ispName: el('soa-ispName').value.trim(),
      contact: el('soa-contact').value.trim(),
      address: el('soa-address').value.trim(),
      logoDataUrl: (soaState.settings && soaState.settings.logoDataUrl) || '',
      documentTitle: el('soa-docTitle').value.trim(),
      soaPrefix: el('soa-prefix').value.trim().toUpperCase(),
      disclaimer: el('soa-disclaimer').value.trim(),
      autoSend: {
        gcash: el('soa-auto-gcash').checked,
        vpnTopup: el('soa-auto-vpn').checked,
        paymongo: el('soa-auto-paymongo').checked,
        cash: el('soa-auto-cash').checked,
      },
      fields: {
        showPlan: el('soa-f-plan').checked,
        showMethodRef: el('soa-f-method').checked,
        showAmount: el('soa-f-amount').checked,
        showBalance: el('soa-f-balance').checked,
        showNextDue: el('soa-f-due').checked,
        showCredits: el('soa-f-credits').checked,
        showProcessedBy: el('soa-f-by').checked,
        showDisclaimer: el('soa-f-disc').checked,
      },
      templates: soaState.settings.templates,
    };
  }

  function bindEvents() {
    document.querySelectorAll('.soa-svc-btn').forEach((btn) => {
      btn.onclick = () => {
        pullCurrentTemplateIntoState();
        soaState.activeSvc = btn.dataset.svc;
        renderActiveTemplate();
      };
    });

    document.querySelectorAll('.soa-ph-btn').forEach((btn) => {
      btn.onclick = () => {
        const ta = el('soa-tpl-thankYou');
        const ph = btn.dataset.ph;
        const start = ta.selectionStart || ta.value.length;
        const end = ta.selectionEnd || ta.value.length;
        ta.value = ta.value.slice(0, start) + ph + ta.value.slice(end);
        ta.focus();
      };
    });

    el('soa-logo').onchange = (ev) => {
      const file = ev.target.files && ev.target.files[0];
      if (!file) return;
      if (file.size > 190 * 1024) {
        showMsg('soa-msg', 'Masyadong malaki ang logo (max ~190KB).', true);
        return;
      }
      const reader = new FileReader();
      reader.onload = () => {
        if (!soaState.settings) return;
        soaState.settings.logoDataUrl = String(reader.result || '');
        renderLogoPreview();
      };
      reader.readAsDataURL(file);
    };

    el('soa-saveBtn').onclick = async () => {
      showMsg('soa-msg', 'Sine-save...');
      try {
        const r = await fetch('/api/isp-app/soa/settings', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify(collectPayload()),
        });
        const j = await r.json();
        if (!j.success) return showMsg('soa-msg', j.error || 'Error sa pag-save.', true);
        fillForm(j.data.settings);
        showMsg('soa-msg', 'Na-save na ang SOA format!');
      } catch (e) {
        showMsg('soa-msg', e.message || 'Network error.', true);
      }
    };

    el('soa-prevPdfBtn').onclick = () => {
      window.open('/api/isp-app/soa/preview/pdf?serviceType=' + encodeURIComponent(soaState.activeSvc) + '&t=' + Date.now(), '_blank');
    };

    el('soa-prevThermalBtn').onclick = () => {
      const url = '/api/isp-app/soa/preview/thermal.png?serviceType=' + encodeURIComponent(soaState.activeSvc) + '&t=' + Date.now();
      el('soa-previewBox').innerHTML = `<div style="display:inline-block;padding:12px;background:#e2e8f0;border-radius:10px"><img src="${url}" alt="58mm Thermal Preview" style="width:260px;display:block;border-radius:4px;box-shadow:0 4px 12px rgba(0,0,0,.15)" /></div>`;
    };

    el('soa-testSendBtn').onclick = async () => {
      const email = el('soa-testEmail').value.trim();
      if (!email) return showMsg('soa-testMsg', 'Maglagay muna ng email.', true);
      showMsg('soa-testMsg', 'Nagpapadala...');
      try {
        const r = await fetch('/api/isp-app/soa/test-email', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ email, serviceType: soaState.activeSvc }),
        });
        const j = await r.json();
        if (!j.success) return showMsg('soa-testMsg', j.error || 'Hindi naipadala.', true);
        showMsg('soa-testMsg', 'Naipadala ang test SOA PDF sa ' + email + '!');
      } catch (e) {
        showMsg('soa-testMsg', e.message || 'Network error.', true);
      }
    };

    el('soa-histRefresh').onclick = () => loadHistory();
    el('soa-histSearch').oninput = () => loadHistory();
    document.querySelectorAll('.soa-hf').forEach((btn) => {
      btn.onclick = () => {
        soaState.histSvc = btn.dataset.hf;
        document.querySelectorAll('.soa-hf').forEach((b) => b.classList.toggle('active', b.dataset.hf === soaState.histSvc));
        loadHistory();
      };
    });
  }

  async function loadSettings() {
    try {
      const r = await fetch('/api/isp-app/soa/settings');
      const j = await r.json();
      if (!j.success) return;
      soaState.canEdit = !!j.data.canEdit;
      soaState.isSuperAdmin = !!j.data.isSuperAdmin;
      fillForm(j.data.settings);
    } catch (_e) {}
  }

  async function loadHistory() {
    const box = el('soaHistoryTable');
    if (!box) return;
    const q = (el('soa-histSearch') && el('soa-histSearch').value.trim()) || '';
    try {
      const r = await fetch('/api/isp-app/soa/records?serviceType=' + encodeURIComponent(soaState.histSvc) + '&q=' + encodeURIComponent(q));
      const j = await r.json();
      const items = (j.success && j.data && j.data.items) || [];
      if (!items.length) {
        box.innerHTML = '<span class="empty">Wala pang SOA record.</span>';
        return;
      }
      box.innerHTML = `
        <div class="table-wrap"><table>
          <thead><tr><th>SOA #</th><th>Customer</th><th>Service</th><th>Amount</th><th>Email</th><th>Actions</th></tr></thead>
          <tbody>
            ${items.map((it) => {
              const st = it.emailStatus === 'sent' ? '<span style="color:#0f766e;font-weight:600">Sent</span>'
                : (it.emailStatus === 'skipped_no_email' ? '<span style="color:#b45309">No Email</span>'
                  : (it.emailStatus === 'failed' ? '<span style="color:#dc2626">Failed</span>' : '<span class="hint">' + esc(it.emailStatus) + '</span>'));
              return `<tr>
                <td><strong>${esc(it.soaNo)}</strong><br><span class="hint">${esc(String(it.paidAt || '').slice(0, 10))}</span></td>
                <td>${esc(it.customerName || it.customerUsername)}<br><span class="hint">${esc(it.customerEmail || '—')}</span></td>
                <td>${esc(String(it.serviceType || '').toUpperCase())}</td>
                <td>PHP ${Number(it.amount || 0).toFixed(2)}</td>
                <td>${st}</td>
                <td style="white-space:nowrap">
                  <a class="btn-ghost btn-sm" href="/api/isp-app/soa/records/${encodeURIComponent(it.id)}/pdf" target="_blank">PDF</a>
                  <a class="btn-ghost btn-sm" href="/api/isp-app/soa/records/${encodeURIComponent(it.id)}/thermal.png" target="_blank">58mm</a>
                  <button type="button" class="btn-ghost btn-sm" onclick="window.soaResend('${esc(it.id)}','${esc(it.customerEmail || '')}')">Resend</button>
                </td>
              </tr>`;
            }).join('')}
          </tbody>
        </table></div>
      `;
    } catch (_e) {
      box.innerHTML = '<span class="empty">Hindi ma-load ang SOA history.</span>';
    }
  }

  window.soaResend = async function (id, curEmail) {
    let email = curEmail || '';
    if (!email) {
      email = prompt('Walang naka-save na email. Ilagay ang email ng customer:', '') || '';
      if (!email.trim()) return;
    }
    try {
      const r = await fetch('/api/isp-app/soa/records/' + encodeURIComponent(id) + '/resend', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ email: email.trim() }),
      });
      const j = await r.json();
      alert(j.success ? ('Naipadala na ang SOA PDF sa ' + (j.data.record.customerEmail || email) + '!') : (j.error || 'Failed.'));
      loadHistory();
    } catch (e) {
      alert(e.message || 'Network error.');
    }
  };

  window.loadSoaEditor = async function () {
    mountUi();
    await loadSettings();
    await loadHistory();
  };

  // Auto-load when Payments tab opens
  const origLoadPayments = window.loadPayments;
  if (typeof origLoadPayments === 'function') {
    window.loadPayments = function () {
      const out = origLoadPayments.apply(this, arguments);
      setTimeout(() => { window.loadSoaEditor(); }, 50);
      return out;
    };
  }
  document.addEventListener('DOMContentLoaded', () => {
    if (el('soaEditorMount')) mountUi();
  });
})();

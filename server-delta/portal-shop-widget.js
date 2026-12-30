'use strict';

const SHOP_WIDGET_MARKER = '<!-- ARANESTECH-VENDO-SHOP-WIDGET -->';
const SHOP_WIDGET_END_MARKER = '<!-- /ARANESTECH-VENDO-SHOP-WIDGET -->';

function buildPortalShopWidgetSnippet() {
  return [
    SHOP_WIDGET_MARKER,
    '<style>',
    '.vs-card{border-radius:14px;overflow:hidden;background:#ffffff;color:#0f172a;box-shadow:0 8px 22px rgba(0,0,0,0.22);border:1.5px solid #c2410c;font-family:system-ui,-apple-system,"Segoe UI",Roboto,sans-serif}',
    '.vs-head{padding:11px 12px;color:#ffffff;display:flex;align-items:center;justify-content:space-between;gap:8px}',
    '.vs-title{font-size:14px;font-weight:800;line-height:1.2;margin:0}',
    '.vs-sub{font-size:11px;opacity:0.92;margin-top:2px}',
    '.vs-badge{font-size:10px;font-weight:800;padding:3px 8px;border-radius:999px;white-space:nowrap;flex:none;letter-spacing:0.3px}',
    '.vs-open{background:#dcfce7;color:#14532d}',
    '.vs-closed{background:#fef3c7;color:#78350f}',
    '.vs-menu{padding:6px 12px 2px}',
    '.vs-item{display:flex;align-items:center;justify-content:space-between;gap:8px;padding:7px 0;border-bottom:1px dashed #e2e8f0;text-decoration:none;color:#0f172a;font-size:12.5px}',
    '.vs-item:last-child{border-bottom:0}',
    '.vs-item-name{font-weight:600;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}',
    '.vs-item-price{font-weight:800;white-space:nowrap}',
    '.vs-cta-wrap{padding:10px 12px 12px}',
    '.vs-cta{display:block;width:100%;box-sizing:border-box;text-align:center;text-decoration:none;color:#ffffff !important;font-weight:800;font-size:13.5px;padding:10px 12px;border-radius:10px;letter-spacing:0.2px}',
    '</style>',
    '<div id="vendoShopWrap" style="display:none;margin:12px 0;text-align:left"></div>',
    '<script>',
    '(function(){',
    '  var wrap=document.getElementById("vendoShopWrap");',
    '  if(!wrap)return;',
    '  var SHOP_BASE="https://shop.aranestech.com";',
    '  var DEF_P="#c2410c",DEF_S="#7c2d12";',
    '  function esc(s){return String(s==null?"":s).replace(/&/g,"&amp;").replace(/</g,"&lt;").replace(/>/g,"&gt;").replace(/"/g,"&quot;");}',
    '  function safeColor(c,fb){var s=String(c||"").trim();return /^#[0-9a-fA-F]{3,8}$/.test(s)||/^[a-zA-Z]{3,20}$/.test(s)?s:fb;}',
    '  function extractSlug(shop){',
    '    if(!shop||typeof shop!=="object")return "";',
    '    var raw=String(shop.slug||"").trim();',
    '    if(!raw&&shop.url)raw=String(shop.url).trim();',
    '    if(/^https?:\\/\\//i.test(raw)){',
    '      var m=raw.match(/^https?:\\/\\/[^\\/]+\\/([^\\/?#]+)/i);',
    '      raw=m?m[1]:"";',
    '    }',
    '    raw=raw.replace(/^\\/+|\\/+$/g,"").split("?")[0].split("#")[0];',
    '    return /^[a-z0-9-]+$/i.test(raw)?raw.toLowerCase():"";',
    '  }',
    '  function getSettings(cb){',
    '    if(window.__PORTAL_SETTINGS__){',
    '      try{cb(typeof window.__PORTAL_SETTINGS__==="string"?JSON.parse(window.__PORTAL_SETTINGS__):window.__PORTAL_SETTINGS__);return;}catch(e){}',
    '    }',
    '    if(typeof window.fetch==="function"){',
    '      window.fetch("settings.json?t="+Date.now()).then(function(r){return r.text();}).then(function(t){',
    '        try{cb(JSON.parse(t));}catch(e){cb(null);}',
    '      }).catch(function(){cb(null);});',
    '      return;',
    '    }',
    '    try{',
    '      var x=new XMLHttpRequest();',
    '      x.open("GET","settings.json?t="+Date.now(),true);',
    '      x.onreadystatechange=function(){if(x.readyState===4){if(x.status===200){try{cb(JSON.parse(x.responseText));}catch(e){cb(null);}}else cb(null);}};',
    '      x.send();',
    '    }catch(e){cb(null);}',
    '  }',
    '  function getLiveStore(slug,cb){',
    '    var url=SHOP_BASE+"/api/public/stores/"+encodeURIComponent(slug);',
    '    var done=false;',
    '    function fin(d){if(done)return;done=true;cb(d);}',
    '    var timer=setTimeout(function(){fin(null);},6000);',
    '    if(typeof window.fetch==="function"){',
    '      window.fetch(url).then(function(r){return r.ok?r.json():null;}).then(function(j){clearTimeout(timer);fin(j);}).catch(function(){clearTimeout(timer);fin(null);});',
    '      return;',
    '    }',
    '    try{',
    '      var x=new XMLHttpRequest();',
    '      x.open("GET",url,true);',
    '      x.onreadystatechange=function(){if(x.readyState===4){clearTimeout(timer);if(x.status>=200&&x.status<300){try{fin(JSON.parse(x.responseText));}catch(e){fin(null);}}else fin(null);}};',
    '      x.onerror=function(){clearTimeout(timer);fin(null);};',
    '      x.send();',
    '    }catch(e){clearTimeout(timer);fin(null);}',
    '  }',
    '  function renderCard(opts){',
    '    var p=safeColor(opts.primary,DEF_P);',
    '    var sec=safeColor(opts.secondary,DEF_S);',
    '    var grad="linear-gradient(135deg,"+p+","+sec+")";',
    '    var badge="";',
    '    if(opts.statusKnown){',
    '      badge=opts.isOpen?"<span class=\\"vs-badge vs-open\\">BUKAS</span>":"<span class=\\"vs-badge vs-closed\\">SARADO</span>";',
    '    }',
    '    var subParts=[];',
    '    if(opts.hours)subParts.push(esc(opts.hours));',
    '    if(opts.freeWifiMin>0)subParts.push("+"+esc(opts.freeWifiMin)+"m Free WiFi");',
    '    var subHtml=subParts.length?"<div class=\\"vs-sub\\">"+subParts.join(" &middot; ")+"</div>":"";',
    '    var menuHtml="";',
    '    if(opts.showMenu&&opts.items&&opts.items.length){',
    '      var rows="";',
    '      for(var i=0;i<opts.items.length;i++){',
    '        var it=opts.items[i];',
    '        var pr=Number(it.price)||0;',
    '        rows+="<a class=\\"vs-item\\" href=\\""+esc(opts.url)+"\\" target=\\"_blank\\" rel=\\"noopener\\">"+',
    '          "<span class=\\"vs-item-name\\">&bull; "+esc(it.name)+"</span>"+',
    '          "<span class=\\"vs-item-price\\" style=\\"color:"+esc(p)+"\\">&#8369;"+esc(pr%1===0?pr.toFixed(0):pr.toFixed(2))+"</span></a>";',
    '      }',
    '      menuHtml="<div class=\\"vs-menu\\">"+rows+"</div>";',
    '    }',
    '    wrap.innerHTML="<div class=\\"vs-card\\" style=\\"border-color:"+esc(p)+"\\">"+',
    '      "<div class=\\"vs-head\\" style=\\"background:"+esc(grad)+"\\">"+',
    '      "<div style=\\"min-width:0\\"><div class=\\"vs-title\\">&#127869;&#65039; "+esc(opts.name)+"</div>"+subHtml+"</div>"+',
    '      badge+"</div>"+menuHtml+',
    '      "<div class=\\"vs-cta-wrap\\"><a class=\\"vs-cta\\" href=\\""+esc(opts.url)+"\\" target=\\"_blank\\" rel=\\"noopener\\" style=\\"background:"+esc(grad)+"\\">Order Now sa Tindahan &rarr;</a></div></div>";',
    '    wrap.style.display="block";',
    '  }',
    '  function run(){',
    '    getSettings(function(cfg){',
    '      if(!cfg||!Array.isArray(cfg.VendoAddresses)){wrap.style.display="none";return;}',
    '      var iface=String((document.body&&document.body.getAttribute("data-interface"))||"").trim().toLowerCase();',
    '      if(!iface||/^\\$\\(/.test(iface)){wrap.style.display="none";return;}',
    '      var match=null;',
    '      for(var i=0;i<cfg.VendoAddresses.length;i++){',
    '        var v=cfg.VendoAddresses[i];',
    '        if(v&&String(v.interfaceName||"").trim().toLowerCase()===iface){match=v;break;}',
    '      }',
    '      if(!match||!match.shop||match.shop.enabled!==true){wrap.style.display="none";return;}',
    '      var slug=extractSlug(match.shop);',
    '      if(!slug){wrap.style.display="none";return;}',
    '      var storeUrl=String(match.shop.url||"").trim()||(SHOP_BASE+"/"+slug);',
    '      if(!/^https?:\\/\\//i.test(storeUrl))storeUrl=SHOP_BASE+"/"+slug;',
    '      var showMenu=match.shop.showMenuPreview!==false;',
    '      var fallbackName=String(match.shop.label||slug.replace(/-/g," ")).trim();',
    '      renderCard({name:fallbackName,url:storeUrl,primary:DEF_P,secondary:DEF_S,statusKnown:false,showMenu:false,items:[]});',
    '      getLiveStore(slug,function(data){',
    '        if(!data||!data.store)return;',
    '        var s=data.store,tc=data.theme_config||{};',
    '        var items=[];',
    '        if(showMenu&&Array.isArray(data.products)){',
    '          for(var j=0;j<data.products.length&&items.length<4;j++){',
    '            var pr=data.products[j];',
    '            if(!pr||pr.is_available===0||pr.is_available===false)continue;',
    '            if(pr.track_stock&&Number(pr.stock_quantity)<=0)continue;',
    '            items.push(pr);',
    '          }',
    '        }',
    '        renderCard({',
    '          name:s.store_name||fallbackName,',
    '          url:data.store_url||storeUrl,',
    '          primary:s.primary_color||tc.primary_color||DEF_P,',
    '          secondary:s.secondary_color||tc.secondary_color||DEF_S,',
    '          statusKnown:typeof s.effective_is_open==="boolean"||typeof s.is_open==="number",',
    '          isOpen:typeof s.effective_is_open==="boolean"?s.effective_is_open:s.is_open===1,',
    '          hours:s.today_hours_label||"",',
    '          freeWifiMin:Number(s.free_wifi_minutes_per_order)||0,',
    '          showMenu:showMenu,',
    '          items:items',
    '        });',
    '      });',
    '    });',
    '  }',
    '  if(document.readyState==="loading"){document.addEventListener("DOMContentLoaded",run);}else{run();}',
    '})();',
    '</script>',
    SHOP_WIDGET_END_MARKER,
  ].join('\n');
}

function patchPortalHtmlWithShopWidget(html) {
  const src = String(html == null ? '' : html);
  const snippet = buildPortalShopWidgetSnippet();
  const blockRe = new RegExp(
    SHOP_WIDGET_MARKER.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') +
      '[\\s\\S]*?' +
      SHOP_WIDGET_END_MARKER.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
  );
  if (blockRe.test(src)) {
    return src.replace(blockRe, () => snippet);
  }

  // Insert right after the closing </div> of the .btn-group containing id="submit"
  const submitIdx = src.indexOf('id="submit"');
  if (submitIdx >= 0) {
    const btnGroupIdx = src.lastIndexOf('class="btn-group"', submitIdx);
    if (btnGroupIdx >= 0) {
      const openDivStart = src.lastIndexOf('<div', btnGroupIdx);
      if (openDivStart >= 0) {
        const tagRe = /<\/?div\b[^>]*>/gi;
        tagRe.lastIndex = openDivStart;
        let depth = 0;
        let m;
        while ((m = tagRe.exec(src)) !== null) {
          if (m[0].slice(0, 2).toLowerCase() === '</') {
            depth -= 1;
            if (depth === 0) {
              const insertAt = m.index + m[0].length;
              return src.slice(0, insertAt) + '\n\n\t\t' + snippet + src.slice(insertAt);
            }
          } else {
            depth += 1;
          }
        }
      }
    }
  }

  if (/<\/body>/i.test(src)) {
    return src.replace(/<\/body>/i, (endTag) => snippet + '\n' + endTag);
  }
  return src + '\n' + snippet;
}

module.exports = {
  SHOP_WIDGET_MARKER,
  SHOP_WIDGET_END_MARKER,
  buildPortalShopWidgetSnippet,
  patchPortalHtmlWithShopWidget,
};

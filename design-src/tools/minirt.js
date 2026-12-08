/* Minimal standalone renderer for Encore design screens (.dc.html).
   It expands {{holes}}, <sc-for> and <sc-if> using the screen's own Component.renderVals(),
   so each screen opens in any browser without the design-canvas runtime. */
(function () {
  function get(scope, path) {
    path = path.trim();
    if (path === 'true') return true;
    if (path === 'false') return false;
    if (/^-?\d+(\.\d+)?$/.test(path)) return Number(path);
    return path.split('.').reduce(function (o, k) { return o == null ? undefined : o[k]; }, scope);
  }
  function fill(str, scope) {
    return str.replace(/\{\{\s*([^}]+?)\s*\}\}/g, function (_, p) {
      var v = get(scope, p);
      return v == null ? '' : String(v);
    });
  }
  function renderInto(parent, src, scope) {
    src.childNodes.forEach(function (n) {
      if (n.nodeType === 3) { parent.appendChild(document.createTextNode(fill(n.nodeValue, scope))); return; }
      if (n.nodeType !== 1) return;
      var tag = n.tagName.toLowerCase();
      if (tag === 'sc-for') {
        var m = (n.getAttribute('list') || '').match(/\{\{\s*([^}]+?)\s*\}\}/);
        var list = m ? get(scope, m[1]) : [];
        var as = n.getAttribute('as') || 'item';
        (list || []).forEach(function (item, i) {
          var s = Object.create(scope); s[as] = item; s.$index = i;
          renderInto(parent, n, s);
        });
        return;
      }
      if (tag === 'sc-if') {
        var mv = (n.getAttribute('value') || '').match(/\{\{\s*([^}]+?)\s*\}\}/);
        if (mv && get(scope, mv[1])) renderInto(parent, n, scope);
        return;
      }
      var el = n.namespaceURI === 'http://www.w3.org/2000/svg'
        ? document.createElementNS(n.namespaceURI, n.tagName) : document.createElement(n.tagName);
      for (var a = 0; a < n.attributes.length; a++) {
        var at = n.attributes[a];
        if (/^on/i.test(at.name) || /^hint-/.test(at.name)) continue;
        el.setAttribute(at.name, fill(at.value, scope));
      }
      if (tag === 'textarea') { el.textContent = fill(n.value || n.textContent, scope); parent.appendChild(el); return; }
      renderInto(el, n, scope);
      parent.appendChild(el);
    });
  }
  function boot() {
    var host = document.querySelector('x-dc');
    if (!host) return;
    var helmet = host.querySelector('helmet');
    if (helmet) { Array.prototype.slice.call(helmet.children).forEach(function (c) { document.head.appendChild(c); }); helmet.remove(); }
    var vals = {};
    var sc = document.querySelector('script[data-dc-script]');
    if (sc) {
      var props = {};
      try {
        var decl = JSON.parse(sc.getAttribute('data-props') || '{}');
        Object.keys(decl).forEach(function (k) { if (decl[k] && 'default' in decl[k]) props[k] = decl[k].default; });
      } catch (e) {}
      var DCLogic = function (p) { this.props = p || {}; this.state = {}; };
      DCLogic.prototype.setState = function () {}; DCLogic.prototype.forceUpdate = function () {};
      try {
        var Comp = new Function('DCLogic', sc.textContent + '\nreturn Component;')(DCLogic);
        var inst = new Comp(props); vals = inst.renderVals() || {};
      } catch (e) { console.error(e); }
    }
    var out = document.createElement('div');
    out.setAttribute('data-rendered', 'encore');
    renderInto(out, host, vals);
    host.replaceWith(out);
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', boot); else boot();
})();

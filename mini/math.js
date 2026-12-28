// Page math: arithmetic, variables, units, functions of x. No DOM, so Node can test it. Swift will follow the same rules.
(function (root) {
  const D = (m = 0, g = 0, s = 0) => [m, g, s];
  const UNITS = { mm: [.001, D(1)], cm: [.01, D(1)], m: [1, D(1)], km: [1000, D(1)], in: [.0254, D(1)], ft: [.3048, D(1)], yd: [.9144, D(1)], mi: [1609.344, D(1)],
    g: [.001, D(0, 1)], kg: [1, D(0, 1)], oz: [.028349523125, D(0, 1)], lb: [.45359237, D(0, 1)], s: [1, D(0, 0, 1)], min: [60, D(0, 0, 1)], h: [3600, D(0, 0, 1)] };
  const CONST = { pi: Math.PI, 'π': Math.PI, e: Math.E };
  const fns = deg => { const r = deg ? Math.PI / 180 : 1; return { sin: x => Math.sin(x * r), cos: x => Math.cos(x * r), tan: x => Math.abs(Math.cos(x * r)) < 1e-12 ? NaN : Math.tan(x * r),
    asin: x => Math.asin(x) / r, acos: x => Math.acos(x) / r, atan: x => Math.atan(x) / r, sqrt: Math.sqrt, abs: Math.abs, ln: Math.log, log: Math.log10, exp: Math.exp, round: Math.round }; };
  const FN = Object.keys(fns(false)), SUP = { '⁰': 0, '¹': 1, '²': 2, '³': 3, '⁴': 4, '⁵': 5, '⁶': 6, '⁷': 7, '⁸': 8, '⁹': 9 };
  class MathError extends Error {}
  const fail = m => { throw new MathError(m); };
  const q = (v, d = D(), u = null) => ({ v, d, u }), same = (a, b) => a.every((x, i) => Math.abs(x - b[i]) < 1e-9), plain = a => same(a.d, D());

  function tokens(src, env) {
    src = src.replace(/[⁰¹²³⁴-⁹]+/g, s => '^' + [...s].map(c => SUP[c]).join('')).replace(/[×·∙]/g, '*').replace(/÷/g, '/').replace(/[−–]/g, '-').replace(/√/g, ' sqrt ').replace(/(\d),(?=\d{3}(\D|$))/g, '$1');
    const out = []; let i = 0;
    while (i < src.length) {
      const c = src[i]; if (/\s/.test(c)) { i++; continue; }
      let m = /^(\d+\.?\d*|\.\d+)(e[+-]?\d+)?/i.exec(src.slice(i));
      if (m) { out.push({ k: 'n', v: parseFloat(m[0]) }); i += m[0].length; continue; }
      m = /^[A-Za-zπ]+/.exec(src.slice(i));
      if (m) {
        const w = m[0], after = out.length && ['n', 'u'].includes(out.at(-1).k);
        if (w === 'to' && out.length) out.push({ k: 'to' });
        else if (w in env) out.push({ k: 'v', v: w });
        else if (FN.includes(w)) out.push({ k: 'f', v: w });
        else if (w in UNITS && (after || (out.length && ['to', '/'].includes(out.at(-1).k)))) out.push({ k: 'u', v: w });
        else if (w in CONST) out.push({ k: 'v', v: w });
        else { // ax means a times x, but only when every letter is known
          const L = [...w]; if (L.length > 1 && L.every(x => x in env || x in CONST)) L.forEach(x => out.push({ k: 'v', v: x })); else fail(`${w} has no value yet`);
        }
        i += w.length; continue;
      }
      if ('+-*/^()!%'.includes(c)) { out.push({ k: c }); i++; continue; }
      fail(`I can't read "${c}"`);
    }
    return out;
  }
  function evaluate(src, env = {}, opt = {}) {
    const F = fns(opt.degrees), T = tokens(src, env); let i = 0; const pk = () => T[i]?.k;
    const starts = k => ['n', 'v', 'f', '('].includes(k);
    const add = () => { let a = mul(); while (pk() === '+' || pk() === '-') { const o = T[i++].k, b = mul(); if (!same(a.d, b.d)) fail('These units do not go together'); a = q(o === '+' ? a.v + b.v : a.v - b.v, a.d, a.u || b.u); } return a; };
    const mul = () => { let a = un(); for (;;) { const k = pk(); let div = false; if (k === '*' || k === '/') { div = k === '/'; i++; } else if (!starts(k)) return a;
      const b = un(); if (div && b.v === 0) fail('Cannot divide by zero'); a = q(div ? a.v / b.v : a.v * b.v, a.d.map((x, j) => div ? x - b.d[j] : x + b.d[j]), plain(b) ? a.u : plain(a) && !div ? b.u : null); } };
    const un = () => { if (pk() === '-') { i++; const a = un(); return q(-a.v, a.d, a.u); } if (pk() === '+') { i++; return un(); } return pow(); };
    const pow = () => { let a = post(); if (pk() === '^') { i++; const b = un(); if (!plain(b)) fail('A power cannot have a unit'); a = q(Math.pow(a.v, b.v), a.d.map(x => x * b.v), plain(a) ? a.u : null); } return a; };
    const post = () => { let a = atom(); for (;;) { if (pk() === '!') { i++; if (!plain(a) || a.v < 0 || a.v > 170 || a.v % 1) fail('! needs a whole number up to 170'); let r = 1; for (let n = 2; n <= a.v; n++) r *= n; a = q(r); }
      else if (pk() === '%') { i++; a = q(a.v / 100, a.d, a.u); } else if (pk() === 'u') { const n = T[i++].v; if (!plain(a)) fail('Two units in a row'); a = q(a.v * UNITS[n][0], UNITS[n][1], n); } else return a; } };
    const atom = () => { const t = T[i++]; if (!t) fail('Something is missing');
      if (t.k === 'n') return q(t.v); if (t.k === 'u') return q(UNITS[t.v][0], UNITS[t.v][1], t.v);
      if (t.k === 'v') { const v = t.v in env ? env[t.v] : CONST[t.v]; return typeof v === 'number' ? q(v) : v; }
      if (t.k === '(') { const a = add(); if (pk() !== ')') fail('A bracket is not closed'); i++; return a; }
      if (t.k === 'f') { let a; if (pk() === '(') a = atom(); else { a = pow(); while (t.v !== 'sqrt' && (pk() === 'n' || pk() === 'v')) { const b = pow(); a = q(a.v * b.v, a.d.map((x, j) => x + b.d[j])); } } if (t.v === 'abs' || t.v === 'round') return q(F[t.v](a.v), a.d, a.u); if (t.v === 'sqrt') { if (a.v < 0) fail('No real square root'); return q(Math.sqrt(a.v), a.d.map(x => x / 2)); } if (!plain(a)) fail(`${t.v} needs a plain number`); return q(F[t.v](a.v)); }
      fail('Something is missing'); };
    let r = add(); if (pk() === 'to') { i++; const u = T[i++]; if (u?.k !== 'u') fail('Which unit?'); if (!same(r.d, UNITS[u.v][1])) fail('These units do not go together'); r = q(r.v, r.d, u.v); }
    if (i < T.length) fail('Something is extra'); if (!Number.isFinite(r.v)) fail('This has no answer'); return r;
  }
  function num(v) { if (v === 0) return '0'; const a = Math.abs(v); if (a >= 1e12 || a < 1e-6) return v.toExponential(6).replace(/\.?0+e/, 'e').replace('e+', 'e'); return String(parseFloat(v.toPrecision(10))).replace('-', '−'); }
  function show(r, places) {
    let v = r.v, u = '';
    if (!plain(r)) { if (r.u && same(UNITS[r.u][1], r.d)) { v /= UNITS[r.u][0]; u = ' ' + r.u; } else { const n = ['m', 'kg', 's'], f = s => r.d.map((x, i) => x * s > 0 ? n[i] + (Math.abs(x) !== 1 ? '^' + num(Math.abs(x)) : '') : '').filter(Boolean).join('·'); u = ' ' + (f(1) || '1') + (f(-1) ? '/' + f(-1) : ''); } }
    return num(places == null ? v : +v.toFixed(places)) + u;
  }
  function fraction(v) { if (!Number.isFinite(v) || Number.isInteger(v)) return null; const s = Math.abs(v); for (let d = 2; d <= 999; d++) { const n = Math.round(s * d); if (Math.abs(n / d - s) < 1e-12 * Math.max(1, s)) return (v < 0 ? '−' : '') + n + '/' + d; } return null; }
  // Lines are read in page order. A line can set a value, ask for an answer, or describe y in terms of x.
  function solve(lines, opt = {}) {
    const env = {};
    return lines.map(raw => { const s = raw.trim(); if (!s) return { kind: 'empty' };
      try {
        let m = /^y\s*=\s*(.+[^=\s])\s*$/.exec(s); const usesX = m && !('x' in env) && /x/.test(m[1].replace(/exp/g, ''));
        if (usesX) { evaluate(m[1], { ...env, x: .7391 }, opt); return { kind: 'function', expr: m[1], env: { ...env } }; }
        if (s.endsWith('=')) { const r = evaluate(s.slice(0, -1), env, opt); return { kind: 'answer', text: show(r), exact: plain(r) ? fraction(r.v) : null, value: r.v }; }
        m = /^([A-Za-z]+)\s*=\s*(.+)$/.exec(s);
        if (m) { if (FN.includes(m[1]) || m[1] in CONST) fail(`${m[1]} already has a meaning`); env[m[1]] = evaluate(m[2], env, opt); return { kind: 'set', name: m[1], text: show(env[m[1]]) }; }
        return { kind: 'text' };
      } catch (e) { if (e instanceof MathError) return e.message.endsWith('no value yet') && s.endsWith('=') === false && !s.includes('=') ? { kind: 'text' } : { kind: 'error', text: e.message }; throw e; } });
  }
  function sample(expr, env, a, b, n = 300, opt = {}) { const f = x => { try { return evaluate(expr, { ...env, x }, opt).v; } catch (e) { if (e instanceof MathError) return NaN; throw e; } }; return Array.from({ length: n + 1 }, (_, i) => { const x = a + (b - a) * i / n; return [x, f(x)]; }); }
  function zeros(expr, env, a, b, opt = {}) { const f = x => sample(expr, env, x, x, 1, opt)[0][1], P = sample(expr, env, a, b, 400, opt), z = [];
    for (let i = 1; i < P.length; i++) { let [x0, y0] = P[i - 1], [x1, y1] = P[i]; if (y0 === 0) { z.push(x0); continue; } if (!(y0 * y1 < 0)) continue; for (let k = 0; k < 60; k++) { const m = (x0 + x1) / 2, y = f(m); if (y0 * y <= 0) x1 = m; else { x0 = m; y0 = y; } } if (Math.abs(f(x1)) < 1e-6) z.push(x1); }
    if (P.at(-1)[1] === 0) z.push(b); return z; }
  const api = { evaluate, solve, show, fraction, sample, zeros, MathError }; if (typeof module !== 'undefined') module.exports = api; else root.PageMath = api;
})(typeof window === 'undefined' ? globalThis : window);

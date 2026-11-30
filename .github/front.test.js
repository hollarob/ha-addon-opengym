// Tests for the add-on's front proxy (opengym/rootfs/opt/addon/front.js). Run: node .github/front.test.js
const a = require('assert');
const f = require('../opengym/rootfs/opt/addon/front.js');

// Sign-in: fresh __Host- cookie plus the legacy expiry becomes one plain, non-Secure cookie.
a.deepStrictEqual(
  f.rewriteCookies([
    '__Host-gymsid=abc; Path=/; Max-Age=7776000; HttpOnly; Secure; SameSite=Lax',
    'gymsid=; Path=/; Max-Age=0; HttpOnly; Secure; SameSite=Lax',
  ]),
  ['gymsid=abc; Path=/; Max-Age=7776000; HttpOnly; SameSite=Lax'],
);
// Sign-out: still expires the session.
const out = f.rewriteCookies([
  '__Host-gymsid=; Path=/; Max-Age=0; HttpOnly; Secure; SameSite=Lax',
  'gymsid=; Path=/; Max-Age=0; HttpOnly; Secure; SameSite=Lax',
]);
a.strictEqual(out.length, 1);
a.match(out[0], /^gymsid=; Path=\/; Max-Age=0/);
a.doesNotMatch(out[0], /Secure/);
// http origin (no prefix, no Secure): untouched.
a.deepStrictEqual(f.rewriteCookies(['gymsid=x; Path=/; HttpOnly; SameSite=Lax']), ['gymsid=x; Path=/; HttpOnly; SameSite=Lax']);

const h = f.ingressHeaders({ 'x-frame-options': 'DENY', 'content-security-policy': "default-src 'self'; frame-ancestors 'none'" });
a.ok(!('x-frame-options' in h));
a.match(h['content-security-policy'], /frame-ancestors 'self'$/);

a.ok(f.sameHostOrigin('http://homeassistant.local:8123', 'homeassistant.local:8123'));
a.ok(f.sameHostOrigin('https://abc.ui.nabu.casa', 'abc.ui.nabu.casa'));
a.ok(!f.sameHostOrigin('https://evil.example', 'homeassistant.local:8123'));
a.ok(!f.sameHostOrigin(undefined, 'homeassistant.local:8123'));
console.log('front.js: all tests passed');

'use strict';
/* The add-on's two front doors, both in front of openGym's own nginx on 127.0.0.1:8080.
 *
 * 1. Ingress (0.0.0.0:8099): the Home Assistant sidebar and the "Open Web UI" button. Home
 *    Assistant has already authenticated whoever comes through, so only the Supervisor may
 *    connect. openGym is configured for its Funnel address (one https origin, for passkeys and
 *    the Claude connector), so this door adapts the sidebar to that:
 *      - an Origin naming the host the browser asked for is same-origin and is dropped (on plain
 *        http browsers send no Sec-Fetch-Site, and openGym would compare Origin to ORIGIN);
 *      - the page may be framed by Home Assistant (upstream forbids all framing);
 *      - the session cookie loses its Secure flag and __Host- prefix, so signing in also works
 *        when Home Assistant is opened over plain http on the LAN. openGym accepts both names.
 *
 * 2. Funnel (127.0.0.1:8088): what Tailscale Serve/Funnel forwards to. Passed through as is,
 *    except that creating profiles from the internet is refused unless allowed in the options.
 */
const http = require('http');

const UPSTREAM = { host: '127.0.0.1', port: 8080 };
const SUPERVISOR = '172.30.32.2';
const BLOCK_SIGNUP = process.env.FUNNEL_BLOCK_SIGNUP === '1';
const SIGNUP = /^\/api\/(register|signup)(\/|$|\?)/;

const peer = req => (req.socket.remoteAddress || '').replace(/^::ffff:/, '');

function deny(res, status, msg) {
  res.writeHead(status, { 'Content-Type': 'application/json' });
  res.end(JSON.stringify({ error: msg }));
}

// Exported for tests.
function rewriteCookies(list) {
  if (!list) return list;
  const arr = Array.isArray(list) ? list : [list];
  const hasHost = arr.some(c => /^__Host-gymsid=/.test(c));
  return arr
    // openGym retires the unprefixed cookie next to a fresh prefixed one. Once both carry the
    // same name, that expiry would delete the fresh session, so drop it.
    .filter(c => !(hasHost && /^gymsid=;/.test(c) && /Max-Age=0/i.test(c)))
    .map(c => c.replace(/^__Host-gymsid=/, 'gymsid=').replace(/;\s*Secure\b/i, ''));
}

function ingressHeaders(headers) {
  const out = { ...headers };
  delete out['x-frame-options'];
  const csp = out['content-security-policy'];
  if (csp) out['content-security-policy'] = String(csp).replace(/frame-ancestors 'none'/, "frame-ancestors 'self'");
  if (out['set-cookie']) out['set-cookie'] = rewriteCookies(out['set-cookie']);
  return out;
}

function sameHostOrigin(origin, host) {
  if (!origin || !host) return false;
  const m = /^https?:\/\/([^/]+)$/i.exec(origin);
  return !!m && m[1].toLowerCase() === String(host).split(',')[0].trim().toLowerCase();
}

function forward(req, res, ingress) {
  const headers = { ...req.headers };
  if (ingress) {
    const host = headers['x-forwarded-host'] || headers.host;
    if (sameHostOrigin(headers.origin, host)) delete headers.origin;
  }
  const up = http.request({ ...UPSTREAM, method: req.method, path: req.url, headers }, upRes => {
    const h = ingress ? ingressHeaders(upRes.headers) : upRes.headers;
    res.writeHead(upRes.statusCode, upRes.statusMessage, h);
    upRes.pipe(res);
  });
  up.on('error', err => {
    if (!res.headersSent) deny(res, 502, 'openGym is starting');
    else res.destroy(err);
  });
  req.pipe(up);
}

function ingressServer() {
  return http.createServer((req, res) => {
    if (peer(req) !== SUPERVISOR) return deny(res, 403, 'only through Home Assistant');
    forward(req, res, true);
  });
}

function funnelServer() {
  return http.createServer((req, res) => {
    if (BLOCK_SIGNUP && req.method !== 'GET' && SIGNUP.test(req.url)) {
      return deny(res, 403, 'Create profiles in the Home Assistant sidebar.');
    }
    forward(req, res, false);
  });
}

if (require.main === module) {
  ingressServer().listen(8099, '0.0.0.0', () => console.log('[front] ingress on :8099'));
  funnelServer().listen(8088, '127.0.0.1', () => console.log('[front] funnel door on 127.0.0.1:8088'));
}

module.exports = { rewriteCookies, ingressHeaders, sameHostOrigin };

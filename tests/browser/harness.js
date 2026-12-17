// Harness isolasi browser test Upkeep (REV-012).
//
// Tujuan:
//   - Browser test hanya boleh mengubah data pada server uji lokal yang
//     benar-benar memakai UPKEEP_TESTING=1, database db_upkeep_test, dan
//     folder uploads_test/.
//   - Semua safety check berjalan SEBELUM reset database, penghapusan file,
//     atau HTTP request yang mengubah data.
//   - Server uji dikelola sendiri oleh harness (php -S + router.php dengan
//     environment pengujian). Bila BASE_URL diberikan, server itu divalidasi
//     lewat probe /__upkeep_test_probe dan ditolak bila bukan lingkungan uji.

const { spawn, spawnSync } = require('child_process');
const net = require('net');
const path = require('path');
const fs = require('fs');
const http = require('http');
const https = require('https');

const ROOT = process.env.UPKEEP_ROOT || path.resolve(__dirname, '..', '..');
const DB_HOST = process.env.DB_HOST || '127.0.0.1';
const DB_PORT = process.env.DB_PORT || '3307';
const DB_USER = process.env.DB_USER || 'root';
const DB_PASS = process.env.DB_PASS || '';
const PHP_BIN = process.env.PHP_BIN || 'php';
const MYSQL_BIN = process.env.MYSQL_BIN || 'mysql';
const TEST_DB = 'db_upkeep_test';
const PROBE_PATH = '/__upkeep_test_probe';

const childServers = new Set();
process.on('exit', () => {
  for (const child of childServers) {
    try { child.kill(); } catch (_) { /* abaikan */ }
  }
});

function reject(message) {
  const err = new Error('REV-012 SAFETY CHECK: ' + message);
  err.isolation = true;
  throw err;
}

function assertLocalDbHost(host) {
  const h = String(host || '').toLowerCase();
  if (!['127.0.0.1', 'localhost', '::1'].includes(h)) {
    reject(`DB_HOST='${host}' bukan host lokal.`);
  }
}

function assertLocalUrl(baseUrl) {
  if (!baseUrl || typeof baseUrl !== 'string') reject('BASE_URL kosong.');
  let u;
  try {
    u = new URL(baseUrl);
  } catch (_) {
    reject(`URL tidak valid: ${baseUrl}`);
  }
  if (!['http:', 'https:'].includes(u.protocol)) {
    reject(`Protokol '${u.protocol}' tidak diizinkan: ${baseUrl}`);
  }
  if (!['127.0.0.1', 'localhost', '::1', '[::1]'].includes(u.hostname.toLowerCase())) {
    reject(`URL nonlokal ditolak: ${baseUrl}`);
  }
  if (u.username || u.password) {
    reject(`URL dengan kredensial ditolak: ${baseUrl}`);
  }
  if (u.pathname && u.pathname !== '/') {
    reject(`URL harus menunjuk akar server uji: ${baseUrl}`);
  }
  return u.origin;
}

function requestProbe(baseUrl, timeoutMs = 5000) {
  return new Promise((resolve, rejectPromise) => {
    let u;
    try { u = new URL(PROBE_PATH, baseUrl); } catch (e) { rejectPromise(e); return; }
    const lib = u.protocol === 'https:' ? https : http;
    const req = lib.get(u, { timeout: timeoutMs, rejectUnauthorized: false }, (res) => {
      let body = '';
      res.setEncoding('utf8');
      res.on('data', (chunk) => { body += chunk; });
      res.on('end', () => resolve({ status: res.statusCode, body }));
    });
    req.on('timeout', () => { req.destroy(new Error('timeout probe')); });
    req.on('error', rejectPromise);
  });
}

// Memvalidasi server target. Melempar error bila target bukan server uji.
async function validateTarget(baseUrl) {
  const origin = assertLocalUrl(baseUrl);
  let res;
  try {
    res = await requestProbe(origin);
  } catch (e) {
    reject(`server uji lokal tidak dapat dihubungi di ${origin} (${e.message}).`);
  }
  if (res.status !== 200) {
    reject(`server di ${origin} bukan mode pengujian (probe HTTP ${res.status}).`);
  }
  let info;
  try {
    info = JSON.parse(res.body);
  } catch (_) {
    reject(`respons probe di ${origin} tidak valid.`);
  }
  if (info.testing !== true) reject(`server di ${origin} tidak memakai UPKEEP_TESTING=1.`);
  if (info.db_host_local !== true) reject(`server di ${origin} memakai host database nonlokal.`);
  if (info.db_name_env !== TEST_DB) {
    reject(`server di ${origin} memakai database '${info.db_name_env}', bukan ${TEST_DB}.`);
  }
  if (info.upload_dir !== 'uploads_test') {
    reject(`server di ${origin} memakai folder upload '${info.upload_dir}', bukan uploads_test.`);
  }
  if (info.connected === true && info.active_database !== TEST_DB) {
    reject(`database aktif server di ${origin} adalah '${info.active_database}', bukan ${TEST_DB}.`);
  }
  return info;
}

function freePort() {
  return new Promise((resolve, rejectPromise) => {
    const srv = net.createServer();
    srv.on('error', rejectPromise);
    srv.listen(0, '127.0.0.1', () => {
      const port = srv.address().port;
      srv.close(() => resolve(port));
    });
  });
}

function testEnv() {
  return {
    ...process.env,
    UPKEEP_TESTING: '1',
    DB_HOST,
    DB_PORT,
    DB_NAME: TEST_DB,
    DB_USER,
    DB_PASS,
  };
}

// Menjalankan server uji milik harness (php -S + router.php, UPKEEP_TESTING=1).
async function startTestServer() {
  const port = await freePort();
  const url = `http://127.0.0.1:${port}`;
  const child = spawn(
    PHP_BIN,
    ['-S', `127.0.0.1:${port}`, '-t', ROOT, path.join(ROOT, 'router.php')],
    { cwd: ROOT, env: testEnv(), stdio: 'ignore', windowsHide: true }
  );
  childServers.add(child);
  let exited = false;
  child.on('exit', () => { exited = true; childServers.delete(child); });

  const deadline = Date.now() + 10000;
  let lastErr = null;
  while (Date.now() < deadline) {
    if (exited) reject('server uji milik harness berhenti sebelum siap.');
    try {
      await validateTarget(url);
      return {
        url,
        stop() {
          try { child.kill(); } catch (_) { /* abaikan */ }
          childServers.delete(child);
        },
      };
    } catch (e) {
      lastErr = e;
      await new Promise((r) => setTimeout(r, 150));
    }
  }
  try { child.kill(); } catch (_) { /* abaikan */ }
  reject(`server uji milik harness gagal siap: ${lastErr ? lastErr.message : 'timeout'}`);
}

function cleanUploadsTest() {
  const uploads = path.resolve(ROOT, 'uploads_test');
  if (path.basename(uploads) !== 'uploads_test') reject('folder upload uji tidak valid.');
  if (!fs.existsSync(uploads)) return;
  for (const f of fs.readdirSync(uploads)) {
    if (f === '.htaccess') continue;
    fs.rmSync(path.join(uploads, f), { recursive: true, force: true });
  }
}

function resetDatabase() {
  const r = spawnSync('bash', [path.join(ROOT, 'tests', 'reset_database.sh')], {
    cwd: ROOT,
    env: testEnv(),
    encoding: 'utf8',
  });
  if (r.status !== 0) {
    throw new Error('reset_database.sh gagal: ' + (r.stderr || r.stdout));
  }
}

// Validasi dulu, baru reset database & bersihkan uploads_test.
async function prepareBrowserEnv(options = {}) {
  assertLocalDbHost(DB_HOST);

  const providedBase = options.baseUrl !== undefined ? options.baseUrl : process.env.BASE_URL;
  let own = null;
  let targetUrl;

  if (providedBase) {
    targetUrl = assertLocalUrl(providedBase);
    await validateTarget(targetUrl);
  } else {
    own = await startTestServer();
    targetUrl = own.url;
    await validateTarget(targetUrl);
  }

  // Safety check lulus: baru boleh menghapus file dan reset database uji.
  cleanUploadsTest();
  resetDatabase();

  // Verifikasi ulang setelah reset: koneksi nyata harus ke db_upkeep_test.
  const after = await validateTarget(targetUrl);
  if (after.connected !== true || after.active_database !== TEST_DB) {
    if (own) own.stop();
    reject('verifikasi ulang setelah reset gagal: server tidak terhubung ke db_upkeep_test.');
  }

  return {
    base: targetUrl,
    info: after,
    stop() {
      if (own) own.stop();
    },
  };
}

module.exports = {
  ROOT,
  DB_HOST,
  DB_PORT,
  DB_USER,
  DB_PASS,
  TEST_DB,
  MYSQL_BIN,
  PHP_BIN,
  assertLocalUrl,
  assertLocalDbHost,
  validateTarget,
  startTestServer,
  prepareBrowserEnv,
};

// Uji kontrol negatif isolasi browser test (REV-012).
// Membuktikan safety check menolak target yang salah SEBELUM reset database
// atau penghapusan file, dan data sentinel tetap utuh saat penolakan.

const { spawn, spawnSync } = require('child_process');
const net = require('net');
const fs = require('fs');
const path = require('path');
const harness = require('./harness');

const ROOT = harness.ROOT;
const PHP_BIN = harness.PHP_BIN;
const MYSQL_BIN = harness.MYSQL_BIN;
const DB_HOST = harness.DB_HOST;
const DB_PORT = harness.DB_PORT;
const DB_USER = harness.DB_USER;
const DB_PASS = harness.DB_PASS;
const TEST_DB = harness.TEST_DB;
const UPLOADS = path.join(ROOT, 'uploads_test');
const SENTINEL_FILE = 'sentinel_rev012.txt';
const SENTINEL_NAME = 'SENTINEL_REV012';

let pass = 0, fail = 0;
const failures = [];
const children = [];
function check(name, cond, detail = '') {
  if (cond) { pass++; console.log('PASS | ' + name); }
  else { fail++; failures.push(name + (detail ? ' :: ' + detail : '')); console.log('FAIL | ' + name + (detail ? ' :: ' + detail : '')); }
}
async function expectReject(name, fn, pattern) {
  try {
    await fn();
    check(name, false, 'tidak ditolak');
  } catch (e) {
    const ok = !pattern || pattern.test(e.message);
    check(name, ok, e.message);
  }
}

function freePort() {
  return new Promise((resolve, rejectPromise) => {
    const srv = net.createServer();
    srv.on('error', rejectPromise);
    srv.listen(0, '127.0.0.1', () => {
      const p = srv.address().port;
      srv.close(() => resolve(p));
    });
  });
}

async function startRawServer(envOverrides) {
  const port = await freePort();
  const env = { ...process.env, ...envOverrides };
  for (const [k, v] of Object.entries(envOverrides)) {
    if (v === undefined) delete env[k];
  }
  const child = spawn(PHP_BIN, ['-S', `127.0.0.1:${port}`, '-t', ROOT, path.join(ROOT, 'router.php')], {
    cwd: ROOT, env, stdio: 'ignore', windowsHide: true,
  });
  children.push(child);
  const url = `http://127.0.0.1:${port}`;
  const deadline = Date.now() + 8000;
  while (Date.now() < deadline) {
    try {
      await new Promise((resolve, rejectPromise) => {
        const http = require('http');
        const req = http.get(url + '/__upkeep_test_probe', { timeout: 1000 }, (res) => {
          res.resume();
          res.on('end', resolve);
        });
        req.on('error', rejectPromise);
        req.on('timeout', () => req.destroy(new Error('timeout')));
      });
      return { url, child };
    } catch (_) {
      await new Promise((r) => setTimeout(r, 150));
    }
  }
  throw new Error('server negatif gagal siap: ' + JSON.stringify(envOverrides));
}

function stopChildren() {
  for (const c of children) {
    try { c.kill(); } catch (_) { /* abaikan */ }
  }
  children.length = 0;
}

function mysql(sql, withDb = true) {
  if (!['127.0.0.1', 'localhost', '::1'].includes(String(DB_HOST).toLowerCase())) {
    throw new Error('DB_HOST bukan lokal: ' + DB_HOST);
  }
  const args = ['--protocol=TCP', '-h' + DB_HOST, '-P' + DB_PORT, '-u' + DB_USER, '-N', '-B'];
  if (withDb) args.push(TEST_DB);
  args.push('-e', sql);
  const env = { ...process.env };
  if (DB_PASS) env.MYSQL_PWD = DB_PASS;
  const r = spawnSync(MYSQL_BIN, args, { encoding: 'utf8', env });
  if (r.status !== 0) throw new Error('SQL error: ' + r.stderr);
  return r.stdout.trim();
}

function sqlScalar(sql) {
  const r = mysql(sql);
  return r ? r.split(/\r?\n/)[0] : '';
}

function cleanupSentinel() {
  try { mysql(`DELETE FROM kategori WHERE nama='${SENTINEL_NAME}';`); } catch (_) { /* abaikan */ }
  try { fs.rmSync(path.join(UPLOADS, SENTINEL_FILE), { force: true }); } catch (_) { /* abaikan */ }
}

(async () => {
  try {
    // 1. URL nonlokal ditolak tanpa request.
    await expectReject('Target URL nonlokal (example.com) ditolak', () => harness.validateTarget('http://example.com:8082'), /nonlokal/i);
    await expectReject('Target URL nonlokal (192.0.2.1) ditolak', () => harness.validateTarget('http://192.0.2.1:8082'), /nonlokal/i);
    await expectReject('Target URL protokol file ditolak', () => harness.validateTarget('file:///etc/passwd'), /Protokol|URL/i);
    await expectReject('DB_HOST nonlokal ditolak', () => harness.assertLocalDbHost('192.0.2.1'), /bukan host lokal/i);

    // 2. Server lokal mode normal (tanpa UPKEEP_TESTING=1) ditolak.
    const normal = await startRawServer({ UPKEEP_TESTING: undefined, DB_NAME: TEST_DB, DB_HOST: '127.0.0.1', DB_PORT });
    await expectReject('Server lokal mode normal ditolak', () => harness.validateTarget(normal.url), /bukan mode pengujian|bukan mode/i);

    // 3. Server mode uji dengan database berbeda ditolak.
    const otherDb = await startRawServer({ UPKEEP_TESTING: '1', DB_NAME: 'db_upkeep', DB_HOST: '127.0.0.1', DB_PORT });
    await expectReject('Server dengan database db_upkeep ditolak', () => harness.validateTarget(otherDb.url), /bukan db_upkeep_test/i);
    const otherDb2 = await startRawServer({ UPKEEP_TESTING: '1', DB_NAME: 'db_upkeep_other_test', DB_HOST: '127.0.0.1', DB_PORT });
    await expectReject('Server dengan database db_upkeep_other_test ditolak', () => harness.validateTarget(otherDb2.url), /bukan db_upkeep_test/i);

    // 4. Sentinel: safety check gagal tidak boleh mereset database / menghapus file.
    // Siapkan skema uji lewat mekanisme reset yang terjaga (env uji eksplisit).
    harness.assertLocalDbHost(DB_HOST);
    const resetEnv = { ...process.env, UPKEEP_TESTING: '1', DB_HOST, DB_PORT, DB_NAME: TEST_DB, DB_USER, DB_PASS };
    const rr = spawnSync('bash', [path.join(ROOT, 'tests', 'reset_database.sh')], { cwd: ROOT, env: resetEnv, encoding: 'utf8' });
    if (rr.status !== 0) throw new Error('reset database uji gagal: ' + (rr.stderr || rr.stdout));
    if (!fs.existsSync(UPLOADS)) fs.mkdirSync(UPLOADS, { recursive: true });
    mysql(`DELETE FROM kategori WHERE nama='${SENTINEL_NAME}';`);
    mysql(`INSERT INTO kategori (nama) VALUES ('${SENTINEL_NAME}');`);
    fs.writeFileSync(path.join(UPLOADS, SENTINEL_FILE), 'sentinel rev-012');
    const sentinelRow = sqlScalar(`SELECT COUNT(*) FROM kategori WHERE nama='${SENTINEL_NAME}';`);
    check('Data sentinel awal tersimpan di db_upkeep_test', sentinelRow === '1', 'count=' + sentinelRow);

    let rejectMsg = '';
    try {
      await harness.prepareBrowserEnv({ baseUrl: normal.url });
    } catch (e) { rejectMsg = e.message; }
    check('prepareBrowserEnv menolak server lokal mode normal', /bukan mode pengujian|bukan mode/i.test(rejectMsg), rejectMsg);
    check('Data sentinel database tetap utuh setelah penolakan', sqlScalar(`SELECT COUNT(*) FROM kategori WHERE nama='${SENTINEL_NAME}';`) === '1');
    check('File sentinel uploads_test tetap utuh setelah penolakan', fs.existsSync(path.join(UPLOADS, SENTINEL_FILE)));

    let rejectMsg2 = '';
    try {
      await harness.prepareBrowserEnv({ baseUrl: otherDb.url });
    } catch (e) { rejectMsg2 = e.message; }
    check('prepareBrowserEnv menolak server database berbeda', /bukan db_upkeep_test/i.test(rejectMsg2), rejectMsg2);
    check('Data sentinel database tetap utuh setelah penolakan database berbeda', sqlScalar(`SELECT COUNT(*) FROM kategori WHERE nama='${SENTINEL_NAME}';`) === '1');
    check('File sentinel uploads_test tetap utuh setelah penolakan database berbeda', fs.existsSync(path.join(UPLOADS, SENTINEL_FILE)));
    cleanupSentinel();

    // 5. Server uji yang dikelola harness lolos dan terverifikasi.
    const env = await harness.prepareBrowserEnv({ baseUrl: '' });
    try {
      check('Harness menjalankan server uji lokal sendiri', /^http:\/\/127\.0\.0\.1:\d+$/.test(env.base), env.base);
      check('Probe memastikan mode pengujian aktif', env.info.testing === true);
      check('Probe memastikan database aktif db_upkeep_test', env.info.connected === true && env.info.active_database === 'db_upkeep_test', JSON.stringify(env.info));
      check('Probe memastikan folder upload uploads_test', env.info.upload_dir === 'uploads_test');
    } finally {
      env.stop();
    }
  } finally {
    cleanupSentinel();
    stopChildren();
  }

  console.log('----------------------------------------');
  console.log(`TOTAL PASS=${pass} FAIL=${fail}`);
  if (failures.length) console.log('FAILURES:\n' + failures.map((f) => ' - ' + f).join('\n'));
  process.exit(fail > 0 ? 1 : 0);
})().catch((e) => {
  console.error('FATAL', e);
  cleanupSentinel();
  stopChildren();
  process.exit(2);
});

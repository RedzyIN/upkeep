const { spawnSync } = require('child_process');
const { chromium } = require('playwright');
const path = require('path');
const fs = require('fs');

const os = require('os');
const BASE = process.env.BASE_URL || 'http://127.0.0.1:8082';
const ROOT = process.env.UPKEEP_ROOT || path.resolve(__dirname, '..', '..');
const DB_HOST = process.env.DB_HOST || '127.0.0.1';
const DB_PORT = process.env.DB_PORT || '3307';
const DB_USER = process.env.DB_USER || 'root';
const DB_PASS = process.env.DB_PASS || '';
const CHROME = process.env.CHROME_PATH || '';
function launchOpts() {
  const opts = { headless: true, args: ['--no-sandbox'] };
  if (CHROME && fs.existsSync(CHROME)) opts.executablePath = CHROME;
  return opts;
}
function resetTestEnv() {
  const uploads = path.join(ROOT, 'uploads_test');
  if (fs.existsSync(uploads)) {
    for (const f of fs.readdirSync(uploads)) {
      if (f === '.htaccess') continue;
      fs.rmSync(path.join(uploads, f), { recursive: true, force: true });
    }
  }
  const env = { ...process.env, UPKEEP_TESTING: '1', DB_HOST, DB_PORT, DB_NAME: 'db_upkeep_test', DB_USER, DB_PASS };
  const r = spawnSync('bash', [path.join(ROOT, 'tests', 'reset_database.sh')], { cwd: ROOT, env, encoding: 'utf8' });
  if (r.status !== 0) throw new Error('reset_database.sh gagal: ' + (r.stderr || r.stdout));
  console.log('Database uji db_upkeep_test di-reset.');
}
const SHOTS = process.env.SHOTS_DIR || path.join(ROOT, 'docs', 'screenshots');
const FIX = path.join(__dirname, 'fixtures');
fs.mkdirSync(SHOTS, { recursive: true });

const ctxOpts = { reducedMotion: 'reduce', viewport: { width: 1440, height: 900 } };

async function login(page, email, pass) {
  await page.goto(BASE + '/auth/login.php', { waitUntil: 'domcontentloaded' });
  await page.fill('#email', email);
  await page.fill('#password', pass);
  await Promise.all([page.waitForURL('**/dashboard/dashboard.php', { timeout: 15000 }), page.click('button[name="masuk"]')]);
  await page.waitForLoadState('domcontentloaded');
}

async function shot(page, name) {
  await page.waitForTimeout(700);
  await page.screenshot({ path: path.join(SHOTS, name), fullPage: false });
  console.log('SHOT', name);
}

(async () => {
  resetTestEnv();
  const browser = await chromium.launch(launchOpts());

  // Visitor
  const cv = await browser.newContext(ctxOpts);
  const pv = await cv.newPage();
  await pv.goto(BASE + '/index.php', { waitUntil: 'networkidle' });
  await pv.waitForFunction(() => document.getElementById('sistemTeks')?.textContent === 'Beroperasi normal', null, { timeout: 15000 }).catch(() => {});
  await shot(pv, '01-landing-desktop.png');
  await pv.setViewportSize({ width: 390, height: 844 });
  await shot(pv, '02-landing-mobile.png');
  await pv.setViewportSize({ width: 768, height: 1024 });
  await shot(pv, '02b-landing-tablet.png');
  await pv.setViewportSize({ width: 390, height: 844 });
  await pv.goto(BASE + '/auth/login.php', { waitUntil: 'networkidle' });
  await shot(pv, '03-login-mobile.png');
  await cv.close();

  // Reporter
  const cr = await browser.newContext(ctxOpts);
  const pr = await cr.newPage();
  await login(pr, 'mahasiswa@kampus.test', 'user123');
  await pr.waitForSelector('.apexcharts-svg', { timeout: 15000 }).catch(() => {});
  await pr.waitForTimeout(600);
  await shot(pr, '04-reporter-dashboard-desktop.png');
  await pr.setViewportSize({ width: 390, height: 844 });
  await shot(pr, '14-reporter-dashboard-mobile.png');
  await pr.setViewportSize({ width: 768, height: 1024 });
  await shot(pr, '15-reporter-dashboard-tablet.png');
  await pr.setViewportSize({ width: 1440, height: 900 });

  // Create one report with real photo through UI
  await pr.goto(BASE + '/dashboard/tambah_laporan.php', { waitUntil: 'networkidle' });
  const judul = 'AC ruang kelas bocor (contoh)';
  await pr.fill('#judul', judul);
  const katVal = await pr.locator('#kategori_id option').nth(1).getAttribute('value');
  const lokVal = await pr.locator('#lokasi_id option').nth(1).getAttribute('value');
  await pr.selectOption('#kategori_id', katVal);
  await pr.selectOption('#lokasi_id', lokVal);
  await pr.waitForTimeout(400);
  if (await pr.locator('#peringatanSerupa').isVisible()) await pr.click('#tetapBuatLaporan');
  await pr.check('input[name="prioritas"][value="tinggi"]');
  await pr.fill('#deskripsi', 'AC di ruang kelas bocor dan menetes ke meja mahasiswa sejak pagi ini.');
  await pr.setInputFiles('#foto', path.join(FIX, 'foto_rusak.jpg'));
  await pr.waitForSelector('#previewFoto:not(.hidden)');
  await pr.waitForTimeout(400);
  await shot(pr, '05-tambah-laporan-desktop.png');
  await Promise.all([pr.waitForURL('**/dashboard/laporan.php', { timeout: 20000 }), pr.click('#btnKirim')]);
  await pr.waitForLoadState('domcontentloaded');
  const idBaru = await pr.locator('button[data-popup="lihat"]').first().getAttribute('data-id');
  console.log('REPORT_ID', idBaru);
  await pr.setViewportSize({ width: 1440, height: 900 });
  await pr.goto(BASE + '/dashboard/detail.php?id=' + idBaru, { waitUntil: 'networkidle' });
  await pr.waitForTimeout(500);
  await shot(pr, '06-detail-laporan-desktop.png');
  await pr.setViewportSize({ width: 390, height: 844 });
  await shot(pr, '16-detail-laporan-mobile.png');
  await pr.goto(BASE + '/dashboard/profil.php', { waitUntil: 'networkidle' });
  await shot(pr, '17-profil-mobile.png');
  await cr.close();

  // Admin
  const ca = await browser.newContext(ctxOpts);
  const pa = await ca.newPage();
  await login(pa, 'admin@kampus.test', 'admin123');
  await pa.waitForSelector('.apexcharts-svg', { timeout: 15000 }).catch(() => {});
  await pa.waitForTimeout(600);
  await shot(pa, '07-admin-dashboard-desktop.png');
  await pa.setViewportSize({ width: 390, height: 844 });
  await shot(pa, '18-admin-dashboard-mobile.png');
  await pa.setViewportSize({ width: 768, height: 1024 });
  await shot(pa, '18b-admin-dashboard-tablet.png');
  await pa.setViewportSize({ width: 390, height: 844 });
  await pa.goto(BASE + '/dashboard/laporan.php', { waitUntil: 'networkidle' });
  await shot(pa, '20-admin-laporan-mobile.png');
  await pa.setViewportSize({ width: 1440, height: 900 });
  await pa.goto(BASE + '/dashboard/laporan.php', { waitUntil: 'networkidle' });
  await shot(pa, '09-admin-reports-desktop.png');

  // Admin handles the report with repair photo
  await pa.goto(BASE + '/dashboard/detail.php?id=' + idBaru, { waitUntil: 'networkidle' });
  await pa.selectOption('#status', 'diproses');
  await pa.fill('#catatan_admin', 'Teknisi sudah mengecek kebocoran AC dan memesan sparepart.');
  await pa.setInputFiles('#foto_selesai', path.join(FIX, 'foto_rusak.jpg'));
  await Promise.all([pa.waitForLoadState('domcontentloaded'), pa.click('#isi section form[enctype] button[type="submit"]')]);
  await pa.waitForTimeout(500);
  await shot(pa, '10-admin-detail-handling.png');

  await pa.goto(BASE + '/dashboard/kategori.php', { waitUntil: 'networkidle' });
  await shot(pa, '11-admin-kategori-desktop.png');
  await pa.setViewportSize({ width: 768, height: 1024 });
  await shot(pa, '11-admin-kategori-tablet.png');
  await pa.setViewportSize({ width: 1440, height: 900 });
  await pa.goto(BASE + '/dashboard/import.php', { waitUntil: 'networkidle' });
  await shot(pa, '12-admin-import-desktop.png');
  await pa.setViewportSize({ width: 390, height: 844 });
  await shot(pa, '19-admin-import-mobile.png');
  await pa.setViewportSize({ width: 1440, height: 900 });
  await pa.goto(BASE + '/dashboard/rekap.php?mulai=2020-01-01&akhir=2030-12-31', { waitUntil: 'networkidle' });
  await shot(pa, '13-admin-rekap-desktop.png');
  await pa.setViewportSize({ width: 390, height: 844 });
  await shot(pa, '18c-admin-rekap-mobile.png');
  await ca.close();

  await browser.close();
})().catch(e => { console.error('FATAL', e); process.exit(1); });

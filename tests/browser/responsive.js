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
fs.mkdirSync(SHOTS, { recursive: true });

const VIEWPORTS = [
  { name: 'mobile', width: 390, height: 844 },
  { name: 'tablet', width: 768, height: 1024 },
  { name: 'desktop', width: 1440, height: 900 },
];

let pass = 0, fail = 0;
const failures = [];
const errors = [];
function check(name, cond, detail = '') {
  if (cond) { pass++; console.log('PASS | ' + name); }
  else { fail++; failures.push(name + (detail ? ' :: ' + detail : '')); console.log('FAIL | ' + name + (detail ? ' :: ' + detail : '')); }
}
function monitor(page, label) {
  page.on('console', m => {
    if (m.type() !== 'error') return;
    const loc = (m.location() && m.location().url) || '';
    if (m.text().includes('favicon.ico')) return;
    if (m.text().includes('403 (Forbidden)') && loc.includes('/uploads')) return;
    errors.push(`[${label}] console: ${m.text()} @ ${loc}`);
  });
  page.on('pageerror', e => errors.push(`[${label}] pageerror: ${e.message}`));
  page.on('requestfailed', r => {
    if ((r.failure()?.errorText || '').includes('ERR_ABORTED')) return;
    errors.push(`[${label}] requestfailed: ${r.url()} (${r.failure()?.errorText})`);
  });
  page.on('response', r => {
    if (r.status() >= 400) {
      const u = r.url();
      if (r.status() === 403 && (u.includes('/uploads') || u.includes('foto.php'))) return;
      if (u.includes('favicon')) return;
      errors.push(`[${label}] HTTP ${r.status()}: ${u}`);
    }
  });
}

async function login(page, email, pass) {
  await page.goto(BASE + '/auth/login.php', { waitUntil: 'domcontentloaded' });
  await page.fill('#email', email);
  await page.fill('#password', pass);
  await Promise.all([page.waitForURL('**/dashboard/dashboard.php', { timeout: 15000 }), page.click('button[name="masuk"]')]);
  await page.waitForLoadState('domcontentloaded');
}

async function overflowInfo(page) {
  return await page.evaluate(() => {
    const doc = document.documentElement;
    const vw = window.innerWidth;
    const sw = Math.max(doc.scrollWidth, document.body ? document.body.scrollWidth : 0);
    const offenders = [];
    if (sw > vw + 1) {
      document.querySelectorAll('body *').forEach(el => {
        const r = el.getBoundingClientRect();
        if (r.width > 0 && r.right > vw + 1 && r.left < vw) {
          const cs = getComputedStyle(el);
          if (cs.position === 'fixed') return;
          let p = el.parentElement, inScroll = false;
          while (p && p !== document.body) {
            const pcs = getComputedStyle(p);
            if (/(auto|scroll|hidden)/.test(pcs.overflowX)) { inScroll = true; break; }
            p = p.parentElement;
          }
          if (!inScroll) offenders.push((el.tagName + '.' + (el.className || '').toString().split(' ').slice(0, 2).join('.')).slice(0, 80) + ' right=' + Math.round(r.right));
        }
      });
    }
    return { vw, sw, offenders: offenders.slice(0, 5) };
  });
}

async function checkPage(page, vp, label, url, shotName) {
  const resp = await page.goto(BASE + url, { waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(500);
  check(`${label} [${vp.name}] HTTP 200`, resp.status() === 200, 'status=' + resp.status());
  const info = await overflowInfo(page);
  check(`${label} [${vp.name}] tanpa horizontal overflow`, info.sw <= info.vw + 1, `scrollWidth=${info.sw} viewport=${info.vw} offenders=${info.offenders.join('; ')}`);
  if (shotName) await page.screenshot({ path: path.join(SHOTS, shotName), fullPage: false });
}

(async () => {
  resetTestEnv();
  const browser = await chromium.launch(launchOpts());

  for (const vp of VIEWPORTS) {
    // ---------- Visitor pages ----------
    const ctx = await browser.newContext({ viewport: { width: vp.width, height: vp.height } });
    const page = await ctx.newPage();
    monitor(page, 'visitor-' + vp.name);
    await checkPage(page, vp, 'Landing', '/index.php', vp.name === 'mobile' ? '02-landing-mobile.png' : (vp.name === 'tablet' ? '02b-landing-tablet.png' : null));
    if (vp.name === 'mobile') {
      // FAQ accordion, mobile nav usable
      await page.click('[data-faq]');
      check('Landing mobile FAQ dapat dibuka', await page.locator('[data-faq]').first().evaluate(el => !el.nextElementSibling.classList.contains('hidden')));
    }
    await checkPage(page, vp, 'Login', '/auth/login.php', vp.name === 'mobile' ? '03-login-mobile.png' : null);
    await checkPage(page, vp, 'Registrasi', '/auth/register.php');
    await ctx.close();

    // ---------- Reporter pages ----------
    const ctxR = await browser.newContext({ viewport: { width: vp.width, height: vp.height } });
    const pr = await ctxR.newPage();
    monitor(pr, 'reporter-' + vp.name);
    await login(pr, 'mahasiswa@kampus.test', 'user123');
    await pr.waitForSelector('.apexcharts-svg', { timeout: 15000 }).catch(() => {});
    { const info = await overflowInfo(pr); check(`Dashboard pelapor [${vp.name}] tanpa horizontal overflow`, info.sw <= info.vw + 1, `sw=${info.sw} vw=${info.vw}`); }
    check(`Dashboard pelapor [${vp.name}] grafik tampil`, (await pr.locator('.apexcharts-svg').count()) >= 2);
    if (vp.name === 'mobile' || vp.name === 'tablet') {
      await pr.screenshot({ path: path.join(SHOTS, vp.name === 'mobile' ? '14-reporter-dashboard-mobile.png' : '15-reporter-dashboard-tablet.png'), fullPage: false });
    } else {
      await pr.screenshot({ path: path.join(SHOTS, '04-reporter-dashboard-desktop.png'), fullPage: false });
    }
    if (vp.name === 'mobile') {
      // Mobile menu drawer
      const before = await pr.locator('#sidebar').evaluate(el => getComputedStyle(el).transform);
      await pr.click('#btnMenu');
      await pr.waitForTimeout(400);
      const after = await pr.locator('#sidebar').evaluate(el => getComputedStyle(el).transform);
      check('Menu mobile dapat dibuka dari tombol sidebar', before !== after, `${before} -> ${after}`);
      check('Overlay menu mobile tampil saat sidebar dibuka', !(await pr.locator('#overlay').evaluate(el => el.classList.contains('hidden'))));
      await pr.click('#overlay', { position: { x: 380, y: 400 } });
      await pr.waitForTimeout(400);
      check('Overlay menu mobile menutup sidebar', await pr.locator('#sidebar').evaluate(el => getComputedStyle(el).transform) === before);
    }
    await checkPage(pr, vp, 'Daftar laporan pelapor', '/dashboard/laporan.php');
    await checkPage(pr, vp, 'Buat laporan', '/dashboard/tambah_laporan.php');
    await checkPage(pr, vp, 'Detail laporan pelapor', '/dashboard/detail.php?id=7', vp.name === 'mobile' ? '16-detail-laporan-mobile.png' : null);
    await checkPage(pr, vp, 'Profil pelapor', '/dashboard/profil.php', vp.name === 'mobile' ? '17-profil-mobile.png' : null);
    await ctxR.close();

    // ---------- Admin pages ----------
    const ctxA = await browser.newContext({ viewport: { width: vp.width, height: vp.height } });
    const pa = await ctxA.newPage();
    monitor(pa, 'admin-' + vp.name);
    await login(pa, 'admin@kampus.test', 'admin123');
    await pa.waitForSelector('.apexcharts-svg', { timeout: 15000 }).catch(() => {});
    { const info = await overflowInfo(pa); check(`Dashboard admin [${vp.name}] tanpa horizontal overflow`, info.sw <= info.vw + 1, `sw=${info.sw} vw=${info.vw}`); }
    check(`Dashboard admin [${vp.name}] grafik tampil`, (await pa.locator('.apexcharts-svg').count()) >= 2);
    if (vp.name === 'mobile') await pa.screenshot({ path: path.join(SHOTS, '18-admin-dashboard-mobile.png'), fullPage: false });
    if (vp.name === 'tablet') await pa.screenshot({ path: path.join(SHOTS, '18b-admin-dashboard-tablet.png'), fullPage: false });
    await checkPage(pa, vp, 'Daftar laporan admin', '/dashboard/laporan.php', vp.name === 'mobile' ? '20-admin-laporan-mobile.png' : null);
    await checkPage(pa, vp, 'Detail laporan admin', '/dashboard/detail.php?id=7');
    await checkPage(pa, vp, 'Kategori admin', '/dashboard/kategori.php', vp.name === 'tablet' ? '11-admin-kategori-tablet.png' : null);
    await checkPage(pa, vp, 'Lokasi admin', '/dashboard/lokasi.php');
    await checkPage(pa, vp, 'Import admin', '/dashboard/import.php', vp.name === 'mobile' ? '19-admin-import-mobile.png' : null);
    await checkPage(pa, vp, 'Rekap admin', '/dashboard/rekap.php?mulai=2020-01-01&akhir=2030-12-31', vp.name === 'mobile' ? '18c-admin-rekap-mobile.png' : null);
    await checkPage(pa, vp, 'Profil admin', '/dashboard/profil.php');
    // Modal kategori pada mobile tidak overflow
    await pa.goto(BASE + '/dashboard/kategori.php', { waitUntil: 'domcontentloaded' });
    await pa.click('#tambahData');
    await pa.waitForSelector('#modalData:not(.hidden)');
    const modalInfo = await pa.evaluate(() => {
      const m = document.querySelector('#modalData section');
      const r = m.getBoundingClientRect();
      return { left: r.left, right: r.right, vw: window.innerWidth };
    });
    check(`Modal kategori [${vp.name}] masuk layar`, modalInfo.left >= 0 && modalInfo.right <= modalInfo.vw + 1, JSON.stringify(modalInfo));
    await ctxA.close();
  }

  await browser.close();
  console.log('----------------------------------------');
  console.log(`TOTAL PASS=${pass} FAIL=${fail}`);
  if (failures.length) console.log('FAILURES:\n' + failures.map(f => ' - ' + f).join('\n'));
  console.log('UNEXPECTED_ERRORS=' + errors.length);
  if (errors.length) console.log(errors.slice(0, 40).join('\n'));
  process.exit(fail > 0 || errors.length > 0 ? 1 : 0);
})().catch(e => { console.error('FATAL', e); console.log(`TOTAL PASS=${pass} FAIL=${fail}`); process.exit(2); });

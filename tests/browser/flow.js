const { chromium } = require('playwright');
const { spawnSync } = require('child_process');
const fs = require('fs');
const path = require('path');
const XLSX = require('xlsx');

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
const UPLOADS = path.join(ROOT, 'uploads_test');
const FIX = path.join(__dirname, 'fixtures');
const OUT = path.join(os.tmpdir(), 'upkeep_browser_downloads');
const SHOTS = process.env.SHOTS_DIR || path.join(ROOT, 'docs', 'screenshots');
const MYSQL = process.env.MYSQL_BIN || 'mysql';
fs.mkdirSync(FIX, { recursive: true });
fs.mkdirSync(OUT, { recursive: true });
fs.mkdirSync(SHOTS, { recursive: true });

let pass = 0, fail = 0;
const failures = [];
function check(name, cond, detail = '') {
  if (cond) { pass++; console.log('PASS | ' + name); }
  else { fail++; failures.push(name + (detail ? ' :: ' + detail : '')); console.log('FAIL | ' + name + (detail ? ' :: ' + detail : '')); }
}
function sql(q) {
  const env = { ...process.env };
  if (DB_PASS) env.MYSQL_PWD = DB_PASS;
  const r = spawnSync(MYSQL, ['--protocol=TCP', '-h' + DB_HOST, '-P' + DB_PORT, '-u' + DB_USER, '-N', '-B', 'db_upkeep_test', '-e', q], { encoding: 'utf8', env });
  if (r.status !== 0) throw new Error('SQL error: ' + r.stderr + ' QUERY: ' + q);
  return r.stdout.trim();
}
function sqlRows(q) {
  const out = sql(q);
  return out ? out.split(/\r?\n/).map(l => l.split('\t')) : [];
}

const errors = [];
const expected = [];
function attachMonitor(page, label) {
  page.on('console', m => { if (m.type() === 'error') { const loc = (m.location() && m.location().url) || ''; if (m.text().includes('404 (Not Found)') && loc.includes('favicon.ico')) { expected.push('favicon on error page'); return; } if (m.text().includes('403 (Forbidden)') && loc.includes('/uploads')) { expected.push(`[${label}] console 403 ${loc}`); return; } errors.push(`[${label}] console: ${m.text()} @ ${loc}`); } });
  page.on('pageerror', e => errors.push(`[${label}] pageerror: ${e.message}`));
  page.on('requestfailed', r => {
    const u = r.url();
    if (u.includes('favicon')) return; if ((r.failure()?.errorText || '').includes('ERR_ABORTED')) return;
    errors.push(`[${label}] requestfailed: ${u} (${r.failure()?.errorText})`);
  });
  page.on('response', r => {
    if (r.status() >= 400) {
      const u = r.url();
      if (r.status() === 403 && (u.includes('/uploads') || u.includes('foto.php'))) { expected.push(`[${label}] ${r.status()} ${u}`); return; }
      errors.push(`[${label}] HTTP ${r.status()}: ${u}`);
    }
  });
}

async function login(page, email, password) {
  await page.goto(BASE + '/auth/login.php', { waitUntil: 'domcontentloaded' });
  await page.fill('#email', email);
  await page.fill('#password', password);
  await Promise.all([page.waitForURL('**/dashboard/dashboard.php', { timeout: 15000 }), page.click('button[name="masuk"]')]);
  await page.waitForLoadState('domcontentloaded');
}

async function logout(page) {
  await page.click('#btnProfil');
  await page.waitForSelector('#menuProfil:not(.hidden)');
  await Promise.all([page.waitForURL('**/auth/login.php', { timeout: 15000 }), page.click('#menuProfil button[type="submit"]')]);
  await page.waitForLoadState('domcontentloaded');
}

(async () => {
  resetTestEnv();
  const browser = await chromium.launch(launchOpts());

  // ================= VISITOR =================
  const ctxV = await browser.newContext({ viewport: { width: 1440, height: 900 } });
  const pv = await ctxV.newPage();
  attachMonitor(pv, 'visitor');

  let resp = await pv.goto(BASE + '/index.php', { waitUntil: 'domcontentloaded' });
  check('Landing page HTTP 200', resp.status() === 200, 'status=' + resp.status());
  check('Landing menampilkan judul Upkeep', (await pv.title()).includes('Upkeep'), await pv.title());
  await pv.waitForFunction(() => document.getElementById('sistemTeks')?.textContent === 'Beroperasi normal', null, { timeout: 15000 }).catch(() => {});
  check('Status layanan menampilkan "Beroperasi normal"', (await pv.textContent('#sistemTeks')).trim() === 'Beroperasi normal', await pv.textContent('#sistemTeks'));
  check('Status layanan menampilkan aktivitas dari database', (await pv.locator('#daftarAktivitas li').count()) > 0);
  // Navigasi anchor
  for (const id of ['cara-kerja', 'fitur', 'status', 'faq']) {
    check(`Navigasi anchor #${id} ada`, (await pv.locator('#' + id).count()) === 1);
  }
  // FAQ accordion
  await pv.click('[data-faq]');
  check('FAQ accordion membuka jawaban', await pv.locator('[data-faq]').first().evaluate(el => !el.nextElementSibling.classList.contains('hidden')));
  // Landing screenshot
  await pv.screenshot({ path: path.join(SHOTS, '01-landing-desktop.png'), fullPage: false });

  // Register validation + success
  await pv.goto(BASE + '/auth/register.php', { waitUntil: 'domcontentloaded' });
  check('Halaman registrasi dapat dibuka', (await pv.title()).includes('Upkeep'));
  await pv.fill('#nama', 'Pelapor Browser');
  await pv.fill('#email', 'mahasiswa@kampus.test');
  await pv.selectOption('#tipe', 'mahasiswa');
  const fak = await pv.locator('#fakultas option').nth(1).getAttribute('value');
  await pv.selectOption('#fakultas', fak);
  const jur = await pv.locator('#jurusan option').nth(1).getAttribute('value');
  await pv.selectOption('#jurusan', jur);
  await pv.fill('#no_induk', '20247701');
  await pv.fill('#password', 'RahasiaBrowser123');
  await pv.fill('#konfirmasi', 'RahasiaBrowser123');
  await Promise.all([pv.waitForLoadState('domcontentloaded'), pv.click('button[name="daftar"]')]);
  check('Registrasi email duplikat menampilkan error', (await pv.textContent('body')).includes('Email sudah terdaftar'), '');
  // Short password client/server
  await pv.fill('#email', 'pelapor.browser@kampus.test');
  await pv.fill('#password', 'pendek');
  await pv.fill('#konfirmasi', 'pendek');
  // bypass HTML minlength by removing attribute for server-side validation test
  await pv.evaluate(() => { document.getElementById('password').removeAttribute('minlength'); document.getElementById('konfirmasi').removeAttribute('minlength'); });
  await Promise.all([pv.waitForLoadState('domcontentloaded'), pv.click('button[name="daftar"]')]);
  check('Registrasi password pendek ditolak server', (await pv.textContent('body')).includes('Password minimal 8 karakter'));
  await pv.fill('#password', 'RahasiaBrowser123');
  await pv.fill('#konfirmasi', 'RahasiaBrowser123');
  await Promise.all([pv.waitForURL('**/auth/login.php', { timeout: 15000 }), pv.click('button[name="daftar"]')]);
  await pv.waitForLoadState('domcontentloaded');
  check('Registrasi akun baru berhasil dan diarahkan ke login', pv.url().includes('auth/login.php'));
  check('Pesan registrasi berhasil tampil', (await pv.textContent('body')).includes('Registrasi berhasil'), '');
  check('Akun baru tersimpan di database dengan role user', sql("SELECT role FROM users WHERE email='pelapor.browser@kampus.test';") === 'user');

  // Login invalid
  await pv.fill('#email', 'pelapor.browser@kampus.test');
  await pv.fill('#password', 'PasswordSalah1');
  await Promise.all([pv.waitForLoadState('domcontentloaded'), pv.click('button[name="masuk"]')]);
  check('Login password salah menampilkan pesan error', (await pv.textContent('body')).includes('Email atau password salah'));

  // Login valid as reporter
  await login(pv, 'pelapor.browser@kampus.test', 'RahasiaBrowser123');
  check('Login pelapor masuk dashboard', pv.url().includes('dashboard/dashboard.php'));
  check('Dashboard menampilkan sapaan pengguna', (await pv.textContent('body')).includes('Halo, Pelapor'));
  await pv.waitForSelector('.apexcharts-svg', { timeout: 15000 }).catch(() => {});
  check('Grafik dashboard pelapor dirender', (await pv.locator('.apexcharts-svg').count()) >= 2, 'svg=' + await pv.locator('.apexcharts-svg').count());
  check('Kartu ringkasan dashboard pelapor tampil', (await pv.locator('[data-count]').count()) === 4);
  await pv.screenshot({ path: path.join(SHOTS, '04-reporter-dashboard-desktop.png'), fullPage: false });

  // Validation on create form
  await pv.goto(BASE + '/dashboard/tambah_laporan.php', { waitUntil: 'domcontentloaded' });
  await pv.click('#btnKirim');
  await pv.waitForTimeout(300);
  check('Validasi form laporan kosong menampilkan error judul', (await pv.textContent('#judulError')).includes('wajib diisi'));
  check('Form kosong tidak terkirim', pv.url().includes('tambah_laporan.php'));

  // Create report A with real photo
  const judulA = 'AC ruang kelas bocor browser';
  await pv.fill('#judul', judulA);
  const katVal = await pv.locator('#kategori_id option').nth(1).getAttribute('value');
  const lokVal = await pv.locator('#lokasi_id option').nth(1).getAttribute('value');
  await pv.selectOption('#kategori_id', katVal);
  await pv.selectOption('#lokasi_id', lokVal);
  await pv.waitForTimeout(800);
  if (await pv.locator('#peringatanSerupa').isVisible()) {
    await pv.click('#tetapBuatLaporan');
  }
  await pv.check('input[name="prioritas"][value="tinggi"]');
  await pv.fill('#deskripsi', 'AC di ruang kelas bocor dan menetes ke meja mahasiswa sejak pagi ini.');
  await pv.setInputFiles('#foto', path.join(FIX, 'foto_rusak.jpg'));
  await pv.waitForSelector('#previewFoto:not(.hidden)');
  check('Preview foto tampil setelah memilih foto nyata', await pv.locator('#gambarPreview').evaluate(img => img.complete && img.naturalWidth > 0));
  await pv.screenshot({ path: path.join(SHOTS, '05-tambah-laporan-desktop.png'), fullPage: false });
  await Promise.all([pv.waitForURL('**/dashboard/laporan.php', { timeout: 20000 }), pv.click('#btnKirim')]);
  await pv.waitForLoadState('domcontentloaded');
  check('Laporan baru berhasil dibuat dan muncul di daftar', (await pv.textContent('body')).includes(judulA));
  const rowA = sqlRows(`SELECT id, foto, status FROM laporan WHERE judul='${judulA}' ORDER BY id DESC LIMIT 1;`)[0];
  check('Laporan baru tersimpan di database', !!rowA, JSON.stringify(rowA));
  const idA = rowA ? rowA[0] : null;
  const fotoA1 = rowA ? rowA[1] : null;
  check('Status awal laporan adalah dilaporkan', rowA && rowA[2] === 'dilaporkan');
  check('File foto nyata tersimpan di uploads_test', fotoA1 && fs.existsSync(path.join(UPLOADS, fotoA1)), String(fotoA1));

  // List: search & filter
  await pv.goto(BASE + '/dashboard/laporan.php?q=' + encodeURIComponent('bocor browser'), { waitUntil: 'domcontentloaded' });
  check('Pencarian laporan menemukan laporan baru', (await pv.textContent('body')).includes(judulA));
  await pv.goto(BASE + '/dashboard/laporan.php?prioritas=tinggi', { waitUntil: 'domcontentloaded' });
  check('Filter prioritas menampilkan laporan baru', (await pv.textContent('body')).includes(judulA));
  await pv.goto(BASE + '/dashboard/laporan.php?status=selesai', { waitUntil: 'domcontentloaded' });
  check('Filter status selesai tidak menampilkan laporan baru', !(await pv.textContent('body')).includes(judulA));
  // Popup detail from list
  await pv.goto(BASE + '/dashboard/laporan.php', { waitUntil: 'domcontentloaded' });
  await pv.locator(`button[data-popup="lihat"][data-id="${idA}"]`).first().click();
  await pv.waitForSelector('#popupLaporan:not(.hidden)');
  await pv.waitForSelector('#timelineStatus:not(.hidden)', { timeout: 10000 }).catch(() => {});
  check('Popup detail menampilkan data laporan', (await pv.textContent('#detailJudul')).includes(judulA));
  check('Timeline popup dimuat dari API', (await pv.locator('#timelineStatus li').count()) >= 1, 'li=' + await pv.locator('#timelineStatus li').count());
  await pv.click('#popupTutup');

  // Detail page
  await pv.goto(BASE + '/dashboard/detail.php?id=' + idA, { waitUntil: 'domcontentloaded' });
  check('Halaman detail menampilkan laporan', (await pv.textContent('body')).includes(judulA));
  await pv.waitForSelector('img[alt^="Foto laporan"]', { timeout: 10000 });
  const loadedA = await pv.locator('img[alt^="Foto laporan"]').evaluate(img => img.complete && img.naturalWidth > 0);
  check('Foto laporan dapat dimuat lewat endpoint foto', loadedA);
  check('Timeline awal tampil di detail', (await pv.textContent('body')).includes('Laporan diterima'));
  check('Pelapor tidak melihat form penanganan admin', (await pv.locator('#status').count()) === 0);
  await pv.screenshot({ path: path.join(SHOTS, '06-detail-laporan-desktop.png'), fullPage: false });

  // Direct access to uploads/protected photo as reporter
  const directResp = await pv.goto(BASE + '/uploads_test/' + fotoA1);
  check('Akses langsung file uploads_test ditolak (403)', directResp.status() === 403, 'status=' + directResp.status());
  await pv.goto(BASE + '/dashboard/foto.php?id=' + idA + '&jenis=foto&file=' + encodeURIComponent(fotoA1), { waitUntil: 'domcontentloaded' });
  const ownPhotoResp = await pv.request.get(BASE + '/dashboard/foto.php?id=' + idA + '&jenis=foto&file=' + encodeURIComponent(fotoA1));
  check('Endpoint foto mengizinkan pemilik (200)', ownPhotoResp.status() === 200);
  await pv.goto(BASE + '/dashboard/detail.php?id=1', { waitUntil: 'domcontentloaded' });
  check('Pelapor tidak dapat membuka detail laporan pengguna lain', pv.url().includes('laporan.php'));
  const otherPhoto = await pv.request.get(BASE + '/dashboard/foto.php?id=1&jenis=foto&file=x.png');
  check('Endpoint foto menolak foto laporan pengguna lain (403)', otherPhoto.status() === 403, 'status=' + otherPhoto.status());
  await pv.goto(BASE + '/dashboard/kategori.php', { waitUntil: 'domcontentloaded' });
  check('Pelapor ditolak dari halaman admin', pv.url().includes('dashboard/dashboard.php'));

  // Edit report + replace photo
  await pv.goto(BASE + '/dashboard/edit.php?id=' + idA, { waitUntil: 'domcontentloaded' });
  check('Halaman edit laporan dapat dibuka', (await pv.inputValue('#judul')) === judulA);
  const judulA2 = 'AC ruang kelas bocor (diedit)';
  await pv.fill('#judul', judulA2);
  await pv.setInputFiles('#foto', path.join(FIX, 'foto_rusak.jpg'));
  await Promise.all([pv.waitForURL('**/dashboard/laporan.php', { timeout: 20000 }), pv.click('#isi form button[type="submit"]')]);
  await pv.waitForLoadState('domcontentloaded');
  check('Edit laporan memperbarui daftar', (await pv.textContent('body')).includes(judulA2));
  const rowA2 = sqlRows(`SELECT judul, foto FROM laporan WHERE id=${idA};`)[0];
  check('Judul laporan berubah di database', rowA2 && rowA2[0] === judulA2);
  const fotoA2 = rowA2 ? rowA2[1] : null;
  check('Penggantian foto menghasilkan nama file baru', fotoA2 && fotoA2 !== fotoA1, `${fotoA1} -> ${fotoA2}`);
  check('Foto lama dihapus dari penyimpanan', fotoA1 && !fs.existsSync(path.join(UPLOADS, fotoA1)));
  check('Foto baru tersimpan di penyimpanan', fotoA2 && fs.existsSync(path.join(UPLOADS, fotoA2)));

  // Create extra report B and C for pagination, then delete B
  for (const [t, lokIdx] of [[2, 2], [3, 3], [4, 4]]) {
    await pv.goto(BASE + '/dashboard/tambah_laporan.php', { waitUntil: 'domcontentloaded' });
    const judul = 'Laporan tambahan browser ' + t;
    await pv.fill('#judul', judul);
    await pv.selectOption('#kategori_id', katVal);
    const lv = await pv.locator('#lokasi_id option').nth(lokIdx).getAttribute('value');
    await pv.selectOption('#lokasi_id', lv);
    await pv.waitForTimeout(600);
    if (await pv.locator('#peringatanSerupa').isVisible()) await pv.click('#tetapBuatLaporan');
    await pv.fill('#deskripsi', 'Laporan tambahan untuk menguji pagination dan penghapusan laporan di aplikasi.');
    await Promise.all([pv.waitForURL('**/dashboard/laporan.php', { timeout: 20000 }), pv.click('#btnKirim')]);
    await pv.waitForLoadState('domcontentloaded');
  }
  // Delete second extra report via list UI (Batalkan)
  await pv.goto(BASE + '/dashboard/laporan.php?q=' + encodeURIComponent('Laporan tambahan browser 2'), { waitUntil: 'domcontentloaded' });
  check('Laporan tambahan tampil di daftar', (await pv.textContent('body')).includes('Laporan tambahan browser 2'));
  await pv.locator('form[action="hapus.php"] button').first().click();
  await pv.waitForSelector('.swal2-confirm', { timeout: 10000 });
  await Promise.all([pv.waitForLoadState('domcontentloaded'), pv.click('.swal2-confirm')]);
  await pv.waitForTimeout(800);
  check('Batalkan laporan via dialog konfirmasi berhasil', sql("SELECT COUNT(*) FROM laporan WHERE judul='Laporan tambahan browser 2';") === '0');
  check('Laporan yang dibatalkan hilang dari daftar', !(await pv.textContent('body')).includes('Laporan tambahan browser 2'));

  // Profile update
  await pv.goto(BASE + '/dashboard/profil.php', { waitUntil: 'domcontentloaded' });
  await pv.fill('#nama', 'Pelapor Browser Update');
  await Promise.all([pv.waitForLoadState('domcontentloaded'), pv.locator('form input[name="aksi"][value="update_profil"]').locator('xpath=ancestor::form').locator('button[type="submit"]').click()]);
  check('Perubahan nama profil berhasil', (await pv.textContent('body')).includes('Pelapor Browser Update'));
  check('Nama baru tersimpan di database', sql("SELECT nama FROM users WHERE email='pelapor.browser@kampus.test';") === 'Pelapor Browser Update');

  // Password change
  await pv.fill('#password_lama', 'RahasiaBrowser123');
  await pv.fill('#password_baru', 'RahasiaBrowser456');
  await pv.fill('#konfirmasi_password', 'RahasiaBrowser456');
  await Promise.all([pv.waitForLoadState('domcontentloaded'), pv.locator('form input[name="aksi"][value="ganti_password"]').locator('xpath=ancestor::form').locator('button[type="submit"]').click()]);
  check('Perubahan password menampilkan pesan sukses', (await pv.textContent('body')).includes('Password berhasil diganti'));

  // Rekap authorization as reporter (only own reports)
  await pv.goto(BASE + '/dashboard/rekap.php?mulai=2020-01-01&akhir=2030-12-31', { waitUntil: 'domcontentloaded' });
  const repRekap = await pv.textContent('#tabelRekap');
  check('Rekap pelapor hanya memuat laporan miliknya', repRekap.includes(judulA2) && !repRekap.includes('Stop kontak lab mati'), '');

  // Logout via browser button
  await pv.goto(BASE + '/dashboard/dashboard.php', { waitUntil: 'domcontentloaded' });
  await logout(pv);
  check('Logout via tombol browser mengarahkan ke login', pv.url().includes('auth/login.php'));
  const afterLogout = await pv.goto(BASE + '/dashboard/dashboard.php', { waitUntil: 'domcontentloaded' });
  check('Setelah logout dashboard kembali meminta login', pv.url().includes('auth/login.php'));
  // login with old fails, new works
  await pv.fill('#email', 'pelapor.browser@kampus.test');
  await pv.fill('#password', 'RahasiaBrowser123');
  await Promise.all([pv.waitForLoadState('domcontentloaded'), pv.click('button[name="masuk"]')]);
  check('Login dengan password lama ditolak setelah ganti password', (await pv.textContent('body')).includes('Email atau password salah'));
  await login(pv, 'pelapor.browser@kampus.test', 'RahasiaBrowser456');
  check('Login dengan password baru berhasil', pv.url().includes('dashboard/dashboard.php'));
  check('Topbar menampilkan nama profil yang diperbarui', (await pv.textContent('body')).includes('Pelapor Browser Update'));

  await ctxV.close();

  // ================= ADMIN =================
  const ctxA = await browser.newContext({ viewport: { width: 1440, height: 900 }, acceptDownloads: true });
  const pa = await ctxA.newPage();
  attachMonitor(pa, 'admin');
  await pa.goto(BASE + '/auth/login.php', { waitUntil: 'domcontentloaded' });
  await login(pa, 'admin@kampus.test', 'admin123');
  check('Login admin berhasil', pa.url().includes('dashboard/dashboard.php'));
  check('Dashboard admin menampilkan "Perlu Perhatian"', (await pa.textContent('body')).includes('Perlu Perhatian'));
  await pa.waitForSelector('.apexcharts-svg', { timeout: 15000 }).catch(() => {});
  check('Grafik dashboard admin dirender', (await pa.locator('.apexcharts-svg').count()) >= 2, 'svg=' + await pa.locator('.apexcharts-svg').count());
  await pa.screenshot({ path: path.join(SHOTS, '07-admin-dashboard-desktop.png'), fullPage: false });

  // Admin list: all reports, reporter names, pagination, search, filter
  await pa.goto(BASE + '/dashboard/laporan.php', { waitUntil: 'domcontentloaded' });
  const listBody = await pa.textContent('body');
  check('Daftar admin menampilkan laporan pelapor', listBody.includes(judulA2));
  check('Daftar admin menampilkan nama pelapor', listBody.includes('Pelapor Browser Update'));
  const totalLap = parseInt(sql('SELECT COUNT(*) FROM laporan;'), 10);
  check('Jumlah laporan uji cukup untuk pagination (>= 11)', totalLap >= 11, 'total=' + totalLap);
  const hal2 = await pa.goto(BASE + '/dashboard/laporan.php?hal=2', { waitUntil: 'domcontentloaded' });
  check('Pagination halaman 2 admin dapat dibuka (200)', hal2.status() === 200);
  check('Halaman 2 menampilkan data laporan', (await pa.locator('#tabelLaporan tbody tr').count()) >= 1);
  await pa.goto(BASE + '/dashboard/laporan.php?q=' + encodeURIComponent('Stop kontak'), { waitUntil: 'domcontentloaded' });
  check('Pencarian admin menemukan laporan pengguna lain', (await pa.textContent('body')).includes('Stop kontak lab mati'));
  await pa.goto(BASE + '/dashboard/laporan.php?status=diproses', { waitUntil: 'domcontentloaded' });
  check('Filter status admin berjalan', !(await pa.textContent('body')).includes('Stop kontak lab mati'));
  await pa.goto(BASE + '/dashboard/laporan.php', { waitUntil: 'domcontentloaded' });
  await pa.screenshot({ path: path.join(SHOTS, '09-admin-reports-desktop.png'), fullPage: false });

  // Admin detail + status + note + repair photo
  await pa.goto(BASE + '/dashboard/detail.php?id=' + idA, { waitUntil: 'domcontentloaded' });
  check('Admin dapat membuka detail laporan pelapor', (await pa.textContent('body')).includes(judulA2));
  await pa.selectOption('#status', 'diproses');
  await pa.fill('#catatan_admin', 'Teknisi sudah mengecek kebocoran AC dan memesan sparepart.');
  await pa.setInputFiles('#foto_selesai', path.join(FIX, 'foto_rusak.jpg'));
  await Promise.all([pa.waitForLoadState('domcontentloaded'), pa.click('#isi section form[enctype] button[type="submit"]')]);
  check('Perubahan status oleh admin menampilkan pesan sukses', (await pa.textContent('body')).includes('Status laporan berhasil diperbarui'));
  const rowAfterProc = sqlRows(`SELECT status, catatan_admin, foto_selesai FROM laporan WHERE id=${idA};`)[0];
  check('Status laporan menjadi diproses di database', rowAfterProc && rowAfterProc[0] === 'diproses', JSON.stringify(rowAfterProc));
  check('Catatan admin tersimpan', rowAfterProc && (rowAfterProc[1] || '').includes('Teknisi sudah mengecek'));
  const fotoSelesai1 = rowAfterProc ? rowAfterProc[2] : null;
  check('Foto hasil perbaikan tersimpan di uploads_test', fotoSelesai1 && fs.existsSync(path.join(UPLOADS, fotoSelesai1)), String(fotoSelesai1));
  check('Timeline mencatat perubahan admin', (await pa.textContent('body')).includes('Teknisi sudah mengecek'));
  await pa.waitForSelector('img[alt^="Foto hasil perbaikan"]', { timeout: 10000 });
  check('Foto hasil perbaikan dapat dimuat lewat endpoint', await pa.locator('img[alt^="Foto hasil perbaikan"]').evaluate(img => img.complete && img.naturalWidth > 0));
  await pa.screenshot({ path: path.join(SHOTS, '10-admin-detail-handling.png'), fullPage: false });

  // Replace repair photo + mark selesai
  await pa.selectOption('#status', 'selesai');
  await pa.fill('#catatan_admin', 'Perbaikan selesai dan sudah diuji bersama pelapor.');
  await pa.setInputFiles('#foto_selesai', path.join(FIX, 'foto_rusak.jpg'));
  await Promise.all([pa.waitForLoadState('domcontentloaded'), pa.click('#isi section form[enctype] button[type="submit"]')]);
  const rowAfterDone = sqlRows(`SELECT status, foto_selesai FROM laporan WHERE id=${idA};`)[0];
  check('Status laporan menjadi selesai di database', rowAfterDone && rowAfterDone[0] === 'selesai');
  const fotoSelesai2 = rowAfterDone ? rowAfterDone[1] : null;
  check('Penggantian foto perbaikan menghasilkan file baru', fotoSelesai2 && fotoSelesai2 !== fotoSelesai1);
  check('Foto perbaikan lama dihapus', fotoSelesai1 && !fs.existsSync(path.join(UPLOADS, fotoSelesai1)));
  const timelineAdmin = await pa.textContent('body');
  check('Timeline memuat seluruh perubahan status', timelineAdmin.includes('Dilaporkan') && timelineAdmin.includes('Diproses') && timelineAdmin.includes('Selesai'));
  check('Timeline menampilkan nama admin pelaku', timelineAdmin.includes('Admin'));

  // Admin popup timeline from laporan list
  await pa.goto(BASE + '/dashboard/laporan.php?q=' + encodeURIComponent('bocor'), { waitUntil: 'domcontentloaded' });
  await pa.locator(`button[data-popup="lihat"][data-id="${idA}"]`).first().click();
  await pa.waitForSelector('#popupLaporan:not(.hidden)');
  await pa.waitForSelector('#timelineStatus:not(.hidden)', { timeout: 10000 }).catch(() => {});
  check('Popup timeline admin memuat riwayat dari API', (await pa.locator('#timelineStatus li').count()) >= 3, 'li=' + await pa.locator('#timelineStatus li').count());
  await pa.click('#popupTutup');

  // CRUD Kategori
  await pa.goto(BASE + '/dashboard/kategori.php', { waitUntil: 'domcontentloaded' });
  await pa.click('#tambahData');
  await pa.fill('#namaKategori', 'Kategori Browser Test');
  await Promise.all([pa.waitForLoadState('domcontentloaded'), pa.click('#tombolSimpan')]);
  check('Tambah kategori berhasil', sql("SELECT COUNT(*) FROM kategori WHERE nama='Kategori Browser Test';") === '1');
  check('Kategori baru tampil di tabel', (await pa.textContent('body')).includes('Kategori Browser Test'));
  const katId = sql("SELECT id FROM kategori WHERE nama='Kategori Browser Test';");
  await pa.locator('button[data-mode="edit"][data-id="' + katId + '"]').click();
  await pa.fill('#namaKategori', 'Kategori Browser Edit');
  await Promise.all([pa.waitForLoadState('domcontentloaded'), pa.click('#tombolSimpan')]);
  check('Edit kategori berhasil', sql("SELECT nama FROM kategori WHERE id=" + katId + ";") === 'Kategori Browser Edit');
  await pa.locator('button[data-mode="hapus"][data-id="' + katId + '"]').click();
  await Promise.all([pa.waitForLoadState('domcontentloaded'), pa.click('#tombolSimpan')]);
  check('Hapus kategori berhasil', sql("SELECT COUNT(*) FROM kategori WHERE id=" + katId + ";") === '0');

  // CRUD Lokasi
  await pa.goto(BASE + '/dashboard/lokasi.php', { waitUntil: 'domcontentloaded' });
  await pa.click('#tambahData');
  await pa.fill('#namaLokasi', 'Lokasi Browser Test');
  await Promise.all([pa.waitForLoadState('domcontentloaded'), pa.click('#tombolSimpan')]);
  check('Tambah lokasi berhasil', sql("SELECT COUNT(*) FROM lokasi WHERE nama='Lokasi Browser Test';") === '1');
  const lokId = sql("SELECT id FROM lokasi WHERE nama='Lokasi Browser Test';");
  await pa.locator('button[data-mode="edit"][data-id="' + lokId + '"]').click();
  await pa.fill('#namaLokasi', 'Lokasi Browser Edit');
  await Promise.all([pa.waitForLoadState('domcontentloaded'), pa.click('#tombolSimpan')]);
  check('Edit lokasi berhasil', sql("SELECT nama FROM lokasi WHERE id=" + lokId + ";") === 'Lokasi Browser Edit');
  await pa.locator('button[data-mode="hapus"][data-id="' + lokId + '"]').click();
  await Promise.all([pa.waitForLoadState('domcontentloaded'), pa.click('#tombolSimpan')]);
  check('Hapus lokasi berhasil', sql("SELECT COUNT(*) FROM lokasi WHERE id=" + lokId + ";") === '0');
  await pa.screenshot({ path: path.join(SHOTS, '11-admin-kategori-desktop.png'), fullPage: false });

  // Import Excel: real xlsx
  const wb = XLSX.utils.book_new();
  const ws = XLSX.utils.aoa_to_sheet([['Nama'], ['Kategori Import Browser A'], ['Kategori Import Browser B'], [''], ['Kategori Import Browser A']]);
  XLSX.utils.book_append_sheet(wb, ws, 'Kategori');
  XLSX.writeFile(wb, path.join(FIX, 'kategori_import.xlsx'));
  const wbBad = XLSX.utils.book_new();
  XLSX.utils.book_append_sheet(wbBad, XLSX.utils.aoa_to_sheet([['Judul'], ['Bukan format']]), 'Sheet1');
  XLSX.writeFile(wbBad, path.join(FIX, 'invalid.xlsx'));
  fs.writeFileSync(path.join(FIX, 'bukan_excel.csv'), 'Nama\nCSV tidak didukung\n');

  await pa.goto(BASE + '/dashboard/import.php', { waitUntil: 'domcontentloaded' });
  await pa.waitForFunction(() => typeof window.XLSX !== 'undefined' || true);
  await pa.setInputFiles('#fileExcel', path.join(FIX, 'invalid.xlsx'));
  await pa.waitForFunction(() => document.getElementById('pesanUpload').textContent.length > 0, null, { timeout: 20000 }).catch(() => {});
  await pa.waitForTimeout(1500);
  const msgBad = await pa.textContent('#pesanUpload');
  check('Import file Excel tidak valid ditolak dengan pesan', msgBad.includes('Template harus memiliki satu kolom bernama Nama') || msgBad.includes('Preview tidak dapat ditampilkan'), msgBad);
  check('Tombol konfirmasi import dinonaktifkan untuk file tidak valid', await pa.locator('#konfirmasiImport').isDisabled());

  await pa.setInputFiles('#fileExcel', path.join(FIX, 'bukan_excel.csv'));
  await pa.waitForTimeout(500);
  check('Import file non-xlsx ditolak', (await pa.textContent('#pesanUpload')).includes('.xlsx'), await pa.textContent('#pesanUpload'));

  await pa.setInputFiles('#fileExcel', path.join(FIX, 'kategori_import.xlsx'));
  await pa.waitForSelector('#wadahTabel:not(.hidden)', { timeout: 20000 });
  check('Preview import menampilkan 3 baris data', (await pa.locator('#isiTabel tr').count()) === 3, 'rows=' + await pa.locator('#isiTabel tr').count());
  await pa.screenshot({ path: path.join(SHOTS, '12-admin-import-desktop.png'), fullPage: false });
  await pa.click('#konfirmasiImport');
  await pa.waitForFunction(() => /Import selesai/.test(document.getElementById('pesanUpload').textContent), null, { timeout: 15000 });
  const msgImport = await pa.textContent('#pesanUpload');
  check('Import Excel melaporkan hasil sesuai data', msgImport.includes('Berhasil: 2') && msgImport.includes('dilewati: 1'), msgImport);
  check('Data hasil import masuk ke database', sql("SELECT COUNT(*) FROM kategori WHERE nama IN ('Kategori Import Browser A','Kategori Import Browser B');") === '2');
  await pa.evaluate(() => sql => {}, null).catch(() => {});

  // Rekap: filter, counts, data, export Excel & PDF
  await pa.goto(BASE + '/dashboard/rekap.php', { waitUntil: 'domcontentloaded' });
  await pa.fill('#tanggalMulai', '2020-01-01');
  await pa.fill('#tanggalAkhir', '2030-12-31');
  await Promise.all([pa.waitForLoadState('domcontentloaded'), pa.click('form[method="GET"] button[type="submit"]')]);
  const rekapRows = await pa.locator('#tabelRekap tbody tr').count();
  const dbCount = parseInt(sql('SELECT COUNT(*) FROM laporan;'), 10);
  check('Filter periode rekap menampilkan jumlah baris sesuai database', rekapRows === dbCount, `ui=${rekapRows} db=${dbCount}`);
  check('Rekap menampilkan laporan hasil browser', (await pa.textContent('#tabelRekap')).includes(judulA2));
  await pa.screenshot({ path: path.join(SHOTS, '13-admin-rekap-desktop.png'), fullPage: false });

  // Filter periode kosong
  await pa.fill('#tanggalMulai', '2031-01-01');
  await pa.fill('#tanggalAkhir', '2031-12-31');
  await Promise.all([pa.waitForLoadState('domcontentloaded'), pa.click('form[method="GET"] button[type="submit"]')]);
  check('Filter periode tanpa data menampilkan pesan kosong', (await pa.textContent('#tabelRekap')).includes('Tidak ada laporan pada periode ini'));

  await pa.goto(BASE + '/dashboard/rekap.php?mulai=2020-01-01&akhir=2030-12-31', { waitUntil: 'domcontentloaded' });
  await pa.waitForFunction(() => typeof XLSX !== 'undefined' && window.jspdf && typeof window.jspdf.jsPDF === 'function', null, { timeout: 20000 }).catch(() => {});
  const [dlExcel] = await Promise.all([pa.waitForEvent('download', { timeout: 20000 }), pa.click('#btnExportExcel')]);
  const excelPath = path.join(OUT, dlExcel.suggestedFilename());
  await dlExcel.saveAs(excelPath);
  check('Export Excel menghasilkan file terunduh', fs.existsSync(excelPath) && fs.statSync(excelPath).size > 1000, dlExcel.suggestedFilename());
  let excelRows = [];
  try {
    const wbOut = XLSX.readFile(excelPath);
    const wsOut = wbOut.Sheets[wbOut.SheetNames[0]];
    excelRows = XLSX.utils.sheet_to_json(wsOut, { header: 1, defval: '' });
  } catch (e) { check('File Excel hasil export dapat dibuka', false, e.message); }
  check('File Excel hasil export dapat dibaca', excelRows.length >= 2, 'rows=' + excelRows.length);
  const headerRow = (excelRows[0] || []).join('|');
  check('Header Excel sesuai tabel rekap', headerRow.includes('Judul Laporan') && headerRow.includes('Pelapor'), headerRow);
  const isiExcel = JSON.stringify(excelRows);
  check('Isi Excel memuat data laporan aktual', isiExcel.includes(judulA2) && isiExcel.includes('Pelapor Browser Update'));
  check('Jumlah baris Excel sesuai data rekap', excelRows.length === rekapRows + 1, `excel=${excelRows.length} table=${rekapRows}`);

  const [dlPdf] = await Promise.all([pa.waitForEvent('download', { timeout: 30000 }), pa.click('#btnExportPDF')]);
  const pdfPath = path.join(OUT, dlPdf.suggestedFilename());
  await dlPdf.saveAs(pdfPath);
  const pdfBuf = fs.readFileSync(pdfPath);
  check('Export PDF menghasilkan file terunduh', fs.existsSync(pdfPath) && pdfBuf.length > 1000, 'size=' + pdfBuf.length);
  check('File PDF memiliki header %PDF', pdfBuf.slice(0, 5).toString() === '%PDF-', pdfBuf.slice(0, 8).toString());
  check('File PDF memiliki penanda akhir %%EOF', pdfBuf.slice(-20).toString().includes('%%EOF'));

  // Admin profile + password change + logout/login
  await pa.goto(BASE + '/dashboard/profil.php', { waitUntil: 'domcontentloaded' });
  await pa.fill('#nama', 'Admin Browser Update');
  await Promise.all([pa.waitForLoadState('domcontentloaded'), pa.locator('form input[name="aksi"][value="update_profil"]').locator('xpath=ancestor::form').locator('button[type="submit"]').click()]);
  check('Perubahan nama admin berhasil', sql("SELECT nama FROM users WHERE email='admin@kampus.test';") === 'Admin Browser Update');
  await pa.fill('#password_lama', 'admin123');
  await pa.fill('#password_baru', 'AdminBrowser456');
  await pa.fill('#konfirmasi_password', 'AdminBrowser456');
  await Promise.all([pa.waitForLoadState('domcontentloaded'), pa.locator('form input[name="aksi"][value="ganti_password"]').locator('xpath=ancestor::form').locator('button[type="submit"]').click()]);
  check('Perubahan password admin berhasil', (await pa.textContent('body')).includes('Password berhasil diganti'));
  await pa.goto(BASE + '/dashboard/dashboard.php', { waitUntil: 'domcontentloaded' });
  await logout(pa);
  check('Logout admin berhasil', pa.url().includes('auth/login.php'));
  await login(pa, 'admin@kampus.test', 'AdminBrowser456');
  check('Login admin dengan password baru berhasil', pa.url().includes('dashboard/dashboard.php'));

  await ctxA.close();
  await browser.close();

  // ===== Summary =====
  console.log('----------------------------------------');
  console.log(`TOTAL PASS=${pass} FAIL=${fail}`);
  if (failures.length) console.log('FAILURES:\n' + failures.map(f => ' - ' + f).join('\n'));
  console.log('EXPECTED_DENIALS=' + expected.length);
  console.log('UNEXPECTED_ERRORS=' + errors.length);
  if (errors.length) console.log(errors.slice(0, 50).join('\n'));
  process.exit(fail > 0 || errors.length > 0 ? 1 : 0);
})().catch(e => { console.error('FATAL', e); console.log(`TOTAL PASS=${pass} FAIL=${fail}`); process.exit(2); });

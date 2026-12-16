<?php
require "../init.php";

wajibLogin();

$u     = userLogin();
$admin = isAdmin();

// ============================================================
// 1. Validasi ID laporan
// ============================================================
$idInput = $_POST["id"] ?? $_GET["id"] ?? null;

$id = filter_var(
    is_string($idInput) || is_int($idInput) ? $idInput : null,
    FILTER_VALIDATE_INT,
    ["options" => ["min_range" => 1]]
);

if ($id === false || $id === null) {
    setFlash("error", "ID laporan tidak valid.");
    redirect("laporan.php");
}

$statusBoleh = ["dilaporkan", "diproses", "selesai"];

// ============================================================
// 2. Ambil laporan + validasi hak akses
// ============================================================
function ambilDetailLaporan(PDO $pdo, int $id): ?array
{
    $stmt = $pdo->prepare(
        "SELECT l.*,
                u.nama  AS pelapor,
                u.email AS email_pelapor,
                k.nama  AS kategori,
                lo.nama AS lokasi
           FROM laporan l
           JOIN users    u  ON u.id  = l.user_id
           JOIN kategori k  ON k.id  = l.kategori_id
           JOIN lokasi   lo ON lo.id = l.lokasi_id
          WHERE l.id = :id
          LIMIT 1"
    );
    $stmt->execute(["id" => $id]);
    $row = $stmt->fetch(PDO::FETCH_ASSOC);

    return $row ?: null;
}

$laporan = ambilDetailLaporan($pdo, $id);

if (!$laporan) {
    http_response_code(404);
    $judul = "Laporan tidak ditemukan";
    require "../header.php";
    ?>
    <section class="rounded-xl border border-black/10 bg-white p-8 text-center">
      <span class="mx-auto flex h-12 w-12 items-center justify-center rounded-full bg-slate-100 text-slate-500">
        <i data-lucide="file-x" class="h-6 w-6"></i>
      </span>
      <h2 class="mt-4 text-xl font-bold">Laporan tidak ditemukan</h2>
      <p class="mt-1 text-sm text-slate-600">Laporan dengan ID tersebut tidak tersedia atau sudah dihapus.</p>
      <a href="laporan.php" class="mt-5 inline-flex items-center gap-2 rounded-md bg-red-600 px-4 py-2.5 text-sm font-semibold text-white hover:bg-red-700">
        <i data-lucide="arrow-left" class="h-4 w-4"></i> Kembali ke daftar laporan
      </a>
    </section>
    <?php
    require "../footer.php";
    exit;
}

// Pelapor hanya boleh melihat laporannya sendiri.
if (!$admin && (int) $laporan["user_id"] !== (int) $u["id"]) {
    setFlash("error", "Kamu tidak memiliki akses ke laporan ini.");
    redirect("laporan.php");
}

$error   = "";
$sukses  = "";
$fotoBaru = null;

// ============================================================
// 3. Pengelolaan status (khusus admin)
// ============================================================
if ($_SERVER["REQUEST_METHOD"] === "POST") {
    csrfCek();

    if (!$admin) {
        setFlash("error", "Hanya admin yang boleh mengubah status laporan.");
        redirect("detail.php?id=" . $id);
    }

    $statusBaru  = (string) ($_POST["status"] ?? "");
    $catatanBaru = trim((string) ($_POST["catatan_admin"] ?? ""));

    if (!in_array($statusBaru, $statusBoleh, true)) {
        $error = "Status laporan tidak valid.";
    } elseif (mb_strlen($catatanBaru) > 1000) {
        $error = "Catatan penanganan maksimal 1000 karakter.";
    }

    // Upload foto hasil perbaikan (opsional).
    if ($error === "") {
        $file = $_FILES["foto_selesai"] ?? ["error" => UPLOAD_ERR_NO_FILE];

        [$uploadOk, $hasilUpload] = uploadFoto($file, "selesai");

        if (!$uploadOk) {
            $error = $hasilUpload;
        } else {
            $fotoBaru = $hasilUpload;   // null kalau tidak ada file
        }
    }

    if ($error === "") {
        $statusLama  = $laporan["status"];
        $catatanLama = (string) ($laporan["catatan_admin"] ?? "");
        $fotoSelesai = $fotoBaru ?? $laporan["foto_selesai"];

        try {
            $pdo->beginTransaction();

            $update = $pdo->prepare(
                "UPDATE laporan
                    SET status       = :status,
                        catatan_admin = :catatan,
                        foto_selesai  = :foto
                  WHERE id = :id"
            );

            $update->execute([
                "status"  => $statusBaru,
                "catatan" => $catatanBaru !== "" ? $catatanBaru : null,
                "foto"    => $fotoSelesai,
                "id"      => $id,
            ]);

            // Catat riwayat bila status berubah atau ada catatan baru.
            if ($statusBaru !== $statusLama || $catatanBaru !== "" || $fotoBaru !== null) {
                $riwayat = $pdo->prepare(
                    "INSERT INTO riwayat_status (laporan_id, status, catatan, user_id)
                     VALUES (:laporan_id, :status, :catatan, :user_id)"
                );

                $riwayat->execute([
                    "laporan_id" => $id,
                    "status"     => $statusBaru,
                    "catatan"    => $catatanBaru !== ""
                        ? $catatanBaru
                        : "Status diubah menjadi " . ucfirst($statusBaru) . ".",
                    "user_id"    => (int) $u["id"],
                ]);
            }

            $pdo->commit();

            // Hapus foto penyelesaian lama setelah update berhasil.
            if (
                $fotoBaru !== null &&
                !empty($laporan["foto_selesai"]) &&
                $laporan["foto_selesai"] !== $fotoBaru
            ) {
                hapusFoto($laporan["foto_selesai"]);
            }

            setFlash("success", "Status laporan berhasil diperbarui.");
            redirect("detail.php?id=" . $id);

        } catch (Throwable $e) {
            if ($pdo->inTransaction()) {
                $pdo->rollBack();
            }

            if ($fotoBaru !== null) {
                hapusFoto($fotoBaru);
            }

            error_log("Update status laporan gagal: " . $e->getMessage());
            $error = "Status laporan gagal disimpan. Silakan coba lagi.";
        }
    } elseif ($fotoBaru !== null) {
        hapusFoto($fotoBaru);
    }

    // Muat ulang data setelah percobaan POST.
    $laporan = ambilDetailLaporan($pdo, $id) ?? $laporan;
}

// ============================================================
// 4. Riwayat status (kronologis)
// ============================================================
$riwayat = $pdo->prepare(
    "SELECT r.status, r.catatan, r.created_at, u.nama AS oleh
       FROM riwayat_status r
       LEFT JOIN users u ON u.id = r.user_id
      WHERE r.laporan_id = :id
   ORDER BY r.created_at ASC, r.id ASC"
);
$riwayat->execute(["id" => $id]);
$riwayat = $riwayat->fetchAll(PDO::FETCH_ASSOC);

$judul     = "Detail Laporan";
$jejak     = [["Laporan", "laporan.php"], ["Detail", null]];
$jsHalaman = [];

require "../header.php";

$inp = "w-full rounded-md border border-black/20 bg-white px-3 py-2.5 text-sm focus:border-red-600 focus:outline-none focus:ring-2 focus:ring-red-600/30";
?>

<!-- ===== Judul halaman ===== -->
<div class="mb-6 flex flex-wrap items-end justify-between gap-3">
  <div>
    <nav aria-label="Breadcrumb" class="mb-3 text-sm text-slate-500">
      <a href="<?= e(BASE_URL) ?>dashboard/laporan.php" class="hover:text-red-700">Laporan</a>
      <span class="mx-2">›</span>
      <span class="font-semibold text-slate-800">Detail #<?= (int) $laporan["id"] ?></span>
    </nav>
    <h2 class="text-2xl font-bold tracking-tight"><?= e($laporan["judul"]) ?></h2>
    <p class="mt-1 text-sm text-slate-500">
      Laporan #<?= (int) $laporan["id"] ?> · <?= e($laporan["kategori"]) ?> · <?= e($laporan["lokasi"]) ?>
    </p>
  </div>

  <a href="laporan.php" class="inline-flex items-center gap-2 rounded-md border border-black/20 bg-white px-4 py-2 text-sm font-semibold hover:bg-slate-100">
    <i data-lucide="arrow-left" class="h-4 w-4"></i> Kembali
  </a>
</div>

<?php if ($error !== ""): ?>
  <div role="alert" class="mb-5 flex items-start gap-2 rounded-md border border-red-600/30 bg-red-600/10 px-4 py-3 text-sm text-red-700">
    <i data-lucide="circle-alert" class="mt-0.5 h-4 w-4 shrink-0"></i>
    <span><?= e($error) ?></span>
  </div>
<?php endif; ?>

<div class="grid grid-cols-1 items-start gap-6 lg:grid-cols-[minmax(0,1fr)_340px]">

  <!-- ===== Kolom utama ===== -->
  <div class="space-y-6">

    <section class="rounded-xl border border-black/10 bg-white p-5 sm:p-6">
      <div class="flex flex-wrap items-center gap-3">
        <?= badgeStatus($laporan["status"]) ?>
        <?= badgePrioritas($laporan["prioritas"]) ?>
        <span class="text-sm text-slate-500">Dilaporkan <?= e(tglIndo($laporan["created_at"])) ?></span>
      </div>

      <dl class="mt-5 grid grid-cols-1 gap-5 sm:grid-cols-2">
        <div>
          <dt class="text-xs font-semibold uppercase tracking-wide text-slate-500">Pelapor</dt>
          <dd class="mt-1 text-sm font-medium"><?= e($laporan["pelapor"]) ?></dd>
        </div>
        <div>
          <dt class="text-xs font-semibold uppercase tracking-wide text-slate-500">Tanggal laporan</dt>
          <dd class="mt-1 text-sm font-medium"><?= e(tglIndo($laporan["created_at"])) ?></dd>
        </div>
        <div>
          <dt class="text-xs font-semibold uppercase tracking-wide text-slate-500">Kategori</dt>
          <dd class="mt-1 text-sm font-medium"><?= e($laporan["kategori"]) ?></dd>
        </div>
        <div>
          <dt class="text-xs font-semibold uppercase tracking-wide text-slate-500">Lokasi</dt>
          <dd class="mt-1 text-sm font-medium"><?= e($laporan["lokasi"]) ?></dd>
        </div>
      </dl>

      <div class="mt-5 border-t border-black/5 pt-5">
        <h3 class="text-sm font-semibold">Deskripsi</h3>
        <p class="mt-2 whitespace-pre-line text-sm leading-relaxed text-slate-700"><?= e($laporan["deskripsi"]) ?></p>
      </div>

      <div class="mt-5 border-t border-black/5 pt-5">
        <h3 class="text-sm font-semibold">Catatan administrator</h3>
        <p class="mt-2 whitespace-pre-line text-sm leading-relaxed text-slate-700">
          <?= $laporan["catatan_admin"] ? e($laporan["catatan_admin"]) : "Belum ada catatan penanganan." ?>
        </p>
      </div>
    </section>

    <!-- ===== Foto ===== -->
    <section class="rounded-xl border border-black/10 bg-white p-5 sm:p-6">
      <h3 class="font-semibold">Foto</h3>
      <div class="mt-4 grid grid-cols-1 gap-5 sm:grid-cols-2">
        <div>
          <p class="mb-2 text-xs font-semibold uppercase tracking-wide text-slate-500">Foto laporan</p>
          <?php if (!empty($laporan["foto"])): ?>
            <a href="<?= e(urlFotoLaporan((int) $laporan["id"], "foto", $laporan["foto"])) ?>" target="_blank" rel="noopener" class="block overflow-hidden rounded-lg border border-black/10">
              <img src="<?= e(urlFotoLaporan((int) $laporan["id"], "foto", $laporan["foto"])) ?>" alt="Foto laporan <?= e($laporan["judul"]) ?>" class="h-48 w-full object-cover">
            </a>
          <?php else: ?>
            <p class="rounded-lg border border-dashed border-black/15 p-6 text-center text-sm text-slate-500">Tidak ada foto laporan.</p>
          <?php endif; ?>
        </div>

        <div>
          <p class="mb-2 text-xs font-semibold uppercase tracking-wide text-slate-500">Foto hasil perbaikan</p>
          <?php if (!empty($laporan["foto_selesai"])): ?>
            <a href="<?= e(urlFotoLaporan((int) $laporan["id"], "selesai", $laporan["foto_selesai"])) ?>" target="_blank" rel="noopener" class="block overflow-hidden rounded-lg border border-black/10">
              <img src="<?= e(urlFotoLaporan((int) $laporan["id"], "selesai", $laporan["foto_selesai"])) ?>" alt="Foto hasil perbaikan <?= e($laporan["judul"]) ?>" class="h-48 w-full object-cover">
            </a>
          <?php else: ?>
            <p class="rounded-lg border border-dashed border-black/15 p-6 text-center text-sm text-slate-500">Belum ada foto hasil perbaikan.</p>
          <?php endif; ?>
        </div>
      </div>
    </section>

    <!-- ===== Timeline status ===== -->
    <section class="rounded-xl border border-black/10 bg-white p-5 sm:p-6">
      <h3 class="font-semibold">Riwayat Status</h3>
      <p class="mt-1 text-sm text-slate-500">Perjalanan laporan sejak dibuat hingga selesai.</p>

      <?php if (empty($riwayat)): ?>
        <p class="mt-4 rounded-md bg-slate-50 p-3 text-sm text-slate-500">Belum ada riwayat status.</p>
      <?php else: ?>
        <ol class="relative mt-5 space-y-6 border-l border-slate-200 pl-5">
          <?php foreach ($riwayat as $r): ?>
          <li class="relative">
            <span class="absolute -left-[25px] top-1 h-3 w-3 rounded-full border-2 border-white <?= $r["status"] === "selesai" ? "bg-emerald-500" : ($r["status"] === "diproses" ? "bg-sky-500" : "bg-amber-500") ?>"></span>
            <p class="text-sm font-semibold"><?= e(ucfirst($r["status"])) ?></p>
            <time class="mt-1 block text-xs text-slate-500"><?= e(date("d M Y, H:i", strtotime($r["created_at"]))) ?> WITA</time>
            <?php if (!empty($r["catatan"])): ?>
              <p class="mt-2 whitespace-pre-line text-sm leading-6 text-slate-600"><?= e($r["catatan"]) ?></p>
            <?php endif; ?>
            <?php if (!empty($r["oleh"])): ?>
              <p class="mt-1 text-xs text-slate-400">Oleh <?= e($r["oleh"]) ?></p>
            <?php endif; ?>
          </li>
          <?php endforeach; ?>
        </ol>
      <?php endif; ?>
    </section>
  </div>

  <!-- ===== Sidebar: penanganan admin ===== -->
  <div class="space-y-6">
    <?php if ($admin): ?>
    <section class="rounded-xl border border-black/10 bg-white p-5">
      <h3 class="font-semibold">Penanganan Laporan</h3>
      <p class="mt-1 text-sm text-slate-500">Ubah status, beri catatan, dan unggah foto hasil perbaikan.</p>

      <form method="post" action="detail.php?id=<?= (int) $laporan["id"] ?>" enctype="multipart/form-data" class="mt-4 space-y-4">
        <?= csrfField() ?>
        <input type="hidden" name="id" value="<?= (int) $laporan["id"] ?>">

        <div>
          <label for="status" class="mb-1.5 block text-sm font-semibold">Status laporan</label>
          <select id="status" name="status" required class="<?= $inp ?>">
            <?php foreach ($statusBoleh as $s): ?>
              <option value="<?= e($s) ?>" <?= $laporan["status"] === $s ? "selected" : "" ?>><?= e(ucfirst($s)) ?></option>
            <?php endforeach; ?>
          </select>
        </div>

        <div>
          <label for="catatan_admin" class="mb-1.5 block text-sm font-semibold">Catatan penanganan</label>
          <textarea id="catatan_admin" name="catatan_admin" rows="4" maxlength="1000" placeholder="Contoh: Teknisi sudah mengecek dan komponen diganti." class="<?= $inp ?>"><?= e($laporan["catatan_admin"] ?? "") ?></textarea>
        </div>

        <div>
          <label for="foto_selesai" class="mb-1.5 block text-sm font-semibold">Foto hasil perbaikan</label>
          <input type="file" id="foto_selesai" name="foto_selesai" accept=".jpg,.jpeg,.png,.webp" class="block w-full text-sm text-slate-600">
          <p class="mt-1.5 text-xs text-slate-500">JPG, PNG, atau WebP. Maksimal 2 MB. Kosongkan bila tidak diganti.</p>
        </div>

        <button type="submit" class="inline-flex w-full items-center justify-center gap-2 rounded-md bg-red-600 px-4 py-2.5 text-sm font-semibold text-white hover:bg-red-700">
          <i data-lucide="save" class="h-4 w-4"></i> Simpan Status
        </button>
      </form>
    </section>
    <?php endif; ?>

    <section class="rounded-xl border border-black/10 bg-white p-5">
      <h3 class="font-semibold">Informasi Laporan</h3>
      <dl class="mt-4 space-y-3 text-sm">
        <div class="flex justify-between gap-3"><dt class="text-slate-500">ID</dt><dd class="font-semibold tabular-nums">#<?= (int) $laporan["id"] ?></dd></div>
        <div class="flex justify-between gap-3"><dt class="text-slate-500">Prioritas</dt><dd><?= badgePrioritas($laporan["prioritas"]) ?></dd></div>
        <div class="flex justify-between gap-3"><dt class="text-slate-500">Status</dt><dd><?= badgeStatus($laporan["status"]) ?></dd></div>
        <div class="flex justify-between gap-3"><dt class="text-slate-500">Dibuat</dt><dd class="text-right"><?= e(date("d M Y, H:i", strtotime($laporan["created_at"]))) ?></dd></div>
        <div class="flex justify-between gap-3"><dt class="text-slate-500">Diperbarui</dt><dd class="text-right"><?= e(date("d M Y, H:i", strtotime($laporan["updated_at"]))) ?></dd></div>
      </dl>
    </section>
  </div>
</div>

<?php require "../footer.php"; ?>

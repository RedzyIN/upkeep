<?php
// Uji perilaku input password pada tools/input.php (REV-011).

require __DIR__ . "/../tools/input.php";

$pass = 0;
$fail = 0;

function ok(string $nama): void
{
    global $pass;
    $pass++;
    echo "PASS | $nama" . PHP_EOL;
}

function bad(string $nama, string $detail): void
{
    global $fail;
    $fail++;
    echo "FAIL | $nama | $detail" . PHP_EOL;
}

// 1. Automated testing via pipa (non-interaktif) memakai input terbuka.
$dipanggil = [];
$hasil = bacaInput(
    "Password: ",
    true,
    false,
    function (string $label) use (&$dipanggil): string {
        $dipanggil[] = "terbuka";
        return "RahasiaPipa";
    },
    function (string $label) use (&$dipanggil): string {
        $dipanggil[] = "tersembunyi";
        return "salah";
    }
);
if ($hasil === "RahasiaPipa" && $dipanggil === ["terbuka"]) {
    ok("Input pipa non-interaktif tetap kompatibel untuk automated testing");
} else {
    bad("Input pipa non-interaktif tetap kompatibel untuk automated testing", "hasil=$hasil panggilan=" . implode(",", $dipanggil));
}

// 2. Windows interaktif memilih pembaca tersembunyi Windows.
$panggilan = [];
$pembaca = pembacaTersembunyi(
    "Windows",
    function (string $label) use (&$panggilan): string {
        $panggilan[] = "windows";
        return "RahasiaWin";
    },
    function (string $label) use (&$panggilan): string {
        $panggilan[] = "unix";
        return "salah";
    }
);
$hasil = bacaInput(
    "Password: ",
    true,
    true,
    function (string $label) use (&$panggilan): string {
        $panggilan[] = "terbuka";
        return "terlihat";
    },
    $pembaca
);
if ($hasil === "RahasiaWin" && $panggilan === ["windows"]) {
    ok("Windows interaktif memakai pembaca password tersembunyi");
} else {
    bad("Windows interaktif memakai pembaca password tersembunyi", "hasil=$hasil panggilan=" . implode(",", $panggilan));
}

// 3. POSIX interaktif memilih pembaca tersembunyi Unix.
$panggilan = [];
$pembaca = pembacaTersembunyi(
    "Linux",
    function (string $label) use (&$panggilan): string {
        $panggilan[] = "windows";
        return "salah";
    },
    function (string $label) use (&$panggilan): string {
        $panggilan[] = "unix";
        return "RahasiaUnix";
    }
);
$hasil = bacaInput(
    "Password: ",
    true,
    true,
    function (string $label) use (&$panggilan): string {
        $panggilan[] = "terbuka";
        return "terlihat";
    },
    $pembaca
);
if ($hasil === "RahasiaUnix" && $panggilan === ["unix"]) {
    ok("POSIX interaktif memakai pembaca password tersembunyi");
} else {
    bad("POSIX interaktif memakai pembaca password tersembunyi", "hasil=$hasil panggilan=" . implode(",", $panggilan));
}

// 4. Jika penyembunyian tidak tersedia, proses berhenti dan tidak meminta password terlihat.
$dipanggilTerbuka = false;
$gagalAman = false;
try {
    bacaInput(
        "Password: ",
        true,
        true,
        function (string $label) use (&$dipanggilTerbuka): string {
            $dipanggilTerbuka = true;
            return "tidak boleh";
        },
        null
    );
} catch (RuntimeException $e) {
    $gagalAman = strpos($e->getMessage(), "tidak tersedia") !== false && strpos($e->getMessage(), "dihentikan") !== false;
}
if ($gagalAman && !$dipanggilTerbuka) {
    ok("Penyembunyian tidak tersedia menghentikan proses tanpa input terlihat");
} else {
    bad("Penyembunyian tidak tersedia menghentikan proses tanpa input terlihat", "gagalAman=" . ($gagalAman ? "ya" : "tidak") . " terbuka=" . ($dipanggilTerbuka ? "ya" : "tidak"));
}

// 5. Input non-password tetap terbuka walau interaktif.
$dipanggil = [];
$hasil = bacaInput(
    "Nama: ",
    false,
    true,
    function (string $label) use (&$dipanggil): string {
        $dipanggil[] = "terbuka";
        return "Nama Uji";
    },
    null
);
if ($hasil === "Nama Uji" && $dipanggil === ["terbuka"]) {
    ok("Input non-password tetap memakai input terbuka");
} else {
    bad("Input non-password tetap memakai input terbuka", "hasil=$hasil");
}

echo "----------------------------------------" . PHP_EOL;
echo "TOTAL PASS=$pass FAIL=$fail SKIPPED=0" . PHP_EOL;
exit($fail > 0 ? 1 : 0);

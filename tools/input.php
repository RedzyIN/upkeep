<?php
// Helper input CLI. Dipisah agar perilaku keamanan input password dapat diuji.

function bacaInput(string $label, bool $rahasia, bool $interaktif, callable $bacaTerbuka, ?callable $bacaTersembunyi): string
{
    if (!$rahasia || !$interaktif) {
        return $bacaTerbuka($label);
    }

    if ($bacaTersembunyi === null) {
        throw new RuntimeException(
            "Input password tersembunyi tidak tersedia di terminal ini. Proses dihentikan demi keamanan. " .
            "Gunakan input pipa (stdin) untuk automated testing, atau jalankan di terminal yang mendukung penyembunyian password."
        );
    }

    return $bacaTersembunyi($label);
}

function pembacaTersembunyi(string $osFamily, callable $windows, callable $unix): callable
{
    return $osFamily === "Windows" ? $windows : $unix;
}

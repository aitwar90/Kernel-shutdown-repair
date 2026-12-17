
#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# 0. ŚCIEŻKI I ŚRODOWISKO
# ============================================================

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"

SRC_DIR="/mnt/Dane/WłasneJądroLinuksa/linux-custom"
PATCH_FILE="$SCRIPT_DIR/custom_amdgpu_fixes.patch"

CONFIG_FILE=".config"

die() {
    printf '\nBŁĄD: %s\n' "$*" >&2
    exit 1
}

require_y() {
    local symbol="$1"

    if ! grep -qx "${symbol}=y" "$CONFIG_FILE"; then
        die "Nie udało się aktywować ${symbol}!"
    fi
}

require_value() {
    local symbol="$1"
    local value="$2"

    if ! grep -qx "${symbol}=${value}" "$CONFIG_FILE"; then
        die "Nieprawidłowa wartość ${symbol}, oczekiwano ${value}!"
    fi
}

command -v git >/dev/null || die "Brak Git!"
command -v make >/dev/null || die "Brak Make!"
command -v nproc >/dev/null || die "Brak nproc!"

[[ -d "$SRC_DIR/.git" ]] || die "Nie znaleziono repozytorium: $SRC_DIR"
[[ -f "$SRC_DIR/.config" ]] || die "Brak istniejącego .config!"
[[ -f "$PATCH_FILE" ]] || die "Brak poprawki AM5: $PATCH_FILE"

cd "$SRC_DIR"

# ============================================================
# 1. AKTUALIZACJA REPOZYTORIUM
# ============================================================

echo "=== 1. Aktualizacja bazy tagów Git ==="

# Przywrócenie czystego drzewa źródłowego.
# Usuwa również lokalną, poprzednio nałożoną łatę.

git reset --hard HEAD
git clean -fd
# Pobieramy aktualne tagi, bez integrowania gałęzi.

git fetch --tags origin

echo ""
echo "=== Pobieranie dostępnych stabilnych wersji 7.x ==="

mapfile -t TAGS < <(
    git tag --list 'v7.*' |
    grep -E '^v7\.[0-9]+(\.[0-9]+)?$' |
    sort -V |
    tail -n 15
)

if [[ ${#TAGS[@]} -eq 0 ]]; then
    die "Nie znaleziono stabilnych tagów v7.x!"
fi

echo ""
echo "Dostępne wersje jąder:"

for i in "${!TAGS[@]}"; do
    printf " [%2d] %s\n" "$((i+1))" "${TAGS[$i]}"
done

echo ""

if ! read -r -p "Wybierz numer wersji [1-${#TAGS[@]}]: " CHOICE; then
    die "Nie podano numeru wersji!"
fi

if ! [[ "$CHOICE" =~ ^[0-9]+$ ]] ||
   (( CHOICE < 1 || CHOICE > ${#TAGS[@]} )); then
    die "Nieprawidłowy wybór!"
fi

TAG_VER="${TAGS[$((CHOICE-1))]}"

echo ""
echo "Wybrano wersję: $TAG_VER"

echo "=== Przełączanie drzewa kodu ==="

git checkout --detach "$TAG_VER"

# ============================================================
# 2. CZYSZCZENIE POPRZEDNIEJ KOMPILACJI
# ============================================================

echo ""
echo "=== 2. Czyszczenie poprzednich artefaktów ==="

# make clean zachowuje .config.
# Nie używamy mrproper, ponieważ usunąłby konfigurację.

make clean

# ============================================================
# 3. POPRAWKA AM5 / AMDGPU
# ============================================================

echo ""
echo "=== 3. Nakładanie poprawki AM5 ==="

if ! git apply --check -p1 "$PATCH_FILE"; then
    die "Poprawka AM5 nie pasuje do wersji $TAG_VER!"
fi

git apply -p1 "$PATCH_FILE"

echo "Poprawka AM5 została pomyślnie nałożona."

# Kontrola poprawności patcha.

git diff --check

# ============================================================
# 4. ARCHITEKTURA PROCESORA
# ============================================================

echo ""
echo "=== 4. Optymalizacja AMD Ryzen 9 7900X ==="

# Natywne optymalizacje kompilatora.
# GCC wykorzystuje -march=native, rozpoznając Zen 4.

./scripts/config --file "$CONFIG_FILE" \
    --enable CONFIG_X86_NATIVE_CPU

# ============================================================
# 5. PREEMPCJA
# ============================================================

echo ""
echo "=== 5. Pełna preempcja ==="

# Wyłączamy dynamiczny wybór modelu podczas startu.
# Chcemy statyczny model PREEMPT.

./scripts/config --file "$CONFIG_FILE" \
    --disable CONFIG_PREEMPT_DYNAMIC

./scripts/config --file "$CONFIG_FILE" \
    --enable CONFIG_PREEMPT

# PREEMPT_BUILD jest wybierane automatycznie przez Kconfig.

# ============================================================
# 6. ZEGAR SYSTEMOWY
# ============================================================

echo ""
echo "=== 6. HZ = 250 ==="

# Wyzerowanie pozostałych wariantów.

for hz in 100 300 500 1000; do
    ./scripts/config --file "$CONFIG_FILE" \
        --disable "CONFIG_HZ_${hz}"
done

./scripts/config --file "$CONFIG_FILE" \
    --enable CONFIG_HZ_250

# CONFIG_HZ zostanie ustawione przez Kconfig.

# ============================================================
# 7. MULTI-GEN LRU
# ============================================================

echo ""
echo "=== 7. Multi-Gen LRU ==="

./scripts/config --file "$CONFIG_FILE" \
    --enable CONFIG_LRU_GEN

./scripts/config --file "$CONFIG_FILE" \
    --enable CONFIG_LRU_GEN_ENABLED

# CONFIG_LRU_GEN_WALKS_MMU jest automatycznie
# wybierane na podstawie możliwości architektury.

# ============================================================
# 8. KLUCZE SZYFRUJĄCE
# ============================================================

echo ""
echo "=== 8. Konfiguracja kluczy certyfikatów ==="

# Są to symbole typu string, nie bool.

./scripts/config --file "$CONFIG_FILE" \
    --set-str CONFIG_SYSTEM_TRUSTED_KEYS ""

./scripts/config --file "$CONFIG_FILE" \
    --set-str CONFIG_SYSTEM_REVOCATION_KEYS ""

# ============================================================
# 9. INFORMACJE DEBUGOWANIA
# ============================================================

echo ""
echo "=== 9. Wyłączenie informacji debugowania ==="

# Wyłączenie wszystkich wariantów DWARF.

./scripts/config --file "$CONFIG_FILE" \
    --disable CONFIG_DEBUG_INFO_DWARF_TOOLCHAIN_DEFAULT

./scripts/config --file "$CONFIG_FILE" \
    --disable CONFIG_DEBUG_INFO_DWARF4

./scripts/config --file "$CONFIG_FILE" \
    --disable CONFIG_DEBUG_INFO_DWARF5

# Wybór braku informacji debugowania.

./scripts/config --file "$CONFIG_FILE" \
    --enable CONFIG_DEBUG_INFO_NONE

# ============================================================
# 10. OBSŁUGA SYSCTL
# ============================================================

echo ""
echo "=== 10. Obsługa SYSCTL (/proc/sys) ==="

./scripts/config --file "$CONFIG_FILE" \
    --enable CONFIG_SYSCTL


# ============================================================
# 11. AKTUALIZACJA KCONFIG
# ============================================================

echo ""
echo "=== 10. Aktualizacja konfiguracji ==="

make olddefconfig

# ============================================================
# 12. KONTROLA KONFIGURACJI
# ============================================================

echo ""
echo "=== 12. Weryfikacja ustawień ==="

require_y CONFIG_X86_NATIVE_CPU
require_y CONFIG_PREEMPT
require_y CONFIG_HZ_250
require_y CONFIG_LRU_GEN
require_y CONFIG_LRU_GEN_ENABLED
require_y CONFIG_SYSCTL

require_value CONFIG_HZ 250

# Nie chcemy przypadkowego generowania informacji debugowania.

if grep -qx 'CONFIG_DEBUG_INFO=y' "$CONFIG_FILE"; then
    die "Informacje debugowania nadal są włączone!"
fi

echo ""
echo "Aktywne ustawienia:"

grep -E '^(CONFIG_(SYSCTL|X86_NATIVE_CPU|PREEMPT|PREEMPT_BUILD|HZ_250|HZ=|LRU_GEN|LRU_GEN_ENABLED|LRU_GEN_WALKS_MMU|DEBUG_INFO_NONE|SYSTEM_TRUSTED_KEYS|SYSTEM_REVOCATION_KEYS)=|# CONFIG_PREEMPT_DYNAMIC is not set)' "$CONFIG_FILE" || true

echo ""
echo "Kontrola konfiguracji zakończona pomyślnie."

# ============================================================
# 13. KOMPILACJA I PAKIETOWANIE
# ============================================================

echo ""
echo "=== 13. Kompilacja kernela ==="

echo "Wersja:       $TAG_VER"
echo "Procesory:    $(nproc)"
echo "Architektura: AMD Zen 4"
echo "Preempcja:    FULL"
echo "HZ:           250"
echo "MGLRU:        ON"
echo "AM5 patch:    ON"

INSTALL_MOD_STRIP=1 make -j"$(nproc)" \
    bindeb-pkg \
    LOCALVERSION=-dirty

# ============================================================
# 14. KONIEC
# ============================================================

echo ""
echo "============================================================"
echo "              KOMPILACJA ZAKOŃCZONA!"
echo "============================================================"

echo "Kernel: $TAG_VER"
echo "Pakiety: $SRC_DIR/.."
echo ""

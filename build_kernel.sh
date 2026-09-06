#!/bin/bash
set -e

PATCH_FILE="../Poprawka/custom_amdgpu_fixes.patch"
SRC_DIR="/media/aitwarcl/dc0165d8-498a-4c1c-9603-929ea062afc62/WłasneJądroLinuksa/linux-custom"

cd "$SRC_DIR"

echo "=== 1. Aktualizacja bazy tagów Git ==="
git reset --hard HEAD
git clean -fd
git fetch --tags origin
# Czy nie powinno być tu pull?

echo "=== Pobieranie dostępnych wersji z serii 7.x ==="
# Wyciągamy ostatnie 15 stabilnych wydań v7.* (omijając rc/beta)
mapfile -t TAGS < <(git tag -l 'v7.*' | grep -v -E '(rc|beta|alpha)' | sort -V | tail -n 15)

if [ ${#TAGS[@]} -eq 0 ]; then
    echo "BŁĄD: Nie znaleziono pasujących tagów v7.* w repozytorium!"
    exit 1
fi

echo "Dostępne wersje jąder:"
for i in "${!TAGS[@]}"; do
    printf " [%2d] %s\n" "$((i+1))" "${TAGS[$i]}"
done

echo ""
read -p "Wybierz numer wersji do skompilowania [1-${#TAGS[@]}]: " CHOICE

if [[ ! "$CHOICE" =~ ^[0-9]+$ ]] || [ "$CHOICE" -lt 1 ] || [ "$CHOICE" -gt "${#TAGS[@]}" ]; then
    echo "BŁĄD: Nieprawidłowy wybór!"
    exit 1
fi

TAG_VER="${TAGS[$((CHOICE-1))]}"
echo "Wybrano wersję: $TAG_VER"

echo "Przełączanie drzewa kodu na $TAG_VER..."
git checkout "$TAG_VER"

echo "=== 2. Nałożenie łaty C na kod amdgpu ==="
if [ ! -f "$PATCH_FILE" ]; then
    echo "BŁĄD: Plik łaty $PATCH_FILE nie istnieje!"
    exit 1
fi

if git apply --check -p1 "$PATCH_FILE" 2>/dev/null; then
    git apply -p1 "$PATCH_FILE"
    echo "Łata została pomyślnie nałożona."
else
    echo "BŁĄD: Łata nie mogła zostać nałożona na wersję $TAG_VER!"
    echo "Kod w tej wersji może różnić się strukturą. Anulowanie kompilacji."
    exit 1
fi

echo "=== 3. Konfiguracja flag (.config) ==="
# Architektura procesora Zen4
./scripts/config --file .config --disable CONFIG_GENERIC_CPU
./scripts/config --file .config --enable CONFIG_MZEN4

# Preempcja i wywłaszczanie
./scripts/config --file .config --enable CONFIG_PREEMPT_BUILD
./scripts/config --file .config --enable CONFIG_PREEMPT

# Zegary 1000Hz - bazowo 250, aktualnie 1000, kompromis na 500? Ok idziemy w 300
./scripts/config --file .config --disable CONFIG_HZ_1000
./scripts/config --file .config --disable CONFIG_HZ_500
./scripts/config --file .config --disable CONFIG_HZ_250
./scripts/config --file .config --enable CONFIG_HZ_300
./scripts/config --file .config --set-val CONFIG_HZ 500

# MGLRU
./scripts/config --file .config --enable CONFIG_LRU_GEN
./scripts/config --file .config --enable CONFIG_LRU_GEN_ENABLED
./scripts/config --file .config --enable CONFIG_LRU_GEN_WALKS_MMU

# Wyłączenie kluczy szyfrujących (dla czystej kompilacji)
./scripts/config --file .config --disable CONFIG_SYSTEM_TRUSTED_KEYS
./scripts/config --file .config --disable CONFIG_SYSTEM_REVOCATION_KEYS

# Odświeżenie drzewa konfiguracji
make olddefconfig

echo "=== 4. Start kompilacji (bez paczki -dbg) ==="
INSTALL_MOD_STRIP=1 make -j$(nproc) bindeb-pkg LOCALVERSION=-dirty DEBUG_INFO=n

echo "=== SUKCES! Pakiety dla $TAG_VER gotowe w katalogu nadrzędnym ==="

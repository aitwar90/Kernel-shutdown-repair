# **🐧 Kompilacja Dedykowanego Jądra Linux**

> **Zbuduj dostosowane jądro Linux z dedykowanymi optymalizacjami dla architektury AMD Zen 4 oraz naprawiający krytyczny błąd zawieszania magistrali PCIe przy zamykaniu systemu / uśpieniu na platformach AM5 (amdgpu).**

## **📋 Spis Treści**

* [1. Opis Projektu i Problem](#bookmark=id.vj44hgaft8kj)  
* [2. Wymagania Sprzętowe i Systemowe](#bookmark=id.z0i4askqbx7e)  
* [3. Wymagane Pakiety i Przygotowanie Środowiska](#bookmark=id.rz5sdpmv7ncw)  
* [4. Struktura Katalogu Projektu](#bookmark=id.8niddbumw1l)  
* [5. Pobranie Źródeł Jądra Linux](#bookmark=id.7ktej7xus1eu)  
* [6. Konfiguracja Skryptu i Łaty](#bookmark=id.f8ux2s8koqb0)  
  * [Łata C (custom\_amdgpu\_fixes.patch)](#bookmark=id.dcak9ao0wew1)  
  * [Skrypt Kompilacji (build\_kernel.sh)](#bookmark=id.mhbpbxrsxp2)  
* [7. Procedura Wykonania i Kompilacja](#bookmark=id.csoarloyxbq0)  
* [8. Instalacja i Aktywacja Nowego Jądra](#bookmark=id.hiyf417p09ew)

## **1. Opis Projektu i Problem**

Projekt zawiera kompletny skrypt automatyzujący pobieranie, konfigurację, nakładanie łatek C oraz kompilację jądra Linux do postaci natywnych pakietów Debian/Ubuntu (.deb).

### **🎯 Główne cele konfiguracji:**

1. **Rozwiązanie problemu wyłączania komputera na platformie AM5 (amdgpu):**  
   Na konfiguracjach z procesorami AMD Ryzen serii 7000/9000 i kartami Radeon RX (np. RX 7800 XT) standardowe procedury wyłączania lub przejścia w stan uśpienia sterownika amdgpu prowadzą do zawieszenia magistrali PCIe, co uniemożliwia fizyczne wyłączenie zasilania komputera. Łata bezpośrednio zmienia zachowanie funkcji amdgpu\_pci\_shutdown oraz optymalizuje niszczenie kolejek KFD.  
2. **Optymalizacja pod architekturę AMD Zen 4:**  
   Kompilacja bezpośrednio pod mikroarchitekturę MZEN4 z wyłączonym generycznym kodem CPU (CONFIG\_GENERIC\_CPU=n).  
3. **Wyważona responsywność i oszczędność energii (![][image1]):**  
   Ustawienie częstotliwości zegara systemowego na ![][image2] zapewnia bezkompromisowy synchronizm klatek w grach i wideo przy zachowaniu niskiego poboru prądu.  
4. **Niski latency i sprawne zarządzanie pamięcią:**  
   Włączona pełna preempcja (CONFIG\_PREEMPT) oraz nowatorski mechanizm zarządzania pamięcią MGLRU (CONFIG\_LRU\_GEN).

## **2. Wymagania Sprzętowe i Systemowe**

| Komponent | Wymagania / Rekomendacja |
| :---- | :---- |
| **Procesor (CPU)** | AMD Ryzen serii 7000 / 9000 (architektura Zen 4 / Zen 5) |
| **Karta Graficzna (GPU)** | AMD Radeon serii RX 6000 / 7000 (architektura RDNA 2 / RDNA 3) |
| **System Operacyjny** | Linux Mint 22.x / Ubuntu 24.04 LTS / Debian 12 (pochodne .deb) |
| **Dysk** | Minimum 35–50 GB wolnego miejsca (zalecany dysk NVMe) |

## **3. Wymagane Pakiety i Przygotowanie Środowiska**

Przed przystąpieniem do kompilacji należy zainstalować wymagane narzędzia budowania i zależności jądra.

 ```bash

sudo apt update  
sudo apt install -y build-essential libncurses-dev bison flex libssl-dev libelf-dev  
```

## **4. Struktura Katalogu Projektu**

Repozytorium Git z poprawkami powinno znajdować się w katalogu Poprawka, zlokalizowanym obok wybranego katalogu roboczego z kodem źródłowym Linuksa:

 ```markdown

WłasneJądroLinuksa/  
├── Poprawka/  
│   ├── build_kernel.sh          # Skrypt automatyzujący kompilację  
│   └── custom_amdgpu_fixes.patch # Łata C dla sterownika amdgpu  
└── linux-custom/                 # Oficjalne źródła Linux Kernel (Git)  
```

## **5. Pobranie Źródeł Jądra Linux**

Przejdź do głównego folderu projektowego i sklonuj oficjalne repozytorium stabilnego jądra Linux jako katalog linux-custom:

 ```bash

# Przejdź do katalogu nadrzędnego  
cd /path/to/WłasneJądroLinuksa

# Sklonuj oficjalne drzewo źródeł Linuksa  
git clone https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git linux-custom

# Wejdź do katalogu repozytorium i pobierz wszystkie tagi  
cd linux-custom  
git fetch --tags origin

```

## **6. Konfiguracja Skryptu i Łaty**

### **Struktura pliku custom\_amdgpu\_fixes.patch**

Zapisz poniższy kod jako Poprawka/custom_amdgpu_fixes.patch:

 ```bash
--- a/drivers/gpu/drm/amd/amdgpu/amdgpu_drv.c
+++ b/drivers/gpu/drm/amd/amdgpu/amdgpu_drv.c
@@ -2564,12 +2564,18 @@
 static void
 amdgpu_pci_shutdown(struct pci_dev *pdev)
 {
 	struct drm_device *dev = pci_get_drvdata(pdev);
 	struct amdgpu_device *adev = drm_to_adev(dev);
 
 	if (amdgpu_ras_intr_triggered())
 		return;
 
+	/* AM5: pelny teardown GPU przy POWER_OFF zacina PCIe */
+	if (system_state == SYSTEM_POWER_OFF) {
+		pci_clear_master(pdev);
+		return;
+	}
+
 	/* device maybe not resumed here, return immediately in this case */
 	if (adev->in_s4 && adev->in_suspend)
 		return;
```

### **Zawartość pliku build_kernel.sh**

Zapisz poniższy skrypt w pliku Poprawka/build_kernel.sh (UWAGA - należy podmienić SRC_DIR!):

 ```bash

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

```

## **7. Procedura Wykonania i Kompilacja**

Zapewnij prawa do wykonywania skryptu i uruchom go:

 ```bash

chmod +x Poprawka/build_kernel.sh  
./Poprawka/build_kernel.sh  
```

Skrypt automatycznie:

1. Wyczyści drzewo robocze Git.  
2. Pobierze najnowsze wersje tagów z serii v7.*.  
3. Wyświetli interaktywne menu wyboru wersji.  
4. Nałoży łatę C dla sterownika amdgpu.  
5. Ustawi optymalne flagi dla procesora AMD Zen 4.  
6. Wygeneruje gotowe paczki instalacyjne .deb w katalogu nadrzędnym (WłasneJądroLinuksa).

## **8. Instalacja i Aktywacja Nowego Jądra**

Po zakończeniu kompilacji w katalogu głównym projektu powstaną pliki pakietów debianowych. Zainstaluj nowe nagłówki i obraz jądra za pomocą menedżera dpkg (Uwaga - pierwszy cd nalezy podać ścieżkę do plików kompilacji kernela):

 ```bash

cd /path/to/WłasneJądroLinuksa/

# Instalacja wygenerowanych pakietów (dla przykładu wersja 7.1.8)  
sudo dpkg -i linux-headers-7.2.3-dirty_7.2.3-6_amd64.deb linux-image-7.2.3-dirty_7.2.3-6_amd64.deb

# Odświeżenie menedżera rozruchu GRUB  
sudo update-grub

# Zrestartuj komputer  
sudo reboot  
```

### **🔍 Weryfikacja działania po uruchomieniu**

Po ponownym uruchomieniu sprawdzisz poprawność nowo załadowanego jądra komendą:

 ```bash

uname -r

```  
Oczekiwany wynik: 7.2.3-dirty (lub odpowiednio wybrana wersja)  


[image1]: <data:image/png;base64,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>

[image2]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAEwAAAAeCAYAAACG0fjXAAAFnElEQVR4Xu1YW4gcRRSdCa74+vC1D+ZRNf75o9GoGFFhjfhlRPERIQqLAREfYNBoUOMrqD+iwVfiR8Qgoghq9McoQQiiiEQNCEYjcQkIPlgJIR9Z4rLEc7vvnb5dXdVd404nKJ7lMlPnnnvr1u2q7t5pNP5HnWjibwHwBAvlccVjQcF1w1ecjzsGiCkjRpMgWjhMBCcNOqIx0M6sFFUIytxlPj88ER7qv4HShZU6I7DQeD+GnfUf5aMga+0yY8zX+DwC2wM7DDvY7Xafhfs4NwZYBP0brN8G24HxfLfbWd/w6Fut1pnW2F3QzcLegu2Gfj/sJlfrQ6fTmYR2BeKe5tqOYPwmbKrdbl9Bml6vN8HruJ3rIjuANTzcbrWXppnSFkU3SglzMVSEMXYTCmvTGAs04P7gST/VWgKKep18KOY24TB+hBfyodYS6GLA/oR/CY0xz4n4/j7r12bFVC8FMb/z3BeG5Fw32beuLw6BxOLg5F/2emedKh4s5EWZuC9n8ELfcXlwn4f0sHs0B+1plnaLsYc1nwPXrcu33DDY+YrOQeq2wYYFGxKHNLmhCVYqbo1MrLV0BJi/RPMEOmLkw/HQjX8MdkjrBHJRNFe1FOh/oxjs0nNcn0Dqtr6GFSYoEDnGu/uxvVeh+MsyJpn0FV/DMH6UOBzbszVPQI4ryUeNU9x22C9aJwD/JOnHxsbGXV8IlncYGnau6yPQskoblqDYpD5KXEGMjo6egsXM8KS7tQ/8Fm6Y0TwBi7iYG/aEcBhPw35UMkaTfA/wHMtcbwi2omGEpIZAw7A5brbpRfcaal/uxhTgNhWBW+mIIngvGtN1fNuoGHlAaKCYi5JijdkgHL7Pw77XOgG095Medj2N3Tp8sHLTVw1z4zgnmWpYqkItn4CfxefH+HwN9hTsB4kBf28WUwF+fF8F+wLB+2BrcD86IVM0acJvKDE9xjM+BfglPPF7NG63W2ckRVjznaslINdqLnK16wvB8j2MntBUb6cLo09lsnjr2WHg9sh3aiHytPj+PZ3ee932h6B0FIhdtJMXk1ssxp8R72sYPeq50LeZOt6XQwD9fbz4u1xfHllxNvJIshUahlpm1LBp6cQYM2ece3gJ/B1FoqtlYgxHFL+VuEDDkiOJz5eEw/hAqGFWjiReShMiV4oM8vVZt2Ge8tOc3DDHD26dfKeXWl5j7pWnBJ7ZGHh9SI4TGRa8QpQYbyYO/o4bDt2lrH9ccT9Z58EhgO8hniPqpk/TWbdhHkjd1rPDBDQn5p8nnesrhTQAtitlsi4g4X72PSccrsp1XPBkX8gAv5L1/ZdKfH+eCmt4rg7ubZu44P4OroLlhuGCnef6BFwDmbdh4HewfxZ5FguPet4Ft1FrC2VjMR9QMMRzGC5SruT+Q0bvaYofYf2U4hLIFu8TzWSnLiZuYmKilylTmPRJNeiLq7zpJ/9m+SB123DDZF39eyfv3ml9OrxA0HqIDsHu0DyCb5DE9L+f46Nj96rmCHhQfEQ+l+c8t2gOrysnIccM775oWP2/ZABSt9UN4yuBC7iU68/9a4fxco65W/MF0BMRon0IuLXBaen+hPGvMrETQsm/Av8Xir5cCgF3IxeyXWvJzY35GbtsNOGayaJeZn16RUu2Fr/u0K8V6yz/WgHbDG6q5f5aYbNfK0z6i8iD1CTOczrGe+E7iM9r0teQ7iTGGzGeowcFrSM/ewDj4+Mn0/0JAS/ANuD7tY38ES2ANDzZM7ALEtJdeDYegf5O6LbA1vpefCvh5q4BdDEHw8AB1Rg8ZRqRiwskCdAO4lT1Y1h1DCuPF7UmzyDT1DvdANmbA6mPPWorNjZxrK4UnqMehcEj+ogOjRbGYKjJagTXWSi3QAwLbuJs7Hr6CDqOAmTuqhqq/P8a1LGQOnIeLQy79r8BXV66wcB7sHEAAAAASUVORK5CYII=>

# **🐧 Kompilacja Dedykowanego Jądra Linux**

> **Zbuduj dostosowane jądro Linux z dedykowanymi optymalizacjami dla architektury AMD Zen 4 oraz łaciącą krytyczny błąd zawieszania magistrali PCIe przy zamykaniu systemu / uśpieniu na platformach AM5 (amdgpu).**

## **📋 Spis Treści**

* [1\. Opis Projektu i Problem](#bookmark=id.vj44hgaft8kj)  
* [2\. Wymagania Sprzętowe i Systemowe](#bookmark=id.z0i4askqbx7e)  
* [3\. Wymagane Pakiety i Przygotowanie Środowiska](#bookmark=id.rz5sdpmv7ncw)  
* [4\. Struktura Katalogu Projektu](#bookmark=id.8niddbumw1l)  
* [5\. Pobranie Źródeł Jądra Linux](#bookmark=id.7ktej7xus1eu)  
* [6\. Konfiguracja Skryptu i Łaty](#bookmark=id.f8ux2s8koqb0)  
  * [Łata C (custom\_amdgpu\_fixes.patch)](#bookmark=id.dcak9ao0wew1)  
  * [Skrypt Kompilacji (build\_kernel.sh)](#bookmark=id.mhbpbxrsxp2)  
* [7\. Procedura Wykonania i Kompilacja](#bookmark=id.csoarloyxbq0)  
* [8\. Instalacja i Aktywacja Nowego Jądra](#bookmark=id.hiyf417p09ew)

## **1\. Opis Projektu i Problem**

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

## **2\. Wymagania Sprzętowe i Systemowe**

| Komponent | Wymagania / Rekomendacja |
| :---- | :---- |
| **Procesor (CPU)** | AMD Ryzen serii 7000 / 9000 (architektura Zen 4 / Zen 5\) |
| **Karta Graficzna (GPU)** | AMD Radeon serii RX 6000 / 7000 (architektura RDNA 2 / RDNA 3\) |
| **System Operacyjny** | Linux Mint 22.x / Ubuntu 24.04 LTS / Debian 12 (pochodne .deb) |
| **Dysk** | Minimum 35–50 GB wolnego miejsca (zalecany dysk NVMe) |

## **3\. Wymagane Pakiety i Przygotowanie Środowiska**

Przed przystąpieniem do kompilacji należy zainstalować wymagane narzędzia budowania i zależności jądra.

 \`\`\`bash

sudo apt update  
sudo apt install \-y build-essential libncurses-dev bison flex libssl-dev libelf-dev  
\`\`\`

## **4\. Struktura Katalogu Projektu**

Repozytorium Git z poprawkami powinno znajdować się w katalogu Poprawka, zlokalizowanym obok wybranego katalogu roboczego z kodem źródłowym Linuksa:

 \`\`\`markdown

WłasneJądroLinuksa/  
├── Poprawka/  
│   ├── build\_kernel.sh          \# Skrypt automatyzujący kompilację  
│   └── custom\_amdgpu\_fixes.patch \# Łata C dla sterownika amdgpu  
└── linux-custom/                 \# Oficjalne źródła Linux Kernel (Git)  
\`\`\`

## **5\. Pobranie Źródeł Jądra Linux**

Przejdź do głównego folderu projektowego i sklonuj oficjalne repozytorium stabilnego jądra Linux jako katalog linux-custom:

 \`\`\`bash

\# Przejdź do katalogu nadrzędnego  
cd /path/to/WłasneJądroLinuksa

\# Sklonuj oficjalne drzewo źródeł Linuksa  
git clone https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git linux-custom

\# Wejdź do katalogu repozytorium i pobierz wszystkie tagi  
cd linux-custom  
git fetch \--tags origin

\`\`\`

## **6\. Konfiguracja Skryptu i Łaty**

### **Struktura pliku custom\_amdgpu\_fixes.patch**

Zapisz poniższy kod jako Poprawka/custom\_amdgpu\_fixes.patch:

 \`\`\`bash

\--- a/drivers/gpu/drm/amd/amdgpu/amdgpu\_drv.c  
\+++ b/drivers/gpu/drm/amd/amdgpu/amdgpu\_drv.c  
@@ \-100,2 \+100,2 @@  
\-uint amdgpu\_pp\_feature\_mask \= 0xfff7bfff;  
\-int amdgpu\_mes;  
\+uint amdgpu\_pp\_feature\_mask \= 0xffffffff;  
\+int amdgpu\_mes \= 1;  
@@ \-3000,6 \+3000,12 @@ static void amdgpu\_pci\_shutdown(struct pci\_dev \*pdev)  
\+  
 	if (amdgpu\_ras\_intr\_triggered())  
 		return;

 	/\* Jeśli system po prostu wyłącza zasilanie, pomijamy pełny suspend GPU,  
 	 \* który zawiesza magistralę PCIe na platformach AM5 \*/  
 	if (system\_state \== SYSTEM\_POWER\_OFF) {  
 		pci\_clear\_master(pdev);  
\+		return;  
 	}

 	/\* device maybe not resumed here, return immediately in this case \*/  
 	if (adev-\>in\_s4 && adev-\>in\_suspend)

\--- a/drivers/gpu/drm/amd/amdgpu/amdgpu\_amdkfd\_gfx\_v11.c  
\+++ b/drivers/gpu/drm/amd/amdgpu/amdgpu\_amdkfd\_gfx\_v11.c  
@@ \-280,7 \+280,8 @@ static int hqd\_destroy\_v11(struct amdgpu\_device \*adev,  
 	release\_queue(adev);  
\+	return 0;  
 	return \-ETIME;  
 }

 	usleep\_range(500, 1000);  
 	cond\_resched();  
 	cpu\_relax();  
\`\`\`

### **Zawartość pliku build\_kernel.sh**

Zapisz poniższy skrypt w pliku Poprawka/build\_kernel.sh:

 \`\`\`bash

\#\!/bin/bash  
set \-e

PATCH\_FILE="../Poprawka/custom\_amdgpu\_fixes.patch"  
SRC\_DIR="/media/aitwarcl/dc0165d8-498a-4c1c-9603-929ea062afc6/WłasneJądroLinuksa/linux-custom"

\# Sprawdzenie istnienia katalogu źródłowego  
if \[ \! \-d "$SRC\_DIR" \]; then  
    echo "BŁĄD: Katalog źródeł $SRC\_DIR nie istnieje\!"  
    exit 1  
fi

cd "$SRC\_DIR"

echo "=== 1\. Aktualizacja bazy tagów Git \==="  
git reset \--hard HEAD  
git clean \-fd  
git fetch \--tags origin

echo "=== Pobieranie dostępnych wersji z serii 7.x \==="  
mapfile \-t TAGS \< \<(git tag \-l 'v7.\*' | grep \-v \-E '(rc|beta|alpha)' | sort \-V | tail \-n 15\)

if \[ ${\#TAGS\[@\]} \-eq 0 \]; then  
    echo "BŁĄD: Nie znaleziono pasujących tagów v7.\* w repozytorium\!"  
    exit 1  
fi

echo "Dostępne wersje jąder:"  
for i in "${\!TAGS\[@\]}"; do  
    printf " \[%2d\] %s\\n" "$((i+1))" "${TAGS\[$i\]}"  
done  
echo ""

read \-p "Wybierz numer wersji do skompilowania \[1-${\#TAGS\[@\]}\]: " CHOICE

if \[\[ \! "$CHOICE" \=\~ ^\[0-9\]+$ \]\] || \[ "$CHOICE" \-lt 1 \] || \[ "$CHOICE" \-gt "${\#TAGS\[@\]}" \]; then  
    echo "BŁĄD: Nieprawidłowy wybór\!"  
    exit 1  
fi

TAG\_VER="${TAGS\[$((CHOICE-1))\]}"  
echo "Wybrano wersję: $TAG\_VER"  
echo "Przełączanie drzewa kodu na $TAG\_VER..."  
git checkout "$TAG\_VER"

echo "=== 2\. Nałożenie łaty C na kod amdgpu \==="  
if \[ \! \-f "$PATCH\_FILE" \]; then  
    echo "BŁĄD: Plik łaty $PATCH\_FILE nie istnieje\!"  
    exit 1  
fi

if git apply \--check \-p1 "$PATCH\_FILE" 2\>/dev/null; then  
    git apply \-p1 "$PATCH\_FILE"  
    echo "Łata została pomyślnie nałożona."  
else  
    echo "BŁĄD: Łata nie mogła zostać nałożona na wersję $TAG\_VER\!"  
    echo "Kod w tej wersji może różnić się strukturą. Anulowanie kompilacji."  
    exit 1  
fi

echo "=== 3\. Konfiguracja flag (.config) \==="  
\# Pobranie bazowej konfiguracji z aktualnie uruchomionego systemu (jeśli brak .config)  
if \[ \! \-f .config \]; then  
    if \[ \-f /boot/config-$(uname \-r) \]; then  
        cp /boot/config-$(uname \-r) .config  
    else  
        make defconfig  
    fi  
fi  
\# Architektura procesora Zen 4  
./scripts/config \--file .config \--disable CONFIG\_GENERIC\_CPU  
./scripts/config \--file .config \--enable CONFIG\_MZEN4

\# Preempcja i wywłaszczanie  
./scripts/config \--file .config \--enable CONFIG\_PREEMPT\_BUILD  
./scripts/config \--file .config \--enable CONFIG\_PREEMPT

\# Zegary 300Hz (idealny kompromis multimedia/gry/pobór prądu)  
./scripts/config \--file .config \--disable CONFIG\_HZ\_1000  
./scripts/config \--file .config \--disable CONFIG\_HZ\_500  
./scripts/config \--file .config \--disable CONFIG\_HZ\_250  
./scripts/config \--file .config \--enable CONFIG\_HZ\_300  
./scripts/config \--file .config \--set-val CONFIG\_HZ 300

\# MGLRU  
./scripts/config \--file .config \--enable CONFIG\_LRU\_GEN  
./scripts/config \--file .config \--enable CONFIG\_LRU\_GEN\_ENABLED  
./scripts/config \--file .config \--enable CONFIG\_LRU\_GEN\_WALKS\_MMU

\# Wyłączenie kluczy szyfrujących (dla czystej kompilacji)  
./scripts/config \--file .config \--disable CONFIG\_SYSTEM\_TRUSTED\_KEYS  
./scripts/config \--file .config \--disable CONFIG\_SYSTEM\_REVOCATION\_KEYS

\# Odświeżenie drzewa konfiguracji  
make olddefconfig

echo "=== 4\. Start kompilacji (bez paczki-dbg) \==="  
INSTALL\_MOD\_STRIP=1 make \-j$(nproc) bindeb-pkg LOCALVERSION=-dirty DEBUG\_INFO=n

echo "=== SUKCES\! Pakiety dla $TAG\_VER gotowe w katalogu nadrzędnym \==="  
\`\`\`

## **7\. Procedura Wykonania i Kompilacja**

Zapewnij prawa do wykonywania skryptu i uruchom go:

 \`\`\`bash

chmod \+x Poprawka/build\_kernel.sh  
./Poprawka/build\_kernel.sh  
\`\`\`

Skrypt automatycznie:

1. Wyczyści drzewo robocze Git.  
2. Pobierze najnowsze wersje tagów z serii v7.\*.  
3. Wyświetli interaktywne menu wyboru wersji.  
4. Nałoży łatę C dla sterownika amdgpu.  
5. Ustawi optymalne flagi dla procesora AMD Zen 4\.  
6. Wygeneruje gotowe paczki instalacyjne .deb w katalogu nadrzędnym (WłasneJądroLinuksa/).

## **8\. Instalacja i Aktywacja Nowego Jądra**

Po zakończeniu kompilacji w katalogu głównym projektu powstaną pliki pakietów debianowych. Zainstaluj nowe nagłówki i obraz jądra za pomocą menedżera dpkg:

 \`\`\`bash

cd /path/to/WłasneJądroLinuksa/

\# Instalacja wygenerowanych pakietów (dla przykładu wersja 7.1.8)  
sudo dpkg \-i linux-headers-7.1.8-dirty\_7.1.8-5\_amd64.deb linux-image-7.1.8-dirty\_7.1.8-5\_amd64.deb

\# Odświeżenie menedżera rozruchu GRUB  
sudo update-grub

\# Zrestartuj komputer  
sudo reboot  
\`\`\`

### **🔍 Weryfikacja działania po uruchomieniu**

Po ponownym uruchomieniu sprawdzisz poprawność nowo załadowanego jądra komendą:

 \`\`\`bash

uname \-r

\`\`\`  
\# Oczekiwany wynik: 7.1.8-dirty (lub odpowiednio wybrana wersja)  


[image1]: <data:image/png;base64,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>

[image2]: <data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAEwAAAAeCAYAAACG0fjXAAAFnElEQVR4Xu1YW4gcRRSdCa74+vC1D+ZRNf75o9GoGFFhjfhlRPERIQqLAREfYNBoUOMrqD+iwVfiR8Qgoghq9McoQQiiiEQNCEYjcQkIPlgJIR9Z4rLEc7vvnb5dXdVd404nKJ7lMlPnnnvr1u2q7t5pNP5HnWjibwHwBAvlccVjQcF1w1ecjzsGiCkjRpMgWjhMBCcNOqIx0M6sFFUIytxlPj88ER7qv4HShZU6I7DQeD+GnfUf5aMga+0yY8zX+DwC2wM7DDvY7Xafhfs4NwZYBP0brN8G24HxfLfbWd/w6Fut1pnW2F3QzcLegu2Gfj/sJlfrQ6fTmYR2BeKe5tqOYPwmbKrdbl9Bml6vN8HruJ3rIjuANTzcbrWXppnSFkU3SglzMVSEMXYTCmvTGAs04P7gST/VWgKKep18KOY24TB+hBfyodYS6GLA/oR/CY0xz4n4/j7r12bFVC8FMb/z3BeG5Fw32beuLw6BxOLg5F/2emedKh4s5EWZuC9n8ELfcXlwn4f0sHs0B+1plnaLsYc1nwPXrcu33DDY+YrOQeq2wYYFGxKHNLmhCVYqbo1MrLV0BJi/RPMEOmLkw/HQjX8MdkjrBHJRNFe1FOh/oxjs0nNcn0Dqtr6GFSYoEDnGu/uxvVeh+MsyJpn0FV/DMH6UOBzbszVPQI4ryUeNU9x22C9aJwD/JOnHxsbGXV8IlncYGnau6yPQskoblqDYpD5KXEGMjo6egsXM8KS7tQ/8Fm6Y0TwBi7iYG/aEcBhPw35UMkaTfA/wHMtcbwi2omGEpIZAw7A5brbpRfcaal/uxhTgNhWBW+mIIngvGtN1fNuoGHlAaKCYi5JijdkgHL7Pw77XOgG095Medj2N3Tp8sHLTVw1z4zgnmWpYqkItn4CfxefH+HwN9hTsB4kBf28WUwF+fF8F+wLB+2BrcD86IVM0acJvKDE9xjM+BfglPPF7NG63W2ckRVjznaslINdqLnK16wvB8j2MntBUb6cLo09lsnjr2WHg9sh3aiHytPj+PZ3ee932h6B0FIhdtJMXk1ssxp8R72sYPeq50LeZOt6XQwD9fbz4u1xfHllxNvJIshUahlpm1LBp6cQYM2ece3gJ/B1FoqtlYgxHFL+VuEDDkiOJz5eEw/hAqGFWjiReShMiV4oM8vVZt2Ge8tOc3DDHD26dfKeXWl5j7pWnBJ7ZGHh9SI4TGRa8QpQYbyYO/o4bDt2lrH9ccT9Z58EhgO8hniPqpk/TWbdhHkjd1rPDBDQn5p8nnesrhTQAtitlsi4g4X72PSccrsp1XPBkX8gAv5L1/ZdKfH+eCmt4rg7ubZu44P4OroLlhuGCnef6BFwDmbdh4HewfxZ5FguPet4Ft1FrC2VjMR9QMMRzGC5SruT+Q0bvaYofYf2U4hLIFu8TzWSnLiZuYmKilylTmPRJNeiLq7zpJ/9m+SB123DDZF39eyfv3ml9OrxA0HqIDsHu0DyCb5DE9L+f46Nj96rmCHhQfEQ+l+c8t2gOrysnIccM775oWP2/ZABSt9UN4yuBC7iU68/9a4fxco65W/MF0BMRon0IuLXBaen+hPGvMrETQsm/Av8Xir5cCgF3IxeyXWvJzY35GbtsNOGayaJeZn16RUu2Fr/u0K8V6yz/WgHbDG6q5f5aYbNfK0z6i8iD1CTOczrGe+E7iM9r0teQ7iTGGzGeowcFrSM/ewDj4+Mn0/0JAS/ANuD7tY38ES2ANDzZM7ALEtJdeDYegf5O6LbA1vpefCvh5q4BdDEHw8AB1Rg8ZRqRiwskCdAO4lT1Y1h1DCuPF7UmzyDT1DvdANmbA6mPPWorNjZxrK4UnqMehcEj+ogOjRbGYKjJagTXWSi3QAwLbuJs7Hr6CDqOAmTuqhqq/P8a1LGQOnIeLQy79r8BXV66wcB7sHEAAAAASUVORK5CYII=>
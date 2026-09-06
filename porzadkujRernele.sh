#!/bin/bash

BUILD_DIR="/media/aitwarcl/dc0165d8-498a-4c1c-9603-929ea062afc62/WłasneJądroLinuksa"
CURRENT_KERNEL=$(uname -r)

cd "$BUILD_DIR" || exit 1

echo "Uruchomiony kernel: $CURRENT_KERNEL"
echo "-------------------------------------------------"

# 1. Czyszczenie drzewa kompilacji jądra (spadek z ~50GB do ~1.5GB)
if [ -d "linux-custom" ]; then
    echo "Czyszczenie plików obiektowych z kompilacji w linux-custom..."
    cd linux-custom
    make clean
    cd "$BUILD_DIR"
fi

# 2. Usuwanie potężnych paczek debugujących (-dbg)
DBG_FILES=$(ls linux-image-*-dbg_*.deb 2>/dev/null)
if [ -n "$DBG_FILES" ]; then
    echo "Usuwanie zbędnych paczek debugujących (-dbg)..."
    rm -f linux-image-*-dbg_*.deb
fi

# 3. Czyszczenie raportów i plików tymczasowych
rm -f *.buildinfo *.changes

# 4. Przenoszenie paczek .deb starszych kerneli do archiwum
mkdir -p StareKernele
for deb in linux-*.deb; do
    [ -e "$deb" ] || continue
    if [[ "$deb" != *"$CURRENT_KERNEL"* ]]; then
        echo "Archiwizowanie starej paczki: $deb"
        mv "$deb" StareKernele/
    fi
done

echo "-------------------------------------------------"
echo "Gotowe! Zyskasz kilkadziesiąt gigabajtów wolnego miejsca."

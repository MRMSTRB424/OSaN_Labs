#!/bin/bash

PACKAGES="vim curl net-tools apache2"

if [ "$EUID" -ne 0 ]; then
    echo "Запустите через root"
    exit 1
fi

apt-get update
for pkg in $PACKAGES; do
    if dpkg -s "$pkg" &>/dev/null; then
        echo "$pkg уже установлен"
    else
        apt-get install -y "$pkg" && echo "$pkg установлен" || echo "ОШИБКА: $pkg"
    fi
done

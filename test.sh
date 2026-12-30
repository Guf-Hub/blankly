#!/bin/zsh
# Тесты логики Blankly без Xcode: Core.swift + Tests/*.swift → один исполняемый файл.
#   zsh test.sh
set -e
cd "${0:A:h}"
mkdir -p build/test
swiftc -o build/test/blankly-tests Core.swift Formats.swift FormatOrder.swift Languages.swift Clipboard.swift LinkToken.swift FinderExtension.swift Tests/*.swift
build/test/blankly-tests Resources/templates

"""Réglages Windows ajoutés après `flutter create` (utilisé par GitHub Actions).

- titre de la fenêtre : « BTL Gestion »
- taille de la fenêtre au démarrage
- nom du programme et de l'éditeur dans les propriétés du fichier .exe
"""
import pathlib
import re
import sys

# Titre en ASCII (fichiers C++ / .rc)
TITLE = sys.argv[1] if len(sys.argv) > 1 else "BTL Gestion"
COMPANY = sys.argv[2] if len(sys.argv) > 2 else "BTL Training Center"

main = pathlib.Path("windows/runner/main.cpp")
src = main.read_text(encoding="utf-8")
src = re.sub(r'window\.Create\(L"[^"]*"', f'window.Create(L"{TITLE}"', src)
src = re.sub(r"Win32Window::Size size\(\d+, \d+\);", "Win32Window::Size size(1280, 800);", src)
main.write_text(src, encoding="utf-8")

rc = pathlib.Path("windows/runner/Runner.rc")
if rc.exists():
    text = rc.read_text(encoding="utf-8", errors="replace")
    text = re.sub(r'(VALUE "FileDescription", )"[^"]*"', r'\g<1>"' + TITLE + '"', text)
    text = re.sub(r'(VALUE "ProductName", )"[^"]*"', r'\g<1>"' + TITLE + '"', text)
    text = re.sub(r'(VALUE "CompanyName", )"[^"]*"', r'\g<1>"' + COMPANY + '"', text)
    rc.write_text(text, encoding="utf-8")

print("Windows configuré")

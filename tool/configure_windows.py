"""Réglages Windows ajoutés après `flutter create` (utilisé par GitHub Actions).

- titre de la fenêtre : « BTL Gestion »
- taille de la fenêtre au démarrage
- nom du programme et de l'éditeur dans les propriétés du fichier .exe
"""
import pathlib
import re

main = pathlib.Path("windows/runner/main.cpp")
src = main.read_text(encoding="utf-8")
src = src.replace('L"btl_gestion"', 'L"BTL Gestion"')
src = re.sub(r"Win32Window::Size size\(\d+, \d+\);", "Win32Window::Size size(1280, 800);", src)
main.write_text(src, encoding="utf-8")

rc = pathlib.Path("windows/runner/Runner.rc")
if rc.exists():
    text = rc.read_text(encoding="utf-8", errors="replace")
    text = re.sub(r'(VALUE "FileDescription", )"[^"]*"', r'\1"BTL Gestion"', text)
    text = re.sub(r'(VALUE "ProductName", )"[^"]*"', r'\1"BTL Gestion"', text)
    text = re.sub(r'(VALUE "CompanyName", )"[^"]*"', r'\1"BTL Training Center"', text)
    rc.write_text(text, encoding="utf-8")

print("Windows configuré")

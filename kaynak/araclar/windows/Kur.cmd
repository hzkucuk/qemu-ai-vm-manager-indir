@echo off
rem Windows araclarini kurar. Cift tikla, yonetici iznini onayla.
powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process powershell -Verb RunAs -ArgumentList '-NoProfile -ExecutionPolicy Bypass -File \"%~dp0kur.ps1\"'"

# Aturan Workspace `rolnuk` (Wajib untuk Semua Developer & AI Agent)

Ikuti aturan di bawah ini secara otomatis setiap kali bekerja di repository ini. Dokumentasi lengkap ada di `README.md` dan `tools/rojo-sync/WORKFLOW.md`.

## 1. Wajib Cek & Sinkron `origin/main` Sebelum Mengedit
Sebelum mengedit kode, memperbaiki bug, atau membuat fitur baru, **selalu periksa apakah ada perubahan terbaru dari developer lain di `origin/main`**:

```powershell
git fetch origin
git log --oneline HEAD..origin/main
```

- Jika ada commit baru di `origin/main`, **sinkronkan dan merge ke lokal terlebih dahulu** sebelum membuat perubahan:
  - Di branch `main`: jalankan `git pull origin main` (atau `.\tools\rojo-sync\rojo-sync.exe sync --pull-only --json`).
  - Di branch fitur lokal (`fitur-...` / `fix-...`): jalankan `git merge origin/main`.
  - Selesaikan merge conflict terlebih dahulu jika muncul.
- Jika commit terbaru dari `origin/main` mengubah `README.md`, `tools/rojo-sync/WORKFLOW.md`, atau `AGENTS.md`, baca perubahannya terlebih dahulu sebelum melanjutkan tugas.

## 2. Aturan Rojo & Git (Ringkasan dari `WORKFLOW.md`)
- Edit script hanya di `src/client/`, `src/server/`, dan `src/shared/`.
- **JANGAN** menambahkan `Workspace`, `Lighting`, atau `SoundService` ke `default.project.json` (project ini memakai Rojo code-only sync agar map & aset Studio tidak tertimpa).
- **JANGAN** commit file `.rbxl`, `.rbxlx`, atau `.exe`.
- Sebelum commit/push, validasi project Rojo terlebih dahulu:
  ```powershell
  rojo sourcemap default.project.json
  ```
- Simpan & kirim perubahan dengan pesan commit yang jelas (`.\tools\rojo-sync\rojo-sync.exe sync -m "<pesan jelas>" --json`).

## 3. Standar UI & Notifikasi Quest (`PilgrammedInkTheme`)
- Seluruh UI baru wajib memakai tema hand-drawn ink di `src/client/PilgrammedInkTheme.luau` (bukan Stud UI / default Roblox Frame).
- Setiap quest baru (baik di `src/shared/QuestDefs.luau` maupun event quest khusus di `src/server/`) **wajib** memicu notifikasi banner ala Pilgrammed melalui `QuestDialogueService.NotifyQuestBanner(player, kind, title, subtitle, ready)` (`kind`: `"Started"` saat mulai, `"Updated"` saat progres step / siap turn-in, `"Completed"` saat selesai) yang dirender oleh queue banner di `src/client/QuestHudController.luau`.

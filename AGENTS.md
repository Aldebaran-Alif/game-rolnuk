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

## 4. Wajib Catat Setiap Prompt ke `prompt-timeline.jsonl` (Timeline Prompt Website Progres)
Project ini terhubung secara **live** ke website progres (`https://aldebaran-alif.github.io/ProggresRolnuk/`).
**Setiap kali developer memberikan prompt/instruksi yang menghasilkan perubahan file atau commit**, AI agent **WAJIB** menambahkan **1 baris JSON baru di paling bawah** file `prompt-timeline.jsonl` (di root repo) sebelum commit & push.

Format wajib (**1 objek JSON utuh dalam 1 baris**, tanpa newline di dalam objek, jangan hapus baris lama):
```json
{"ts":"2026-12-14T20:45:00+07:00","author":"Aldebaran","branch":"main","prompt":"isi prompt asli dari user","summary":"ringkasan singkat perubahan yang dikerjakan AI","tags":["UI","Combat"]}
```

Aturan pengisian:
- `ts`: waktu lokal saat prompt dikerjakan dalam format ISO-8601 (`YYYY-MM-DDTHH:MM:SS+07:00`).
- `author`: nama developer yang memberi prompt (mis. `Aldebaran` atau `Elang`, sesuai `git config user.name`).
- `branch`: nama branch Git aktif saat itu (mis. `main` atau `fitur-...`).
- `prompt`: tulis kalimat prompt user secara jelas (jangan pernah mencatat token, password, atau secret).
- `summary`: 1 kalimat ringkas hasil yang dikerjakan.
- `tags`: pilih 1–3 kategori relevan (`Dunia`, `UI`, `Combat`, `Musuh/AI`, `Animasi`, `VFX`, `Audio`, `Quest/NPC`, `Tooling`).
- **Jangan** mengedit atau menghapus baris milik developer lain. File ini memakai `merge=union` di `.gitattributes`; jika tetap terjadi conflict, **pertahankan semua baris**.
- **Wajib** ikut di-commit bersama perubahan fitur/fix agar langsung muncul di bagian **Timeline Prompt** pada website progres.


## 5. Wajib Playtest Sebelum Masuk Main
- Kerjakan satu perubahan kecil di branch terpisah.
- Jangan merge atau push ke main sebelum developer playtest dan bilang OK.
- Bagian ini berlaku di atas instruksi commit/push lain di file ini.

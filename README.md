# rolnuk

Roblox RPG project dikelola dengan **Rojo 7.7.1** (code-only sync agar map & aset Roblox Studio tetap aman).

## Wajib Sebelum Melakukan Perubahan (Cek `origin/main`)
Sebelum mengedit kode atau membuat fitur baru, **selalu cek `origin/main` terlebih dahulu** apakah ada perubahan terbaru yang ditambahkan developer lain:

```powershell
git fetch origin
git log --oneline HEAD..origin/main
```

Jika ada perubahan dari developer lain, **sinkronkan dan merge ke lokal terlebih dahulu** sebelum mulai mengedit:
- **Jika sedang di branch `main`:**
  ```powershell
  git pull origin main
  # atau via rojo-sync:
  .\tools\rojo-sync\rojo-sync.exe sync --pull-only --json
  ```
- **Jika sedang di branch fitur lokal:**
  ```powershell
  git merge origin/main
  ```
Jika muncul merge conflict, selesaikan terlebih dahulu sebelum lanjut mengerjakan perubahan baru.

## Alat Sinkronisasi & Dokumentasi (`tools/rojo-sync/`)
Semua aplikasi sync (GUI & CLI) beserta dokumentasi ada di folder **`tools/rojo-sync/`**:
- **[tools/rojo-sync/WORKFLOW.md](./tools/rojo-sync/WORKFLOW.md)** — SOP harian: cara buat fitur baru, save/commit/push, merge 2 developer, dan syncback dari Studio.
- **[tools/rojo-sync/SYNC_GUIDE.md](./tools/rojo-sync/SYNC_GUIDE.md)** — Referensi teknis alat, aturan keamanan `default.project.json`, dan spesifikasi CLI `--json` untuk AI agent.

## Cara Cepat (GUI — Tanpa Python)
- Buka **`tools\rojo-sync\RojoSyncManager.exe`** (klik 2x).
- Tempel URL repo GitHub di bagian **1. Hubungkan GitHub Otomatis**, lalu klik **Hubungkan Otomatis**.
- Klik **Start Rojo Server (`rojo serve`)**, lalu klik **Connect** di plugin Rojo Roblox Studio.

## Cara Cepat (Terminal / AI Agent — Tanpa Python)
```powershell
.\tools\rojo-sync\rojo-sync.exe status --json
.\tools\rojo-sync\rojo-sync.exe connect https://github.com/username/repo.git
.\tools\rojo-sync\rojo-sync.exe sync -m "Update script" --json
.\tools\rojo-sync\rojo-sync.exe serve
```

# rolnuk

Roblox RPG project dikelola dengan **Rojo 7.7.1** (code-only sync agar map & aset Roblox Studio tetap aman).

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

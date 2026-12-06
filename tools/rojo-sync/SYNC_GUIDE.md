# Rojo & Git Sync Guide (Human + AI Agent Reference)

Dokumen ini menjelaskan cara kerja sinkronisasi **Rojo** dan **Git** pada project Roblox `rolnuk`, serta spesifikasi CLI (`sync_cli.py`) agar **developer maupun AI agent** dapat menjalankan sinkronisasi dengan aman tanpa merusak file di Roblox Studio.

---

## 1. Arsitektur & Aturan Wajib (Penting untuk AI Agent)

- **Code-only Rojo mapping:** `default.project.json` **HANYA** memetakan 3 folder kode:
  - `ReplicatedStorage.Shared` → `src/shared`
  - `ServerScriptService.Server` → `src/server`
  - `StarterPlayer.StarterPlayerScripts.Client` → `src/client`
- **DILARANG** menambahkan `$path` atau `$properties` untuk `Workspace`, `Lighting`, `SoundService`, atau `StarterPlayer` ke `default.project.json` kecuali diminta eksplisit oleh user—tujuannya agar map, lighting, dan aset Roblox Studio tidak tertimpa saat `rojo serve` di-connect.
- **File biner tidak masuk Git:** `*.rbxl`, `*.rbxlx`, `*.exe`, `build/`, `dist/`, dan `sourcemap.json` sudah diabaikan di `.gitignore`.
- **Sumber kebenaran (Source of Truth):**
  - **Kode (`src/`, `default.project.json`)** → Git (GitHub) + Rojo.
  - **World / Map / Lighting / Aset Visual** → Roblox Studio (Team Create / file `.rbxl`).

---

## 2. Alat yang Tersedia

| File | Kegunaan |
|---|---|
| `RojoSyncManager.exe` | Aplikasi GUI desktop standalone (**tidak perlu Python**). |
| `rojo-sync.exe` | Aplikasi terminal (CLI) standalone (**tidak perlu Python**), mendukung `--json` untuk AI agent & otomasi. |
| `sync_app.py` | Source code aplikasi GUI desktop. |
| `sync_cli.py` | Source code aplikasi terminal (CLI). |
| `Buka_Rojo_Sync.bat` | Launcher GUI memakai Python lokal. |
| `rojo-sync.bat` | Wrapper shortcut Windows (otomatis memakai `rojo-sync.exe` jika ada, fallback ke `python sync_cli.py`). |

---

## 3. Referensi Perintah Terminal (`sync_cli.py` / `rojo-sync.bat`)

Semua subcommand (kecuali `serve`) mendukung flag `--json` dan mengembalikan exit code `0` jika sukses atau `1` jika gagal.

### Cek Status Project
```powershell
.\rojo-sync.bat status
.\rojo-sync.bat status --json
```
Contoh output JSON:
```json
{
  "ok": true,
  "project_dir": "C:\\...\\rolnuk",
  "has_default_project": true,
  "has_git": true,
  "has_rojo": true,
  "is_git_repo": true,
  "branch": "main",
  "remote_origin": "https://github.com/user/rolnuk.git",
  "dirty_files": ["M src/server/CombatService.luau"],
  "branches": ["main"],
  "message": "Project sync status"
}
```

### Hubungkan Otomatis ke GitHub (Setup Awal Pemilik / Teman)
```powershell
.\rojo-sync.bat connect https://github.com/username/repo.git --name "Nama" --email "email@contoh.com" --json
```
Perilaku otomatis:
1. Menjalankan `git init -b main` jika belum ada `.git` dan membuat `.gitignore` standar jika belum ada.
2. Menambahkan atau memperbarui remote `origin`.
3. Jika repo GitHub **kosong** → otomatis `git add -A`, commit awal, dan `git push -u origin main`.
4. Jika repo GitHub **sudah ada isi** dan folder lokal belum punya commit → otomatis mengunduh (`checkout`) branch utama ke folder lokal.
5. Jika keduanya sudah punya commit → otomatis `git pull --rebase`.

### Sinkronisasi Harian (Pull + Commit + Push)
```powershell
# Commit semua perubahan, pull --rebase, lalu push
.\rojo-sync.bat sync -m "Tambah sistem parry" --json

# Hanya tarik update teman
.\rojo-sync.bat sync --pull-only --json

# Hanya commit & push tanpa pull
.\rojo-sync.bat sync -m "WIP" --push-only --json
```

### Manajemen Branch (Untuk 2+ Developer)
```powershell
.\rojo-sync.bat branch list --json
.\rojo-sync.bat branch new fitur-combat --json
.\rojo-sync.bat branch switch main --json
.\rojo-sync.bat branch merge fitur-combat --json
```
> Jika terjadi merge conflict saat `branch merge`, JSON akan mengembalikan `"ok": false` dan `"conflict": true`.

### Tarik Script dari File Studio `.rbxl` (`rojo syncback`)
```powershell
# Preview dulu tanpa menulis file
.\rojo-sync.bat syncback --input "C:\path\ke\game.rbxl" --dry-run --json

# Tarik script dari .rbxl ke src/
.\rojo-sync.bat syncback --input "C:\path\ke\game.rbxl" --json
```
> **Perhatian untuk AI Agent:** Setelah menjalankan `syncback`, periksa `default.project.json` karena `rojo syncback` dapat menambahkan kembali blok `Workspace`/`Lighting`/`SoundService`. Pastikan `default.project.json` tetap hanya memetakan 3 folder kode (`Shared`, `Server`, `Client`) sebelum `rojo serve`.

### Menjalankan Rojo Server & Build `.rbxl`
```powershell
.\rojo-sync.bat serve --port 34872
.\rojo-sync.bat build -o build.rbxl --json
```

---

## 4. Alur Kerja Aman untuk AI Agent

Saat AI agent diminta melakukan sinkronisasi atau perubahan kode pada project ini:
1. Jalankan `.\rojo-sync.exe status --json` (atau `.\rojo-sync.bat status --json`) untuk membaca branch aktif, remote `origin`, dan file yang berubah.
2. Jika ingin mengerjakan fitur terpisah, buat branch baru (`branch new <nama>`) atau pastikan sudah `sync --pull-only` terlebih dahulu.
3. Edit hanya file di dalam `src/client/`, `src/server/`, dan `src/shared/`.
4. Validasi struktur Rojo dengan `rojo sourcemap default.project.json` sebelum commit.
5. Gunakan `.\rojo-sync.exe sync -m "<pesan>" --json` untuk menyinkronkan ke GitHub.
6. Jangan pernah memaksa `push --force` ke branch `main` tanpa izin user.

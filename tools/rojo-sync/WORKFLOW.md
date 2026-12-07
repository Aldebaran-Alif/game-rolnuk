# Workflow Harian Tim & AI Agent (`rolnuk`)

Panduan langkah demi langkah **apa yang harus dilakukan** saat membuat fitur baru, menyimpan/commit perubahan, menggabungkan kode 2 developer, dan sync ke Roblox Studio.

> Semua perintah di bawah bisa dijalankan lewat **GUI (`RojoSyncManager.exe`)** maupun **Terminal / AI Agent (`.\rojo-sync.exe`)** tanpa perlu Python.

---

## Wajib Sebelum Melakukan Perubahan (Cek `origin/main`)

Setiap kali akan mulai mengedit kode, memperbaiki bug, atau membuat fitur baru, **selalu cek `origin/main` terlebih dahulu** apakah ada perubahan terbaru dari developer lain:

```powershell
git fetch origin
git log --oneline HEAD..origin/main
```

Jika muncul commit baru dari developer lain, **sinkronkan dan merge ke lokal terlebih dahulu** sebelum membuat perubahan:
- **Jika sedang di branch `main`:**
  - GUI: Klik **Ambil Update Teman (Pull)**.
  - Terminal / AI Agent:
    ```powershell
    git pull origin main
    # atau via rojo-sync:
    .\rojo-sync.exe sync --pull-only --json
    ```
- **Jika sedang di branch fitur lokal (misal `fitur-...`):**
  ```powershell
  git merge origin/main
  ```
- Jika muncul merge conflict, selesaikan konflik terlebih dahulu sebelum lanjut mengedit kode.

---

## 1. Pertama Kali Setup (Developer Baru / PC Baru)

**Tujuan:** Mengunduh seluruh kode dari GitHub ke PC lokal.

- **Lewat GUI (`RojoSyncManager.exe`):**
  1. Taruh `RojoSyncManager.exe` di folder kosong (misal `D:\game-rolnuk\`), lalu klik 2x.
  2. Tempel link repo GitHub (`https://github.com/Aldebaran-Alif/game-rolnuk.git`) di kotak **URL GitHub**.
  3. Klik **Hubungkan Otomatis** (masukkan Nama & Email Git jika diminta sekali di awal).
- **Lewat Terminal / AI Agent (`rojo-sync.exe`):**
  ```powershell
  .\rojo-sync.exe connect https://github.com/Aldebaran-Alif/game-rolnuk.git --name "NamaKamu" --email "email@kamu.com" --json
  ```

---

## 2. Saat Mau Membuat Fitur Baru

**Aturan:** Jangan langsung mengedit di `main` kalau sedang mengerjakan fitur besar berbarengan dengan developer lain. Selalu buat branch baru dari versi `main` terbaru.

1. **Pindah ke `main` dan tarik update terbaru:**
   - GUI: Pilih `main` di dropdown Branch → klik **Pindah** → klik **Ambil Update Teman (Pull)**.
   - Terminal / AI Agent:
     ```powershell
     .\rojo-sync.exe branch switch main --json
     .\rojo-sync.exe sync --pull-only --json
     ```
2. **Buat branch baru untuk fitur kamu** (gunakan format `fitur-<nama>` atau `fix-<nama>`):
   - GUI: Klik **Buat Branch Baru** → ketik misal `fitur-shop` atau `fix-parry`.
   - Terminal / AI Agent:
     ```powershell
     .\rojo-sync.exe branch new fitur-shop --json
     ```
3. **Mulai ngoding & test di Roblox Studio lokal:**
   - GUI: Klik **Start Rojo Server (`rojo serve`)**, lalu buka file `.rbxl` lokal di Studio → klik **Connect** di plugin Rojo.
   - Terminal:
     ```powershell
     .\rojo-sync.exe serve
     ```
   - Edit file hanya di dalam:
     - `src/client/` (UI, input, VFX, client script)
     - `src/server/` (combat, damage, data, server service)
     - `src/shared/` (config, Net, module bersama)

---

## 3. Saat Save, Commit & Push (Simpan Progress ke GitHub)

Lakukan ini setiap selesai 1 bagian kerja (atau sebelum istirahat/tutup PC).

1. **Cek file yang berubah:**
   - GUI: Klik **Refresh Status** (lihat jumlah file di `Perubahan`).
   - Terminal / AI Agent:
     ```powershell
     .\rojo-sync.exe status --json
     ```
2. **(Disarankan) Cek project Rojo tidak error:**
   ```powershell
   rojo sourcemap default.project.json
   ```
3. **Isi pesan commit yang jelas** lalu kirim ke GitHub:
   - Contoh pesan bagus:
     - `Tambah sistem cooldown skill`
     - `Fix bug damage tidak masuk saat parry`
     - `Update posisi tombol HUD mobile`
   - GUI: Ketik pesan di kotak **Pesan Commit** → klik **Sync Cepat (Pull + Commit + Push)**.
   - Terminal / AI Agent:
     ```powershell
     .\rojo-sync.exe sync -m "Tambah sistem cooldown skill" --json
     ```

---

## 4. Saat Menggabungkan Kode 2 Developer (Merge ke `main`)

Lakukan setelah fitur selesai dites dan siap digabung ke game utama.

1. **Pastikan perubahan di branch fitur sudah di-commit & push** (langkah 3).
2. **Pindah ke `main` dan tarik update terbaru:**
   - GUI: Pilih `main` → **Pindah** → **Ambil Update Teman (Pull)**.
   - Terminal / AI Agent:
     ```powershell
     .\rojo-sync.exe branch switch main --json
     .\rojo-sync.exe sync --pull-only --json
     ```
3. **Gabungkan (Merge) branch fitur ke `main`:**
   - GUI: Pilih branch fitur (misal `fitur-shop`) di dropdown → klik **Gabung (Merge)**.
   - Terminal / AI Agent:
     ```powershell
     .\rojo-sync.exe branch merge fitur-shop --json
     ```
4. **Jika muncul Merge Conflict:**
   - Buka file yang ditandai konflik di editor/VS Code (cari tanda `<<<<<<<`, `=======`, `>>>>>>>`).
   - Pilih kode mana yang dipertahankan atau gabungkan keduanya, lalu simpan file.
   - Jalankan **Commit + Push** dengan pesan misal `Resolve merge conflict fitur-shop`.
5. **Kirim `main` yang sudah tergabung ke GitHub:**
   - GUI: Klik **Simpan & Kirim (Commit + Push)**.
   - Terminal / AI Agent:
     ```powershell
     .\rojo-sync.exe sync -m "Merge fitur-shop ke main" --json
     ```
6. **Masukkan ke Roblox Studio utama (cukup 1 orang):**
   - Jalankan `Start Rojo Server` pada branch `main` terbaru → buka place Studio utama → klik **Connect** di plugin Rojo → **Publish to Roblox**.

---

## 5. Jika Terlanjur Edit Script Langsung di Roblox Studio

Kalau ada yang mengedit script di dalam Roblox Studio (bukan di VS Code/file lokal):

1. Di Roblox Studio: **File → Save to File As...** (`.rbxl`).
2. Tarik script dari `.rbxl` ke `src/` memakai **Syncback**:
   - GUI: Klik **Tarik Script dari `.rbxl` (Syncback)** → pilih file `.rbxl`.
   - Terminal / AI Agent:
     ```powershell
     .\rojo-sync.exe syncback --input "C:\path\ke\file.rbxl" --dry-run --json
     .\rojo-sync.exe syncback --input "C:\path\ke\file.rbxl" --json
     ```
3. **Wajib dicek setelah Syncback:** pastikan `default.project.json` tetap hanya berisi `ReplicatedStorage.Shared`, `ServerScriptService.Server`, dan `StarterPlayer.StarterPlayerScripts.Client` (hapus jika muncul `Workspace`/`Lighting`/`SoundService`).
4. Commit & Push hasilnya ke GitHub (`.\rojo-sync.exe sync -m "Syncback script dari Studio"`).

---

## 6. Aturan Wajib (Jangan Dilakukan!)

- **JANGAN** tambahkan `Workspace`, `Lighting`, atau `SoundService` ke `default.project.json` (bisa menghapus/menimpa map Studio!).
- **JANGAN** jalankan `rojo serve` bersamaan dari 2 PC berbeda ke 1 place Team Create yang sama.
- **JANGAN** commit file `.rbxl`, `.rbxlx`, atau `.exe` ke GitHub (sudah diabaikan di `.gitignore`).
- **JANGAN** edit file yang sama di waktu bersamaan tanpa koordinasi (bagi tugas per file/module).

---

## 7. Ringkasan Cepat untuk AI Agent

```text
Cek update dev lain    -> git fetch origin
                          git log --oneline HEAD..origin/main
                          (jika ada di main: git pull origin main / .\rojo-sync.exe sync --pull-only --json)
                          (jika di branch fitur: git merge origin/main)
Cek kondisi repo       -> .\rojo-sync.exe status --json
Mulai fitur baru       -> .\rojo-sync.exe branch switch main --json
                          .\rojo-sync.exe sync --pull-only --json
                          .\rojo-sync.exe branch new fitur-<nama> --json
Simpan & kirim kode    -> .\rojo-sync.exe sync -m "<pesan jelas>" --json
Gabung fitur ke main   -> .\rojo-sync.exe branch switch main --json
                          .\rojo-sync.exe sync --pull-only --json
                          .\rojo-sync.exe branch merge fitur-<nama> --json
                          .\rojo-sync.exe sync -m "Merge fitur-<nama>" --json
```

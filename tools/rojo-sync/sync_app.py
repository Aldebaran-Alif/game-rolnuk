"""Rojo & Git Sync Manager — GUI helper for syncing Roblox Studio (Rojo) & 2-dev Git workflow.

Supports zero-CLI onboarding: put RojoSyncManager.exe in an existing project folder OR an empty folder,
paste the GitHub repo URL, and click "Hubungkan Otomatis".
"""

from __future__ import annotations

import os
import queue
import subprocess
import sys
import threading
import tkinter as tk
from pathlib import Path
from tkinter import filedialog, messagebox, scrolledtext, simpledialog, ttk

def _detect_project_dir() -> Path:
    base = (
        Path(sys.executable).resolve().parent
        if getattr(sys, "frozen", False)
        else Path(__file__).resolve().parent
    )
    cur = base
    for _ in range(4):
        if (cur / "default.project.json").exists() or (cur / ".git").exists():
            return cur
        if cur.parent == cur:
            break
        cur = cur.parent
    return base


PROJECT_DIR = _detect_project_dir()
DEFAULT_RBXL = Path.home() / "Documents" / "woi.rbxl"
CREATE_NO_WINDOW = getattr(subprocess, "CREATE_NO_WINDOW", 0)

# Dark theme palette
BG = "#14171f"
CARD_BG = "#1c212c"
INPUT_BG = "#252b38"
FG = "#e6eaf2"
MUTED = "#8f9bb3"
ACCENT = "#3b82f6"
GREEN = "#22c55e"
RED = "#ef4444"
YELLOW = "#f59e0b"
BORDER = "#2d3545"


class SyncApp(tk.Tk):
    def __init__(self) -> None:
        super().__init__()
        self.title("Rojo & Git Sync Manager")
        self.geometry("860x730")
        self.minsize(760, 640)
        self.configure(bg=BG)

        self.rojo_proc: subprocess.Popen[str] | None = None
        self.log_queue: queue.Queue[tuple[str, str]] = queue.Queue()
        self.busy = False

        self._setup_styles()
        self._build_ui()
        self.protocol("WM_DELETE_WINDOW", self._on_close)

        self.after(100, self._poll_logs)
        self.refresh_status()

    def _setup_styles(self) -> None:
        style = ttk.Style(self)
        style.theme_use("clam")
        style.configure("TCombobox", fieldbackground=INPUT_BG, background=INPUT_BG, foreground=FG, arrowcolor=FG)
        style.map("TCombobox", fieldbackground=[("readonly", INPUT_BG)], foreground=[("readonly", FG)])

    def _make_btn(
        self,
        parent: tk.Misc,
        text: str,
        command: object,
        bg: str = ACCENT,
        fg: str = "#ffffff",
        width: int | None = None,
    ) -> tk.Button:
        return tk.Button(
            parent,
            text=text,
            command=command,
            bg=bg,
            fg=fg,
            activebackground=bg,
            activeforeground=fg,
            relief="flat",
            bd=0,
            padx=12,
            pady=7,
            font=("Segoe UI", 9, "bold"),
            cursor="hand2",
            width=width,
        )

    def _build_ui(self) -> None:
        # Header / Status Card
        header = tk.Frame(self, bg=CARD_BG, highlightbackground=BORDER, highlightthickness=1)
        header.pack(fill="x", padx=14, pady=(12, 6))

        top_row = tk.Frame(header, bg=CARD_BG)
        top_row.pack(fill="x", padx=12, pady=(10, 4))

        tk.Label(
            top_row,
            text="Rojo & Git Sync Manager",
            bg=CARD_BG,
            fg=FG,
            font=("Segoe UI", 13, "bold"),
        ).pack(side="left")

        self._make_btn(top_row, "Refresh Status", self.refresh_status, bg=INPUT_BG).pack(side="right")

        info_row = tk.Frame(header, bg=CARD_BG)
        info_row.pack(fill="x", padx=12, pady=(2, 10))

        self.lbl_branch = tk.Label(info_row, text="Branch: ...", bg=CARD_BG, fg=ACCENT, font=("Segoe UI", 9, "bold"))
        self.lbl_branch.pack(side="left", padx=(0, 16))

        self.lbl_changes = tk.Label(info_row, text="Perubahan: ...", bg=CARD_BG, fg=MUTED, font=("Segoe UI", 9))
        self.lbl_changes.pack(side="left", padx=(0, 16))

        self.lbl_remote = tk.Label(info_row, text="GitHub: ...", bg=CARD_BG, fg=MUTED, font=("Segoe UI", 9))
        self.lbl_remote.pack(side="left", padx=(0, 16))

        self.lbl_rojo = tk.Label(info_row, text="Rojo: Mati", bg=CARD_BG, fg=RED, font=("Segoe UI", 9, "bold"))
        self.lbl_rojo.pack(side="right")

        # Section 0: Auto GitHub Connect (just paste URL!)
        gh_card = tk.Frame(self, bg=CARD_BG, highlightbackground=BORDER, highlightthickness=1)
        gh_card.pack(fill="x", padx=14, pady=6)

        tk.Label(
            gh_card,
            text="1. Hubungkan GitHub Otomatis (Tempel Link Repo — Untuk Pemilik & Teman)",
            bg=CARD_BG,
            fg=FG,
            font=("Segoe UI", 10, "bold"),
        ).pack(anchor="w", padx=12, pady=(10, 4))

        tk.Label(
            gh_card,
            text="Cukup tempel URL repo GitHub lalu klik Hubungkan. Jika folder kosong akan otomatis download kode; jika repo baru akan otomatis upload kode awal.",
            bg=CARD_BG,
            fg=MUTED,
            font=("Segoe UI", 8),
        ).pack(anchor="w", padx=12, pady=(0, 6))

        gh_row = tk.Frame(gh_card, bg=CARD_BG)
        gh_row.pack(fill="x", padx=12, pady=(0, 10))

        tk.Label(gh_row, text="URL GitHub:", bg=CARD_BG, fg=MUTED, font=("Segoe UI", 9)).pack(side="left", padx=(0, 6))
        self.entry_github = tk.Entry(
            gh_row,
            bg=INPUT_BG,
            fg=FG,
            insertbackground=FG,
            relief="flat",
            font=("Segoe UI", 9),
        )
        self.entry_github.pack(side="left", fill="x", expand=True, ipady=6, padx=(0, 8))

        self._make_btn(gh_row, "Hubungkan Otomatis", self.auto_connect_github, bg=ACCENT).pack(side="right")

        # Section 1: Rojo Studio Sync
        rojo_card = tk.Frame(self, bg=CARD_BG, highlightbackground=BORDER, highlightthickness=1)
        rojo_card.pack(fill="x", padx=14, pady=6)

        tk.Label(
            rojo_card,
            text="2. Sinkronisasi Roblox Studio (Rojo)",
            bg=CARD_BG,
            fg=FG,
            font=("Segoe UI", 10, "bold"),
        ).pack(anchor="w", padx=12, pady=(10, 6))

        rojo_btns = tk.Frame(rojo_card, bg=CARD_BG)
        rojo_btns.pack(fill="x", padx=12, pady=(0, 10))

        self.btn_rojo = self._make_btn(rojo_btns, "Start Rojo Server (rojo serve)", self.toggle_rojo, bg=GREEN)
        self.btn_rojo.pack(side="left", padx=(0, 8))

        self._make_btn(
            rojo_btns,
            "Tarik Script dari .rbxl (Syncback)",
            self.run_syncback,
            bg=INPUT_BG,
        ).pack(side="left", padx=(0, 8))

        self._make_btn(
            rojo_btns,
            "Build build.rbxl",
            lambda: self._run_async(["rojo", "build", "-o", "build.rbxl"], "Build selesai: build.rbxl"),
            bg=INPUT_BG,
        ).pack(side="left")

        # Section 2: Git Team Sync (2 Developers)
        git_card = tk.Frame(self, bg=CARD_BG, highlightbackground=BORDER, highlightthickness=1)
        git_card.pack(fill="x", padx=14, pady=6)

        git_head = tk.Frame(git_card, bg=CARD_BG)
        git_head.pack(fill="x", padx=12, pady=(10, 6))

        tk.Label(
            git_head,
            text="3. Sinkronisasi Kode Tim (2 Developer)",
            bg=CARD_BG,
            fg=FG,
            font=("Segoe UI", 10, "bold"),
        ).pack(side="left")

        self._make_btn(git_head, "Sync Cepat (Pull + Commit + Push)", self.quick_sync, bg=GREEN).pack(side="right")

        # Row A: Pull & Branch actions
        row_a = tk.Frame(git_card, bg=CARD_BG)
        row_a.pack(fill="x", padx=12, pady=(0, 8))

        self._make_btn(row_a, "Ambil Update Teman (Pull)", self.git_pull, bg=ACCENT).pack(side="left", padx=(0, 8))
        self._make_btn(row_a, "Buat Branch Baru", self.git_new_branch, bg=INPUT_BG).pack(side="left", padx=(0, 12))

        tk.Label(row_a, text="Branch:", bg=CARD_BG, fg=MUTED, font=("Segoe UI", 9)).pack(side="left", padx=(0, 6))
        self.branch_var = tk.StringVar()
        self.combo_branch = ttk.Combobox(row_a, textvariable=self.branch_var, state="readonly", width=20)
        self.combo_branch.pack(side="left", padx=(0, 6))

        self._make_btn(row_a, "Pindah", self.git_checkout, bg=INPUT_BG).pack(side="left", padx=(0, 6))
        self._make_btn(row_a, "Gabung (Merge)", self.git_merge, bg=YELLOW, fg="#111827").pack(side="left")

        # Row B: Commit & Push
        row_b = tk.Frame(git_card, bg=CARD_BG)
        row_b.pack(fill="x", padx=12, pady=(0, 10))

        tk.Label(row_b, text="Pesan Commit:", bg=CARD_BG, fg=MUTED, font=("Segoe UI", 9)).pack(side="left", padx=(0, 6))
        self.entry_commit = tk.Entry(
            row_b,
            bg=INPUT_BG,
            fg=FG,
            insertbackground=FG,
            relief="flat",
            font=("Segoe UI", 9),
        )
        self.entry_commit.pack(side="left", fill="x", expand=True, ipady=6, padx=(0, 8))
        self.entry_commit.insert(0, "Update script")

        self._make_btn(row_b, "Simpan & Kirim (Commit + Push)", self.git_commit_push, bg=ACCENT).pack(side="right")

        # Section 3: Output Log
        log_card = tk.Frame(self, bg=CARD_BG, highlightbackground=BORDER, highlightthickness=1)
        log_card.pack(fill="both", expand=True, padx=14, pady=(6, 12))

        log_head = tk.Frame(log_card, bg=CARD_BG)
        log_head.pack(fill="x", padx=12, pady=(8, 4))

        tk.Label(log_head, text="Log Aktivitas", bg=CARD_BG, fg=FG, font=("Segoe UI", 9, "bold")).pack(side="left")
        self._make_btn(log_head, "Bersihkan Log", self._clear_log, bg=INPUT_BG).pack(side="right")

        self.txt_log = scrolledtext.ScrolledText(
            log_card,
            bg="#0e1016",
            fg="#d1d5db",
            insertbackground=FG,
            relief="flat",
            font=("Consolas", 9),
            state="disabled",
            wrap="word",
        )
        self.txt_log.pack(fill="both", expand=True, padx=12, pady=(0, 10))
        self.txt_log.tag_config("info", foreground="#93c5fd")
        self.txt_log.tag_config("ok", foreground="#4ade80")
        self.txt_log.tag_config("warn", foreground="#fbbf24")
        self.txt_log.tag_config("err", foreground="#f87171")

    def log(self, msg: str, tag: str = "info") -> None:
        self.log_queue.put((msg, tag))

    def _poll_logs(self) -> None:
        while not self.log_queue.empty():
            msg, tag = self.log_queue.get_nowait()
            self.txt_log.configure(state="normal")
            self.txt_log.insert("end", msg.rstrip() + "\n", tag)
            self.txt_log.see("end")
            self.txt_log.configure(state="disabled")
        self.after(100, self._poll_logs)

    def _clear_log(self) -> None:
        self.txt_log.configure(state="normal")
        self.txt_log.delete("1.0", "end")
        self.txt_log.configure(state="disabled")

    def _exec(self, cmd: list[str]) -> tuple[int, str]:
        try:
            proc = subprocess.run(
                cmd,
                cwd=PROJECT_DIR,
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
                creationflags=CREATE_NO_WINDOW,
            )
        except FileNotFoundError:
            return 127, f"Perintah '{cmd[0]}' tidak ditemukan. Pastikan sudah terinstall di PC ini."
        out = (proc.stdout or "") + (proc.stderr or "")
        return proc.returncode, out.strip()

    def _run_async(self, cmd: list[str], success_msg: str, on_done: object = None) -> None:
        if self.busy:
            messagebox.showinfo("Sedang Proses", "Tunggu proses sebelumnya selesai dulu.")
            return
        self.busy = True
        self.log(f"> {' '.join(cmd)}", "info")

        def worker() -> None:
            code, out = self._exec(cmd)
            if out:
                self.log(out, "ok" if code == 0 else "err")
            if code == 0:
                self.log(success_msg, "ok")
            else:
                self.log(f"Perintah gagal (kode {code}).", "err")
            self.busy = False
            self.after(0, self.refresh_status)
            if callable(on_done):
                self.after(0, lambda: on_done(code, out))

        threading.Thread(target=worker, daemon=True).start()

    def _ensure_git_identity(self) -> bool:
        n_code, name = self._exec(["git", "config", "user.name"])
        e_code, email = self._exec(["git", "config", "user.email"])
        name = name if n_code == 0 else ""
        email = email if e_code == 0 else ""
        if name and email:
            return True
        new_name = simpledialog.askstring(
            "Nama Developer (Sekali Saja)",
            "Masukkan nama kamu untuk catatan Git (contoh: Budi):",
            initialvalue=name or os.environ.get("USERNAME", "Developer"),
            parent=self,
        )
        if not new_name or not new_name.strip():
            return False
        new_email = simpledialog.askstring(
            "Email GitHub (Sekali Saja)",
            "Masukkan email akun GitHub kamu:",
            initialvalue=email or f"{new_name.strip().lower().replace(' ', '')}@users.noreply.github.com",
            parent=self,
        )
        if not new_email or not new_email.strip():
            return False
        self._exec(["git", "config", "user.name", new_name.strip()])
        self._exec(["git", "config", "user.email", new_email.strip()])
        self.log(f"Identitas Git diatur: {new_name.strip()} <{new_email.strip()}>", "ok")
        return True

    def _normalize_github_url(self, raw: str) -> str:
        url = raw.strip()
        if url.startswith("github.com/"):
            url = "https://" + url
        if url.startswith("https://github.com/") and not url.endswith(".git"):
            url = url.rstrip("/") + ".git"
        return url

    def refresh_status(self) -> None:
        is_repo = (PROJECT_DIR / ".git").exists()
        if not is_repo:
            self.lbl_branch.configure(text="Branch: (belum terhubung)")
            self.lbl_changes.configure(text="Perubahan: -", fg=MUTED)
            self.lbl_remote.configure(text="GitHub: Belum di-setup", fg=YELLOW)
            self.combo_branch["values"] = []
            return

        code, branch = self._exec(["git", "rev-parse", "--abbrev-ref", "HEAD"])
        if code != 0 or not branch or branch == "HEAD":
            branch = "(belum ada commit)"
        self.lbl_branch.configure(text=f"Branch: {branch}")

        _, status_out = self._exec(["git", "status", "--porcelain"])
        changes = len([line for line in status_out.splitlines() if line.strip()])
        self.lbl_changes.configure(
            text=f"Perubahan: {changes} file" if changes else "Perubahan: bersih",
            fg=YELLOW if changes else GREEN,
        )

        r_code, remote_out = self._exec(["git", "remote", "get-url", "origin"])
        if r_code == 0 and remote_out:
            self.lbl_remote.configure(text="GitHub: Terhubung", fg=GREEN)
            if not self.entry_github.get().strip():
                self.entry_github.delete(0, "end")
                self.entry_github.insert(0, remote_out)
        else:
            self.lbl_remote.configure(text="GitHub: Belum di-setup", fg=YELLOW)

        _, branches_raw = self._exec(["git", "branch", "--format=%(refname:short)"])
        branches = [b.strip() for b in branches_raw.splitlines() if b.strip()]
        self.combo_branch["values"] = branches
        if branch in branches:
            self.branch_var.set(branch)
        elif branches:
            self.branch_var.set(branches[0])

    # --- Auto GitHub Connect ---
    def auto_connect_github(self) -> None:
        if self.busy:
            messagebox.showinfo("Sedang Proses", "Tunggu proses sebelumnya selesai dulu.")
            return
        raw_url = self.entry_github.get().strip()
        if not raw_url:
            messagebox.showwarning(
                "URL GitHub Kosong",
                "Tempel URL repository GitHub terlebih dahulu (contoh: https://github.com/nama/repo.git).",
            )
            return

        url = self._normalize_github_url(raw_url)
        self.entry_github.delete(0, "end")
        self.entry_github.insert(0, url)

        if not self._ensure_git_identity():
            return

        self.busy = True
        self.log(f"=== Menghubungkan otomatis ke {url} ===", "info")

        def worker() -> None:
            try:
                # 1. Ensure git repo exists
                if not (PROJECT_DIR / ".git").exists():
                    self.log("> git init -b main", "info")
                    code, out = self._exec(["git", "init", "-b", "main"])
                    if code != 0:
                        # Fallback for older git
                        code, out = self._exec(["git", "init"])
                    if out:
                        self.log(out, "ok" if code == 0 else "err")
                    if code != 0:
                        return

                # 2. Ensure .gitignore ignores exe/rbxl
                gitignore_path = PROJECT_DIR / ".gitignore"
                if not gitignore_path.exists():
                    gitignore_path.write_text(
                        "*.rbxl\n*.rbxlx\n/*.rbxl.lock\n/*.rbxlx.lock\nsourcemap.json\n__pycache__/\nbuild/\ndist/\n*.spec\n*.exe\n",
                        encoding="utf-8",
                    )

                # 3. Set remote origin
                r_code, _ = self._exec(["git", "remote", "get-url", "origin"])
                if r_code == 0:
                    code, out = self._exec(["git", "remote", "set-url", "origin", url])
                else:
                    code, out = self._exec(["git", "remote", "add", "origin", url])
                if code != 0:
                    self.log(f"Gagal mengatur remote: {out}", "err")
                    return
                self.log(f"Remote origin diatur ke: {url}", "ok")

                # 4. Fetch from GitHub
                self.log("> git fetch origin", "info")
                f_code, f_out = self._exec(["git", "fetch", "origin"])
                if f_out:
                    self.log(f_out, "info" if f_code == 0 else "err")
                if f_code != 0:
                    self.log(
                        "Gagal menghubungi GitHub. Pastikan URL repo benar dan sudah login GitHub di PC ini.",
                        "err",
                    )
                    return

                # 5. Check remote branches vs local commits
                _, remote_heads = self._exec(["git", "ls-remote", "--heads", "origin"])
                has_remote_commits = bool(remote_heads.strip())
                local_has_commit = self._exec(["git", "rev-parse", "--verify", "HEAD"])[0] == 0

                if not has_remote_commits:
                    # Brand new empty GitHub repo -> commit & push local files automatically
                    self.log("Repo GitHub masih kosong. Mengupload project lokal otomatis...", "info")
                    self._exec(["git", "branch", "-M", "main"])
                    self._exec(["git", "add", "-A"])
                    _, st = self._exec(["git", "status", "--porcelain"])
                    if st:
                        c_code, c_out = self._exec(["git", "commit", "-m", "Initial commit"])
                        if c_out:
                            self.log(c_out, "ok" if c_code == 0 else "err")
                    p_code, p_out = self._exec(["git", "push", "-u", "origin", "main"])
                    if p_out:
                        self.log(p_out, "ok" if p_code == 0 else "err")
                    if p_code == 0:
                        self.log("SUKSES! Project lokal sudah terupload ke GitHub (branch main).", "ok")
                    return

                # Remote already has commits -> detect default branch (main or master or first remote head)
                remote_branch = "main"
                for line in remote_heads.splitlines():
                    if "refs/heads/main" in line:
                        remote_branch = "main"
                        break
                    if "refs/heads/master" in line:
                        remote_branch = "master"
                else:
                    first_ref = remote_heads.splitlines()[0].split()[-1]
                    remote_branch = first_ref.replace("refs/heads/", "")

                if not local_has_commit:
                    # Friend's fresh folder (no local commits) -> pull remote branch straight in
                    self.log(f"Mengunduh kode dari GitHub (branch '{remote_branch}')...", "info")
                    co_code, co_out = self._exec(["git", "checkout", "-B", remote_branch, f"origin/{remote_branch}"])
                    if co_out:
                        self.log(co_out, "ok" if co_code == 0 else "err")
                    if co_code == 0:
                        self.log(
                            f"SUKSES! Semua kode dari GitHub sudah masuk ke folder ini (branch {remote_branch}).",
                            "ok",
                        )
                    else:
                        self.log(
                            "Ada file lokal dengan nama sama yang menghalangi checkout. Pindahkan .exe ke folder kosong lalu coba lagi.",
                            "warn",
                        )
                else:
                    # Both local and remote have commits -> pull rebase cleanly
                    _, cur_branch = self._exec(["git", "rev-parse", "--abbrev-ref", "HEAD"])
                    self.log(f"Menyinkronkan branch '{cur_branch}' dengan origin/{remote_branch}...", "info")
                    pl_code, pl_out = self._exec(
                        ["git", "pull", "--rebase", "origin", remote_branch, "--allow-unrelated-histories"]
                    )
                    if pl_out:
                        self.log(pl_out, "ok" if pl_code == 0 else "err")
                    if pl_code == 0:
                        self.log("SUKSES! Repo lokal & GitHub sudah terhubung dan sinkron.", "ok")
            finally:
                self.busy = False
                self.after(0, self.refresh_status)

        threading.Thread(target=worker, daemon=True).start()

    # --- Rojo ---
    def toggle_rojo(self) -> None:
        if self.rojo_proc and self.rojo_proc.poll() is None:
            self.rojo_proc.terminate()
            self.rojo_proc = None
            self.btn_rojo.configure(text="Start Rojo Server (rojo serve)", bg=GREEN)
            self.lbl_rojo.configure(text="Rojo: Mati", fg=RED)
            self.log("Rojo server dihentikan.", "warn")
            return

        if not (PROJECT_DIR / "default.project.json").exists():
            messagebox.showwarning(
                "Project Belum Ada",
                "File default.project.json belum ada di folder ini.\n"
                "Hubungkan GitHub dulu di bagian 1 agar kode terunduh.",
            )
            return

        try:
            self.rojo_proc = subprocess.Popen(
                ["rojo", "serve"],
                cwd=PROJECT_DIR,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
                encoding="utf-8",
                errors="replace",
                creationflags=CREATE_NO_WINDOW,
            )
        except FileNotFoundError:
            messagebox.showerror("Error", "Perintah 'rojo' tidak ditemukan di PATH.")
            return

        self.btn_rojo.configure(text="Stop Rojo Server", bg=RED)
        self.lbl_rojo.configure(text="Rojo: Aktif (34872)", fg=GREEN)
        self.log("Rojo server dimulai! Buka Roblox Studio -> plugin Rojo -> klik Connect.", "ok")

        def read_rojo() -> None:
            assert self.rojo_proc is not None and self.rojo_proc.stdout is not None
            for line in self.rojo_proc.stdout:
                self.log(f"[rojo] {line.rstrip()}", "info")
            self.after(0, self._on_rojo_exited)

        threading.Thread(target=read_rojo, daemon=True).start()

    def _on_rojo_exited(self) -> None:
        self.rojo_proc = None
        self.btn_rojo.configure(text="Start Rojo Server (rojo serve)", bg=GREEN)
        self.lbl_rojo.configure(text="Rojo: Mati", fg=RED)

    def run_syncback(self) -> None:
        initial = str(DEFAULT_RBXL.parent if DEFAULT_RBXL.exists() else PROJECT_DIR)
        rbxl_path = filedialog.askopenfilename(
            title="Pilih file .rbxl dari Roblox Studio",
            initialdir=initial,
            filetypes=[("Roblox Place", "*.rbxl *.rbxlx"), ("All files", "*.*")],
        )
        if not rbxl_path:
            return
        if not messagebox.askyesno(
            "Konfirmasi Syncback",
            f"Tarik script dari:\n{rbxl_path}\n\nke folder src/ lokal? (File .rbxl tidak akan diubah)",
        ):
            return
        self._run_async(
            ["rojo", "syncback", "--non-interactive", "--input", rbxl_path, "default.project.json"],
            "Syncback selesai! Script dari .rbxl sudah disalin ke src/.",
        )

    # --- Git ---
    def _ensure_remote(self) -> bool:
        code, url = self._exec(["git", "remote", "get-url", "origin"])
        if code == 0 and url:
            return True
        messagebox.showwarning(
            "GitHub Belum Terhubung",
            "Tempel URL repo GitHub di kotak bagian 1 lalu klik 'Hubungkan Otomatis' terlebih dahulu.",
        )
        return False

    def git_pull(self) -> None:
        if not self._ensure_remote():
            return
        _, branch = self._exec(["git", "rev-parse", "--abbrev-ref", "HEAD"])
        self._run_async(["git", "pull", "origin", branch], f"Berhasil ambil update dari origin/{branch}.")

    def git_new_branch(self) -> None:
        name = simpledialog.askstring(
            "Buat Branch Baru",
            "Nama branch baru (tanpa spasi, contoh: fitur-combat):",
            parent=self,
        )
        if not name or not name.strip():
            return
        clean = name.strip().replace(" ", "-")
        self._run_async(["git", "checkout", "-b", clean], f"Berhasil pindah ke branch baru '{clean}'.")

    def git_checkout(self) -> None:
        target = self.branch_var.get().strip()
        if not target:
            return
        self._run_async(["git", "checkout", target], f"Sekarang di branch '{target}'.")

    def git_merge(self) -> None:
        target = self.branch_var.get().strip()
        _, current = self._exec(["git", "rev-parse", "--abbrev-ref", "HEAD"])
        if not target or target == current:
            messagebox.showinfo("Info", "Pilih branch lain yang ingin digabungkan ke branch aktif saat ini.")
            return
        if not messagebox.askyesno("Konfirmasi Merge", f"Gabungkan kode dari '{target}' ke '{current}'?"):
            return

        def after_merge(code: int, out: str) -> None:
            if code != 0 and "CONFLICT" in out.upper():
                messagebox.showwarning(
                    "Merge Conflict",
                    "Ada baris yang bentrok antara 2 developer.\n"
                    "Buka file yang ditandai conflict di VS Code/editor, pilih kode yang dipakai, lalu Commit.",
                )

        self._run_async(["git", "merge", target], f"Berhasil menggabungkan '{target}' ke '{current}'.", on_done=after_merge)

    def _commit_and_push_worker(self, msg: str, pull_first: bool) -> None:
        try:
            self.log("> git add -A", "info")
            code, out = self._exec(["git", "add", "-A"])
            if code != 0:
                self.log(out, "err")
                return

            _, status = self._exec(["git", "status", "--porcelain"])
            if status:
                self.log(f'> git commit -m "{msg}"', "info")
                c_code, c_out = self._exec(["git", "commit", "-m", msg])
                if c_out:
                    self.log(c_out, "ok" if c_code == 0 else "err")
                if c_code != 0:
                    return
            else:
                self.log("Tidak ada perubahan baru untuk di-commit.", "warn")

            _, branch = self._exec(["git", "rev-parse", "--abbrev-ref", "HEAD"])
            if pull_first:
                self.log(f"> git pull --rebase origin {branch}", "info")
                pl_code, pl_out = self._exec(["git", "pull", "--rebase", "origin", branch])
                if pl_out:
                    self.log(pl_out, "ok" if pl_code == 0 else "err")
                if pl_code != 0:
                    self.log("Pull gagal / ada conflict. Selesaikan conflict dulu lalu coba lagi.", "err")
                    return

            self.log(f"> git push -u origin {branch}", "info")
            p_code, p_out = self._exec(["git", "push", "-u", "origin", branch])
            if p_out:
                self.log(p_out, "ok" if p_code == 0 else "err")
            if p_code == 0:
                self.log(f"Sukses! Kode tersinkron dengan origin/{branch}.", "ok")
            else:
                self.log("Push gagal. Coba klik 'Sync Cepat' atau cek login GitHub.", "err")
        finally:
            self.busy = False
            self.after(0, self.refresh_status)

    def git_commit_push(self) -> None:
        msg = self.entry_commit.get().strip()
        if not msg:
            messagebox.showwarning("Pesan Kosong", "Isi pesan commit terlebih dahulu.")
            return
        if not self._ensure_remote() or not self._ensure_git_identity():
            return
        if self.busy:
            return
        self.busy = True
        threading.Thread(target=self._commit_and_push_worker, args=(msg, False), daemon=True).start()

    def quick_sync(self) -> None:
        msg = self.entry_commit.get().strip() or "Sync update"
        if not self._ensure_remote() or not self._ensure_git_identity():
            return
        if self.busy:
            return
        self.busy = True
        threading.Thread(target=self._commit_and_push_worker, args=(msg, True), daemon=True).start()

    def _on_close(self) -> None:
        if self.rojo_proc and self.rojo_proc.poll() is None:
            self.rojo_proc.terminate()
        self.destroy()


if __name__ == "__main__":
    os.chdir(PROJECT_DIR)
    app = SyncApp()
    app.mainloop()

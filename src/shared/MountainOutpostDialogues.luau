--!strict
-- ============================================================================
-- MOUNTAIN OUTPOST NPC DIALOGUES (EDITABLE TEMPLATE)
-- ============================================================================
-- Cara mengisi / mengubah dialog NPC Mountain Outpost:
--   1. Edit `displayName` & `roleTitle` jika ingin mengganti nama / jabatan NPC.
--   2. Edit teks di dalam `nodes.start.text` (dialog pembuka saat pemain menekan [E]).
--   3. Edit daftar `choices` (pilihan jawaban pemain).
--      - `nextNode = "nama_node"` -> lanjut ke node dialog berikutnya di tabel `nodes`.
--      - `nextNode = nil`         -> menutup kotak dialog.
-- Semua NPC di bawah ini otomatis muncul di Mountain Outpost & langsung terhubung
-- ke UI Dialogue bergaya tinta Pilgrammed!

export type DialogueChoiceDef = {
	label: string,
	nextNode: string?,
}

export type DialogueNodeDef = {
	text: string,
	choices: { DialogueChoiceDef },
}

export type OutpostNpcDialogueDef = {
	id: string,
	displayName: string,
	roleTitle: string,
	locationHint: string,
	nodes: { [string]: DialogueNodeDef },
}

local MountainOutpostDialogues: { [string]: OutpostNpcDialogueDef } = {
	-- 1. NPC DI DALAM RUMAH UTAMA (2-Story Lodge, Lantai 1 dekat Meja & Perapian)
	outpost_commander = {
		id = "outpost_commander",
		displayName = "Commander Varek",
		roleTitle = "Outpost Captain",
		locationHint = "Inside Outpost Lodge (1F)",
		nodes = {
			start = {
				text = "[Placeholder Dialog — Commander Varek] Selamat datang di Mountain Outpost, pengelana. Kau berhasil melewati badai salju sampai ke puncak ini. (Nanti isi dialog lengkap di MountainOutpostDialogues.luau)",
				choices = {
					{ label = "Ada info tentang gunung ini?", nextNode = "about_mountain" },
					{ label = "Nanti saya bicara lagi.", nextNode = nil },
				},
			},
			about_mountain = {
				text = "[Placeholder Dialog] Di puncak gunung ini udaranya dingin dan jalannya panjang. Istirahatlah dulu dekat perapian atau aktifkan kasur di lantai 2. (Silakan ganti teks ini sesuai cerita gamemu)",
				choices = {
					{ label = "Terima kasih.", nextNode = nil },
				},
			},
		},
	},

	-- 2. NPC DI DALAM RUMAH UTAMA (2-Story Lodge, Lantai 1 dekat Perapian / Rak Buku)
	outpost_scholar = {
		id = "outpost_scholar",
		displayName = "Maren",
		roleTitle = "Mountain Chronicler",
		locationHint = "Inside Outpost Lodge (By Hearth)",
		nodes = {
			start = {
				text = "[Placeholder Dialog — Maren] Api perapian ini satu-satunya yang menjaga catatanku tetap hangat di atas sini... (Silakan isi dialog Maren di MountainOutpostDialogues.luau)",
				choices = {
					{ label = "Ceritakan tentang Outpost ini.", nextNode = "lore" },
					{ label = "Permisi dulu.", nextNode = nil },
				},
			},
			lore = {
				text = "[Placeholder Dialog] Mountain Outpost dibangun tinggi di atas desa agar kita bisa mengawasi seluruh lembah The Prairie. (Ganti teks ini nanti)",
				choices = {
					{ label = "Menarik.", nextNode = nil },
				},
			},
		},
	},

	-- 3. NPC DI DALAM RUMAH KANAN (Outpost Cabin — di balik meja persediaan)
	outpost_quartermaster = {
		id = "outpost_quartermaster",
		displayName = "Hilda",
		roleTitle = "Outpost Quartermaster",
		locationHint = "Inside Outpost Cabin (Right House)",
		nodes = {
			start = {
				text = "[Placeholder Dialog — Hilda] Masuk, masuk! Tutup pintunya biar salju tidak ikut masuk. Perlu perbekalan di puncak gunung? (Isi dialog Hilda di MountainOutpostDialogues.luau)",
				choices = {
					{ label = "Apa yang kau jaga di sini?", nextNode = "supplies" },
					{ label = "Cuma mampir sebentar.", nextNode = nil },
				},
			},
			supplies = {
				text = "[Placeholder Dialog] Peti kayu, kayu bakar, dan perlengkapan pendaki. Nanti kalau kamu mau, bisa juga aku jadi NPC shop/quest baru! (Edit di MountainOutpostDialogues.luau)",
				choices = {
					{ label = "Oke, terima kasih.", nextNode = nil },
				},
			},
		},
	},

	-- 4. NPC HALAMAN TENGAH (Depan Pintu Rumah Utama Outpost — Photo 5!)
	outpost_scout = {
		id = "outpost_scout",
		displayName = "Kael",
		roleTitle = "Frost Watchman",
		locationHint = "Outpost Courtyard (Front of Lodge)",
		nodes = {
			start = {
				text = "[Placeholder Dialog — Kael] Badai saljunya makin tebal hari ini... Jangan lupa nyalakan Mirror di sisi timur halaman supaya nanti bisa balik cepat dari desa! (Edit di MountainOutpostDialogues.luau)",
				choices = {
					{ label = "Oke, siap!", nextNode = nil },
				},
			},
		},
	},

	-- 5. NPC FORGE KIRI HALAMAN (Berdiri di Anvil Outpost — Photo 5 kiri!)
	outpost_smith = {
		id = "outpost_smith",
		displayName = "Torvald",
		roleTitle = "Highland Smith",
		locationHint = "Outpost Courtyard (Left Anvil)",
		nodes = {
			start = {
				text = "[Placeholder Dialog — Torvald] Besi yang ditempa di hawa sedingin ini jadi lebih keras! Kalau butuh apa-apa, isi saja dialogku nanti di MountainOutpostDialogues.luau.",
				choices = {
					{ label = "Mantap, lanjut menempa!", nextNode = nil },
				},
			},
		},
	},
}

return MountainOutpostDialogues

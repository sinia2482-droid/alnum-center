# Panduan Penerapan Supabase ALNUM CENTER

**Status: panduan persiapan.** Dokumen SQL di folder ini adalah fondasi/draf sampai pengelola menjalankannya di proyek Supabase yang benar dan menguji hasilnya. Perubahan GitHub tidak otomatis mengubah database.

## Sebelum mulai

1. Pastikan proyek Supabase yang dibuka benar-benar milik ALNUM CENTER.
2. Buat backup database Supabase dan ekspor cadangan data aplikasi yang sedang digunakan.
3. Jangan menghapus atau mengganti tabel lama, localStorage, data siswa, pembayaran, pesanan, atau katalog lama.
4. Jalankan saat trafik rendah. Simpan hasil/error setiap tahap.
5. Jangan pernah menaruh `service_role` key di HTML, JavaScript browser, PWA, atau repositori publik.

## Urutan penerapan

Jalankan satu per satu di Supabase SQL Editor, bukan sekaligus. Hentikan jika ada error; jangan lanjut ke tahap berikutnya sampai penyebabnya diperiksa.

| Urutan | File | Tujuan |
|---|---|---|
| 1 | `alnum-center-identity-access.sql` | Membuat identitas dan daftar pengelola pusat. |
| 2 | Bootstrap UUID pengelola (langkah manual di bawah) | Memberi hak admin pusat kepada akun pengelola yang sudah diverifikasi. |
| 3 | `alnum-kids-learning-foundation.sql` | Fondasi wali, tutor, siswa, kelas, dan absensi online. |
| 4 | `alnum-shop-marketplace-foundation.sql` | Fondasi toko mitra, produk, pesanan, percakapan, dan komisi marketplace. |
| 5 | `alnum-partner-applications.sql` | Formulir pengajuan mitra SHOP, DIGITAL, dan NUTRITION. |
| 6 | `alnum-center-commission-ledger.sql` | Buku besar komisi dan pembayaran mitra ALNUM CENTER. |
| 7 | `alnum-center-payout-guardrails.sql` | Pengamanan alokasi, penerima, dan pencairan komisi; wajib diuji di staging. |
| 8 | `alnum-center-finance-views.sql` | Ringkasan keuangan per unit dan per bulan, hanya dari transaksi ledger berstatus confirmed. Membutuhkan PostgreSQL 15+ untuk view `security_invoker`. |
| 9 | `alnum-whatsapp-inbox.sql` | Kotak masuk dan penyimpanan media WhatsApp. |

## Bootstrap pengelola pusat

Setelah tahap 1 berhasil:

1. Buka Supabase Authentication → Users.
2. Pastikan akun pengelola ALNUM CENTER adalah akun yang benar dan sudah diverifikasi.
3. Salin UUID akun tersebut. UUID bukan password atau service key.
4. Jalankan perintah berikut secara terpisah setelah mengganti placeholder:

```sql
insert into public.alnum_center_admins(user_id)
values ('GANTI_DENGAN_AUTH_USER_UUID_PENGELOLA')
on conflict do nothing;
```

Daftar pengelola pusat ini menjadi sumber otoritas admin untuk unit KIDS, SHOP, DIGITAL, NUTRITION, WhatsApp, dan buku besar komisi. Jangan membuat admin dengan metadata profil yang dapat diedit pengguna.

## Pemeriksaan setelah penerapan

Jalankan pemeriksaan baca berikut:

```sql
select count(*) as jumlah_admin_pusat
from public.alnum_center_admins;

select to_regclass('public.alnum_center_user_roles') as tabel_peran,
       to_regclass('public.alnum_kids_students') as tabel_siswa_online,
       to_regclass('public.alnum_shop_stores') as tabel_toko_mitra,
       to_regclass('public.alnum_partner_applications') as tabel_pengajuan_mitra,
       to_regclass('public.alnum_commission_transactions') as tabel_buku_komisi,
       to_regclass('public.alnum_whatsapp_messages') as tabel_pesan_whatsapp,
       to_regclass('public.alnum_finance_unit_summary') as ringkasan_keuangan_unit,
       to_regclass('public.alnum_finance_monthly_summary') as ringkasan_keuangan_bulanan;
```

Lalu uji dengan akun terpisah: pengelola, wali, tutor, mitra, dan pengguna publik. Pastikan pengguna publik tidak dapat membaca data pribadi atau mengubah status pengajuan, pesanan, pembayaran, komisi, dan pencairan.

## Pengujian pencairan komisi sebelum view keuangan

Sebelum tahap 7, jalankan `alnum-center-payout-preflight.sql` sebagai pemeriksaan baca-saja dan telaah semua baris yang dikembalikan. Jangan menghapus atau mengoreksi data otomatis. Setelah tahap 7, jalankan seluruh skenario pada `UJI-PENGAMANAN-PENCAIRAN-KOMISI.md` di staging. Jangan lanjut ke tahap 8 atau produksi jika ada skenario gagal. Trigger payout mengunci payout berstatus paid dan itemnya; koreksi harus melalui prosedur reversal/koreksi terpisah yang tercatat, bukan mengedit riwayat transfer.

## Kontrak event pembayaran empat unit

Sebelum membuat Edge Function/webhook, telaah `KONTRAK-EVENT-PEMBAYARAN-4-UNIT.md`. Adapter final harus mengikuti dokumentasi resmi penyedia pembayaran yang dipilih; jangan membuat webhook generik tanpa verifikasi signature dan aturan replay. Khusus pembayaran cicilan Shop/Nutrition, kebijakan telah diputuskan: komisi ALNUM dicatat proporsional pada setiap cicilan yang berhasil diterima dan diverifikasi (opsi A). Adapter harus memakai payment ID unik untuk setiap cicilan, menyimpan tarif komisi saat penjualan, dan mencegah event yang sama tercatat dua kali. Honor tutor KIDS juga tidak boleh dianggap otomatis sebagai bagi hasil transaksi.

## Batas integrasi yang belum boleh dianggap aktif

- Fondasi tabel tidak otomatis menghubungkan transaksi aplikasi yang sudah berjalan.
- Checkout, konfirmasi pembayaran, pengurangan stok, pencatatan komisi, refund, dan payout harus diproses oleh backend tepercaya dan diuji idempotensi.
- RPC pencatatan komisi hanya dapat dipanggil oleh server tepercaya menggunakan service-role JWT. Jangan panggil dari browser, termasuk halaman admin; simpan service key hanya di secret Edge Function/server.
- Buku besar komisi harus menerima transaksi yang sudah terkonfirmasi; transaksi pending/gagal/batal/refund tidak boleh dihitung sebagai pendapatan.
- View ringkasan keuangan hanya membaca ledger pusat; view tidak mengimpor transaksi dari localStorage dan tidak mengubah catatan lama.
- SHOP dan NUTRITION menggunakan acuan awal komisi ALNUM 20% dan mitra 80%, sesuai kesepakatan tiap produk/mitra. KIDS dan DIGITAL tetap mengikuti perjanjian yang disetujui.
- WhatsApp memerlukan webhook/server tepercaya untuk menulis pesan; jangan letakkan service key di halaman publik.
- Jangan menyatakan dashboard, login, atau transaksi online telah aktif sampai frontend/backend terhubung dan seluruh uji berhasil.

## Prinsip perlindungan data lama

Fondasi ini dibuat sebagai tabel tambahan. Jangan menjalankan perintah DROP, TRUNCATE, atau penggantian tabel lama sebagai bagian dari penerapan. Pertahankan backup JSON dan ekspor data sebelum setiap perubahan skema.

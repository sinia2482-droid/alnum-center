# RANCANGAN EDGE FUNCTION VERIFIKASI PEMBAYARAN ALNUM CENTER

Status: RANCANGAN / BELUM DIIMPLEMENTASIKAN / BELUM DEPLOY
Branch kerja: feature/central-finance-readonly-panel

## 1. Tujuan dan batasan

Dokumen ini menetapkan batas aman antara notifikasi pembayaran dari penyedia, registry pembayaran atomik, dan buku besar komisi ALNUM CENTER. Belum ada penyedia pembayaran yang dipilih. Karena itu, endpoint generik tidak boleh menganggap payload webhook sebagai bukti pembayaran dan tidak boleh menulis transaksi terverifikasi.

Tidak ada perubahan terhadap data siswa, pesanan, pembayaran lama, atau localStorage aplikasi.

## 2. Alur yang wajib dipenuhi

1. Terima request mentah (raw body) dan simpan header relevan untuk verifikasi.
2. Pilih adapter khusus penyedia berdasarkan konfigurasi server. Adapter wajib memverifikasi signature sesuai dokumentasi resmi penyedia dengan raw body, menolak timestamp kedaluwarsa/replay bila didukung, dan memvalidasi identitas akun/merchant.
3. Ambil payment/order dari sumber ALNUM yang dipercaya di server. Jangan percaya nominal, mata uang, unit, nomor pesanan, beneficiary, atau status dari browser/payload tanpa pencocokan.
4. Cocokkan provider payment/event ID, order ID, unit, nominal IDR, dan status settlement yang benar-benar sukses.
5. Hanya setelah semua pemeriksaan lulus, panggil RPC service-role registry dengan payment ID stabil yang unik untuk setiap cicilan.
6. Simpan hasil verifikasi, hash payload, referensi settlement, dan audit. Jangan pernah mengirim service-role key ke browser.
7. Balas sukses kepada penyedia hanya setelah event tersimpan secara idempoten. Jika penyimpanan gagal, kembalikan status retryable sesuai kontrak penyedia.

## 3. Kontrak adapter (provider-neutral)

Adapter khusus penyedia harus menghasilkan salah satu hasil:
- `verified`: provider signature valid dan provider menyatakan pembayaran sukses/settled; berisi provider payment ID, provider event ID, amount, currency, dan reference.
- `ignored`: event sah tetapi bukan event pembayaran sukses yang perlu dibukukan (misalnya pending).
- `rejected`: signature salah, merchant/account tidak cocok, atau payload tidak valid.
- `review`: data sah tetapi tidak cocok dengan sumber pesanan ALNUM, ada nominal berlebih/kurang, mata uang/unit tidak cocok, atau identitas pembayaran bertentangan.

Jangan menyediakan default adapter yang mengembalikan `verified`. Jika adapter atau secret belum dikonfigurasi, endpoint harus gagal tertutup (fail closed).

## 4. Pencatatan Shop dan Nutrition

- Snapshot komisi pesanan harus dibuat dari data pesanan ALNUM yang dipercaya sebelum pembayaran diproses.
- Rate dan beneficiary dibekukan pada saat pesanan dibuat/disetujui; standar awal Shop/Nutrition adalah 20% ALNUM dan 80% mitra, dapat diatur sesuai perjanjian.
- Setiap cicilan adalah event terpisah dengan payment ID unik.
- Registry menghitung target komisi kumulatif berdasarkan total pembayaran terverifikasi, membatasi total sampai cap snapshot, dan mengunci snapshot pesanan untuk mencegah race.
- Pembayaran berlebih tidak boleh dialokasikan. Buat kasus review terpisah yang tahan audit; jangan membuang bukti event atau mengubah nominal diam-diam.
- Pengembalian dana/pembatalan harus memakai event reversal/refund yang terhubung ke payment asal. Fitur reversal belum tersedia pada registry saat ini.

## 5. Integrasi ke buku besar dan pencairan

Registry atomik saat ini menyimpan alokasi cicilan di `alnum_payment_commission_allocations`. Buku besar/pencairan lama memakai `alnum_commission_transactions` dan `alnum_commission_payout_items`.

Keduanya BELUM terhubung. Jangan memanggil RPC lama `alnum_record_commission` untuk cicilan Shop/Nutrition karena:
- RPC lama menghitung komisi per baris pembayaran, bukan selisih target kumulatif;
- constraint lama mengharuskan komisi per baris sama dengan gross × rate;
- pembulatan cicilan terakhir dapat memerlukan residual agar jumlah akhir tepat sama dengan cap snapshot.

Sebelum adapter dibuat, tentukan model ledger yang menyimpan satu baris per alokasi cicilan dengan delta komisi yang telah dihitung registry, atau satu agregat per pesanan dengan detail cicilan terpisah. Jangan membuat baris pembayaran palsu atau memodifikasi constraint tanpa migrasi dan uji.

## 6. Penanganan idempotensi dan konflik

- Kunci idempoten utama: provider + provider event ID dan provider + provider payment ID; kunci ALNUM: unit + payment ID.
- Event yang sama dan payload identik harus menghasilkan respons duplikat/idempoten, bukan pendapatan kedua.
- ID sama dengan nominal/order/payload berbeda harus masuk review dan tidak boleh menimpa data lama.
- Event pending/failed/cancelled tidak boleh masuk pendapatan.
- Jangan gunakan order ID sebagai payment ID untuk cicilan.

## 7. Konfigurasi rahasia dan keamanan

Rahasia disimpan sebagai Supabase Edge Function secrets, bukan di repository:
- URL dan service-role key Supabase (disediakan runtime Supabase)
- secret/signing key khusus penyedia
- merchant/account identifier bila diperlukan

Jangan menaruh secret pada `admin.html`, `public.html`, GitHub Actions log, atau dokumentasi. Endpoint webhook publik hanya boleh `verify_jwt = false` jika autentikasi provider dilakukan dengan signature yang benar-benar diverifikasi di dalam fungsi. Semua RPC penulisan tetap service-role-only.

## 8. Gerbang sebelum implementasi dan produksi

- [ ] Pemilik memilih penyedia pembayaran dan jenis kanal (QRIS, transfer, kartu, dll.).
- [ ] Dokumentasi resmi signature, status final/settled, retry, refund, dan settlement tersedia.
- [ ] Adapter diuji dengan signature valid/tidak valid, raw-body mismatch, timestamp lama, event replay, nominal salah, mata uang salah, merchant salah, pending, sukses, refund.
- [ ] Sumber pesanan ALNUM di server ditentukan dan dapat diverifikasi; jangan menerima order total dari client.
- [ ] RPC registry diuji di PostgreSQL staging, termasuk cicilan berulang, pembayaran serentak, konflik ID, pembulatan, dan overpayment.
- [ ] Kasus review overpayment tersimpan meskipun proses alokasi ditolak.
- [ ] Adapter registry ke ledger/payout disepakati dan diuji.
- [ ] Refund/reversal dan rekonsiliasi provider tersedia.
- [ ] Backup, RLS, role non-admin, dan prosedur rollback diuji.
- [ ] Baru setelah semua gerbang lulus: deploy Edge Function dan lakukan uji nominal kecil sebelum aktivasi luas.

## 9. Status saat ini

- Workflow uji prototipe JavaScript: berhasil pada commit yang diperiksa.
- SQL registry atomik: draft, belum diterapkan dan belum diuji di PostgreSQL staging.
- Edge Function pembayaran: belum dibuat/deploy; penyedia belum dipilih.
- Registry ke ledger/payout: belum terintegrasi.
- Refund/reversal: belum tersedia.
- Aplikasi publik dan dashboard produksi: tidak diubah oleh dokumen ini.
